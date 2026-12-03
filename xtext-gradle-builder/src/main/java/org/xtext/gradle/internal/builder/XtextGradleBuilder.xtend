package org.xtext.gradle.internal.builder

import com.google.inject.Guice
import java.io.Closeable
import java.io.File
import java.io.IOException
import java.util.HashSet
import java.util.LinkedHashSet
import java.util.List
import java.util.Set
import java.util.concurrent.ConcurrentHashMap
import org.eclipse.emf.common.util.URI
import org.eclipse.xtext.ISetup
import org.eclipse.xtext.build.BuildRequest
import org.eclipse.xtext.build.IncrementalBuilder
import org.eclipse.xtext.build.Indexer
import org.eclipse.xtext.build.IndexState
import org.eclipse.xtext.build.Source2GeneratedMapping
import org.eclipse.xtext.generator.OutputConfiguration
import org.eclipse.xtext.generator.OutputConfigurationAdapter
import org.eclipse.xtext.java.resource.JavaConfig
import org.eclipse.xtext.parser.IEncodingProvider
import org.eclipse.xtext.preferences.MapBasedPreferenceValues
import org.eclipse.xtext.preferences.PreferenceValuesByLanguage
import org.eclipse.xtext.resource.IResourceServiceProvider
import org.eclipse.xtext.resource.XtextResourceSet
import org.eclipse.xtext.resource.impl.ProjectDescription
import org.eclipse.xtext.resource.impl.ResourceDescriptionsData
import org.eclipse.xtext.workspace.ProjectConfigAdapter
import org.eclipse.xtext.xbase.compiler.GeneratorConfig
import org.eclipse.xtext.xbase.compiler.GeneratorConfigProvider
import org.gradle.api.GradleException
import org.xtext.gradle.internal.protocol.GradleBuildRequest
import org.xtext.gradle.internal.protocol.GradleFormatRequest
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest
import org.xtext.gradle.internal.protocol.IncrementalXtextBuilder

import static org.eclipse.xtext.util.UriUtil.createFolderURI

class XtextGradleBuilder implements IncrementalXtextBuilder {
	static val JAVA_LANGUAGE = "org.eclipse.xtext.java.Java"

	/**
	 * Names the part of the index that holds the sources of a build. Each build has its own copy of the index for this
	 * part. So the name is the same for all of them.
	 */
	static val SOURCES = "sources"

	val index = new GradleResourceDescriptions
	val indexedModelpathEntries = new ConcurrentHashMap<String, ModelpathEntry>
	val modelpathLocks = new ConcurrentHashMap<String, Object>
	val sharedInjector = Guice.createInjector([bind(Indexer).to(GradleIndexer)])
	val incrementalbuilder = sharedInjector.getInstance(IncrementalBuilder)
	val debugInfoInstaller = sharedInjector.getInstance(DebugInfoInstaller)
	val runsActiveAnnotations = class.classLoader.getResource("org/eclipse/xtend/core/macro/ProcessorInstanceForJvmTypeProvider.class") !== null

	new(Set<String> setupNames, String encoding) throws Exception {
		System.setProperty("org.eclipse.emf.common.util.ReferenceClearingQueue", "false")
		for (setupName : setupNames) {
			val setupClass = class.classLoader.loadClass(setupName)
			val setup = setupClass.getConstructor().newInstance as ISetup
			val injector = setup.createInjectorAndDoEMFRegistration
			injector.getInstance(IEncodingProvider.Runtime).setDefaultEncoding(encoding)
		}
	}

	override void build(GradleBuildRequest gradleRequest) {
		val validator = new GradleValidationCallback(gradleRequest.logger)

		val modelpath = indexModelpath(gradleRequest)
		val currentModels = ModelpathSnapshot.take(modelpath) [
			index.getContainer(containerHandle(location, gradleRequest)) ?: new ResourceDescriptionsData(emptyList)
		]
		val stateOfGeneratedCode = if (gradleRequest.incremental) findStateOfGeneratedCode(gradleRequest, modelpath)
		val classpath = gradleRequest.allClasspathEntries
		val namesBefore = stateOfGeneratedCode?.index?.resourceDescriptions?.referencedNames
		val currentClasses = if (stateOfGeneratedCode !== null && gradleRequest.classpathChanged) {
			ClasspathSnapshot.take(classpath, namesBefore)
		} else {
			stateOfGeneratedCode?.classpath
		}
		val outlets = gradleRequest.generatorConfigsByLanguage.values.map[outputConfigs].flatten.toList
		val transaction = new GeneratedFilesTransaction(new File(gradleRequest.temporaryDir, "stash"), outlets.map[target],
			outlets.filter[!cleanAutomatically].map[target].toList)

		try {
			val request = new BuildRequest => [
				if (stateOfGeneratedCode === null) {
					dirtyFiles = gradleRequest.allFiles.map[URI.createFileURI(absolutePath)].toList
					state = new IndexState
				} else {
					dirtyFiles = gradleRequest.dirtyFiles.map[URI.createFileURI(absolutePath)].toList
					state = stateOfGeneratedCode.index
					val classDeltas = stateOfGeneratedCode.classpath.findDeltas(currentClasses)
					externalDeltas = (classDeltas + stateOfGeneratedCode.modelpath.findChanges(currentModels)).toList
					compareIndexWithSources(gradleRequest)
				}
				prepare(gradleRequest, validator, transaction)
			]

			if (stateOfGeneratedCode === null) {
				transaction.clean(outlets.filter[cleanAutomatically].map[target].toList)
			}
			val result = buildAffectedSources(doBuild(request), gradleRequest, validator, transaction)

			if(!validator.isErrorFree) {
				throw new GradleException(validator.failureMessage)
			}

			val resultingIndex = result.indexState
			val names = resultingIndex.resourceDescriptions.referencedNames
			val classes = if (currentClasses === null) {
				ClasspathSnapshot.take(classpath, names)
			} else {
				currentClasses.withNames(classpath, namesBefore, names)
			}
			IndexFile.write(gradleRequest.indexFile, gradleRequest.projectDir, modelpath, new BuildState(resultingIndex, classes, currentModels))
		} catch (Throwable failure) {
			transaction.rollback
			throw failure
		}
		transaction.commit
	}

	private def prepare(BuildRequest it, GradleBuildRequest gradleRequest, GradleValidationCallback validator,
		GeneratedFilesTransaction transaction) {
		baseDir = createFolderURI(gradleRequest.projectDir)
		afterValidate = validator
		resourceSet = createResourceSet(SOURCES, state.resourceDescriptions, gradleRequest)
		resourceSet.URIConverter.URIHandlers.add(0, transaction.URIHandler)
	}

	/**
	 * Passes the changes of the built sources to another round, until they affect no more sources. Xtext only builds
	 * the sources that the changes of a request affect. A change can also reach a source through another one. When the
	 * return type of a method changes, so does the type that another source infers from a call to it. That change then
	 * also affects the sources that call that other source.
	 */
	private def IncrementalBuilder.Result buildAffectedSources(IncrementalBuilder.Result first,
		GradleBuildRequest gradleRequest, GradleValidationCallback validator, GeneratedFilesTransaction transaction) {
		val built = new HashSet<URI>
		var result = first
		while (true) {
			val builtNow = result.affectedResources.filter[getNew !== null].toList
			built += builtNow.map[uri]
			val changes = builtNow.filter[haveEObjectDescriptionsChanged].toList
			if (changes.empty) {
				return result
			}
			val indexState = result.indexState
			val followUp = new FollowUpRequest(built) => [
				state = indexState
				externalDeltas = changes
				prepare(gradleRequest, validator, transaction)
			]
			result = doBuild(followUp)
		}
	}

	/**
	 * Reads the state of the index from the index file. That state matches the generated code on disk. The builder does
	 * not keep the index in memory. Otherwise the memory of a daemon would grow with the number of projects it builds.
	 * Returns null when there is no usable index and everything has to be generated again.
	 */
	private def BuildState findStateOfGeneratedCode(GradleBuildRequest gradleRequest, List<ModelpathEntry> modelpath) {
		if (!gradleRequest.indexFile.isFile) {
			return null
		}
		try {
			IndexFile.read(gradleRequest.indexFile, gradleRequest.projectDir, modelpath)
		} catch (IOException e) {
			gradleRequest.logger.info("Generating everything again, because the index could not be read.", e)
			null
		}
	}

	/**
	 * The names that the sources refer to, in lower case. They include the names of the classes that the sources use.
	 */
	private def Set<String> getReferencedNames(ResourceDescriptionsData index) {
		val names = new HashSet<String>
		for (description : index.allResourceDescriptions) {
			for (name : description.importedNames) {
				names += name.toString
			}
		}
		names
	}

	/**
	 * Compares the index with the sources on disk. A source that is in the index and not on disk was deleted. A source
	 * that is on disk and not in the index is new. Gradle reports neither for a file that moved to another source
	 * folder. It compares the sources by their paths within their folders.
	 */
	private def void compareIndexWithSources(BuildRequest request, GradleBuildRequest gradleRequest) {
		val registry = IResourceServiceProvider.Registry.INSTANCE
		val files = gradleRequest.allFiles.map[URI.createFileURI(absolutePath)].toSet
		val indexed = request.state.resourceDescriptions.allResourceDescriptions.map[URI].toSet
		request.deletedFiles = indexed.filter[!files.contains(it)].toList
		val dirty = new LinkedHashSet(request.dirtyFiles)
		dirty += files.filter[!indexed.contains(it)].filter [
			val language = registry.getResourceServiceProvider(it)
			language !== null && language.canHandle(it)
		]
		request.dirtyFiles = dirty.toList
	}

	/**
	 * Updates the index of the model path to match the models on disk.
	 * It compares every entry with the index, also when Gradle reports no change for it. Another project may have
	 * indexed another version of an entry that both projects read. Or a model may have moved to another entry, which
	 * Gradle does not report either.
	 */
	private def List<ModelpathEntry> indexModelpath(GradleBuildRequest gradleRequest) {
		if (gradleRequest.modelpathFileExtensions.empty) {
			return emptyList
		}
		val registry = IResourceServiceProvider.Registry.INSTANCE
		val modelpath = <ModelpathEntry>newArrayList
		for (location : gradleRequest.allModelpathEntries) {
			val entry = new ModelpathEntry(location) [ uri |
				gradleRequest.modelpathFileExtensions.contains(uri.fileExtension) && registry.getResourceServiceProvider(uri) !== null
			]
			indexIfChanged(entry, gradleRequest)
			modelpath += entry
		}
		modelpath
	}

	/**
	 * Indexes the entry when the index has another version of it. It only reads the models again that changed since
	 * that version, along with the models that the change affects. Tasks that read the same entry at the same time
	 * index it only once. The first task indexes it, and the others wait for that index.
	 */
	private def indexIfChanged(ModelpathEntry entry, GradleBuildRequest gradleRequest) {
		val containerHandle = containerHandle(entry.location, gradleRequest)
		if (indexedModelpathEntries.get(containerHandle)?.hash == entry.hash) {
			return
		}
		synchronized (modelpathLocks.computeIfAbsent(containerHandle)[new Object]) {
			val indexed = indexedModelpathEntries.get(containerHandle)
			if (indexed?.hash == entry.hash) {
				return
			}
			val request = new BuildRequest => [
				indexOnly = true
				val indexChunk = if (indexed === null) {
					dirtyFiles += entry.models
					new ResourceDescriptionsData(emptyList)
				} else {
					dirtyFiles += entry.modelsChangedSince(indexed)
					deletedFiles += entry.modelsRemovedSince(indexed)
					index.getContainer(containerHandle).copy
				}
				state = new IndexState(indexChunk, new Source2GeneratedMapping)
				resourceSet = createResourceSet(containerHandle, indexChunk, gradleRequest)
			]

			val result = doBuild(request)
			index.setContainer(containerHandle, result.indexState.resourceDescriptions)
			indexedModelpathEntries.put(containerHandle, entry)
			gradleRequest.logger.info('''Indexed «result.affectedResources.filter[getNew !== null].size» of «entry.models.size» models of «entry.location»''')
		}
	}

	/**
	 * Names the part of the index that holds the models of a model path entry.
	 * Builds that read other kinds of files from the same entry use another part.
	 */
	private def containerHandle(File modelpathEntry, GradleBuildRequest gradleRequest) {
		modelpathEntry.path + "?" + gradleRequest.modelpathFileExtensions.sort.join(",")
	}

	private def createResourceSet(String containerHandle, ResourceDescriptionsData indexChunk, GradleBuildRequest gradleRequest) {
		sharedInjector.getInstance(XtextResourceSet) => [
			val jvmTypesLoader = gradleRequest.jvmTypesLoader
			classpathURIContext = jvmTypesLoader
			if (runsActiveAnnotations) {
				AnnotationProcessorPath.attach(it, gradleRequest.annotationProcessorPath, jvmTypesLoader)
			}
			attachProjectConfig(gradleRequest)
			attachGeneratorConfig(gradleRequest)
			attachOutputConfig(gradleRequest)
			attachPreferences(gradleRequest)
			attachJavaConfig(gradleRequest)
			attachProjectDescription(containerHandle, gradleRequest.allModelpathEntries.map[containerHandle(gradleRequest)].toList, it)
			val contextualIndex = index.createShallowCopyWith(it)
			contextualIndex.setContainer(containerHandle, indexChunk)
		]
	}

	private def doBuild(BuildRequest request) {
		try {
			val registry = IResourceServiceProvider.Registry.INSTANCE
			incrementalbuilder.build(request, [uri|registry.getResourceServiceProvider(uri)])
		} finally {
			cleanup(request.resourceSet)
		}
	}

	private def getJvmTypesLoader(GradleBuildRequest gradleRequest) {
		new NonCachingURLClassLoader(gradleRequest.allClasspathEntries.map[toURI.toURL],
			JdkClasses.of(gradleRequest.javaHome, gradleRequest.javaRelease))
	}

	private def cleanup(XtextResourceSet resourceSet) {
		val jvmTypesLoader = resourceSet.classpathURIContext
		if(jvmTypesLoader instanceof Closeable) {
			jvmTypesLoader.close
		}
		resourceSet.resources.clear
		resourceSet.eAdapters.clear
	}

	private def attachProjectConfig(XtextResourceSet resourceSet, GradleBuildRequest gradleRequest) {
		ProjectConfigAdapter.install(resourceSet, new GradleProjectConfig(gradleRequest))
	}

	private def attachProjectDescription(String containerHandle, List<String> dependencies, XtextResourceSet resourceSet) {
		new ProjectDescription => [
			name = containerHandle
			it.dependencies = dependencies
			attachToEmfObject(resourceSet)
		]
	}

	private def attachGeneratorConfig(XtextResourceSet resourceSet, GradleBuildRequest gradleRequest) {
		new GeneratorConfigProvider.GeneratorConfigAdapter => [
			attachToEmfObject(resourceSet)
			language2GeneratorConfig.putAll(
				gradleRequest.generatorConfigsByLanguage.mapValues [ gradleConfig |
					new GeneratorConfig => [
						generateSyntheticSuppressWarnings = gradleConfig.isGenerateSyntheticSuppressWarnings
						generateGeneratedAnnotation = gradleConfig.isGenerateGeneratedAnnotation
						includeDateInGeneratedAnnotation = gradleConfig.isIncludeDateInGeneratedAnnotation
						generatedAnnotationComment = gradleConfig.generatedAnnotationComment
						javaSourceVersion = XtextJavaVersions.closestTo(gradleConfig.javaSourceLevel)
					]
				]
			)
		]
	}

	private def attachOutputConfig(XtextResourceSet resourceSet, GradleBuildRequest gradleRequest) {
		resourceSet.eAdapters += new OutputConfigurationAdapter(
			gradleRequest.generatorConfigsByLanguage.mapValues [
				outputConfigs.map [ gradleOutputConfig |
					new OutputConfiguration(gradleOutputConfig.outletName) => [
						outputDirectory = gradleOutputConfig.target.absolutePath
						cleanUpDerivedResources = gradleOutputConfig.cleanAutomatically
						canClearOutputDirectory = gradleOutputConfig.cleanAutomatically
						overrideExistingResources = gradleOutputConfig.cleanAutomatically
					]
				].toSet
			]
		)
	}

	private def attachPreferences(XtextResourceSet resourceSet, GradleBuildRequest gradleRequest) {
		new PreferenceValuesByLanguage => [
			attachToEmfObject(resourceSet)
			for (entry : gradleRequest.preferencesByLanguage.entrySet) {
				put(entry.key, new MapBasedPreferenceValues(entry.value))
			}
		]
	}

	private def void attachJavaConfig(XtextResourceSet resourceSet, GradleBuildRequest gradleRequest) {
		val javaLanguage = gradleRequest.generatorConfigsByLanguage.get(JAVA_LANGUAGE)
		if (javaLanguage === null) {
			return
		}
		val javaVersion = XtextJavaVersions.closestTo(javaLanguage.javaSourceLevel)
		new JavaConfig => [
			javaSourceLevel = javaVersion
			javaTargetLevel = javaVersion
			attachToEmfObject(resourceSet)
		]
	}

	override void installDebugInfo(GradleInstallDebugInfoRequest request) {
		debugInfoInstaller.installDebugInfo(request)
	}

	override void format(GradleFormatRequest gradleRequest) {
		indexModelpath(gradleRequest)
		val resourceSet = createResourceSet(SOURCES, indexSources(gradleRequest), gradleRequest)
		try {
			val formatter = new SourceFormatter(gradleRequest, resourceSet)
			for (file : gradleRequest.filesToFormat.sort) {
				formatter.format(file)
			}
		} finally {
			cleanup(resourceSet)
		}
	}

	/**
	 * Indexes all sources without validating them, so that the files to format can refer to each other.
	 */
	private def indexSources(GradleBuildRequest gradleRequest) {
		val sources = new ResourceDescriptionsData(emptyList)
		val request = new BuildRequest => [
			indexOnly = true
			dirtyFiles += gradleRequest.allFiles.map[URI.createFileURI(absolutePath)]
			state = new IndexState(sources, new Source2GeneratedMapping)
			resourceSet = createResourceSet(SOURCES, sources, gradleRequest)
		]
		doBuild(request).indexState.resourceDescriptions
	}
}
