package org.xtext.gradle.internal.builder

import com.google.common.hash.Funnels
import com.google.common.hash.HashCode
import com.google.common.hash.Hashing
import com.google.common.io.Files
import com.google.inject.Guice
import java.io.Closeable
import java.io.File
import java.nio.charset.StandardCharsets
import java.util.List
import java.util.Set
import java.util.concurrent.ConcurrentHashMap
import org.eclipse.emf.common.util.URI
import org.eclipse.xtext.ISetup
import org.eclipse.xtext.build.BuildRequest
import org.eclipse.xtext.build.IncrementalBuilder
import org.eclipse.xtext.build.IndexState
import org.eclipse.xtext.build.Source2GeneratedMapping
import org.eclipse.xtext.generator.OutputConfiguration
import org.eclipse.xtext.generator.OutputConfigurationAdapter
import org.eclipse.xtext.java.resource.JavaConfig
import org.eclipse.xtext.mwe.PathTraverser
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
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest
import org.xtext.gradle.internal.protocol.IncrementalXtextBuilder

import static org.eclipse.xtext.util.UriUtil.createFolderURI

class XtextGradleBuilder implements IncrementalXtextBuilder {
	static val JAVA_LANGUAGE = "org.eclipse.xtext.java.Java"

	val index = new GradleResourceDescriptions
	val modelpathHashes = new ConcurrentHashMap<String, HashCode>
	val generatedMappings = new ConcurrentHashMap<String, Source2GeneratedMapping>
	val indexVersions = new ConcurrentHashMap<String, String>
	val sharedInjector = Guice.createInjector
	val incrementalbuilder = sharedInjector.getInstance(IncrementalBuilder)
	val debugInfoInstaller = sharedInjector.getInstance(DebugInfoInstaller)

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
		val containerHandle = gradleRequest.containerHandle
		val validator = new GradleValidationCallback(gradleRequest.logger)

		if (indexVersions.get(containerHandle) != gradleRequest.indexVersionOfGeneratedCode) {
			rebuildFromScratch(gradleRequest)
		}
		indexModelpath(gradleRequest)

		val request = new BuildRequest => [
			baseDir = createFolderURI(gradleRequest.projectDir)
			if(needsCleanBuild(gradleRequest)) {
				dirtyFiles = gradleRequest.allFiles.map[URI.createFileURI(absolutePath)].toList
				state = new IndexState
			} else {
				dirtyFiles = gradleRequest.dirtyFiles.map[URI.createFileURI(absolutePath)].toList
				deletedFiles = gradleRequest.deletedFiles.map[URI.createFileURI(absolutePath)].toList
				val indexChunk = index.getContainer(containerHandle)?.copy ?: new ResourceDescriptionsData(emptyList)
				val fileMappings = generatedMappings.get(containerHandle)?.copy ?: new Source2GeneratedMapping
				state = new IndexState(indexChunk, fileMappings)
			}

			afterValidate = validator

			preparResourceSet(containerHandle, state.resourceDescriptions, gradleRequest)
		]

		val result = doBuild(request, gradleRequest)

		if(!validator.isErrorFree) {
			throw new GradleException(validator.failureMessage)
		}

		val resultingIndex = result.indexState
		index.setContainer(containerHandle, resultingIndex.resourceDescriptions)
		generatedMappings.put(containerHandle, resultingIndex.fileMappings)
		indexVersions.put(containerHandle, gradleRequest.nextIndexVersion)
	}

	/**
	 * The index is kept in memory. The code on disk was generated from another state of it, for example by another
	 * Gradle daemon. The changes that Gradle reports are relative to that other state, so they cannot be applied.
	 */
	private def rebuildFromScratch(GradleBuildRequest gradleRequest) {
		gradleRequest.incremental = false
	}

	/**
	 * Updates the index of the model path. A build that is not incremental has no list of the changed entries, so it
	 * reads all of them.
	 */
	private def indexModelpath(GradleBuildRequest gradleRequest) {
		if (gradleRequest.modelpathFileExtensions.empty) {
			return
		}
		if (!gradleRequest.incremental) {
			gradleRequest.dirtyModelpathEntries += gradleRequest.allModelpathEntries
		}
		gradleRequest.dirtyModelpathEntries.forEach [ modelpathEntry |
			if (modelpathEntry.exists) {
				indexIfChanged(modelpathEntry, gradleRequest)
			} else {
				forget(modelpathEntry, gradleRequest)
			}
		]
	}

	/**
	 * An entry can stay on the model path after its file or folder was deleted.
	 */
	private def forget(File modelpathEntry, GradleBuildRequest gradleRequest) {
		val containerHandle = containerHandle(modelpathEntry, gradleRequest)
		index.removeContainer(containerHandle)
		modelpathHashes.remove(containerHandle)
	}

	private def indexIfChanged(File modelpathEntry, GradleBuildRequest gradleRequest) {
		val registry = IResourceServiceProvider.Registry.INSTANCE
		val containerHandle = containerHandle(modelpathEntry, gradleRequest)
		val models = new PathTraverser().findAllResourceUris(modelpathEntry.path) [ uri |
			gradleRequest.modelpathFileExtensions.contains(uri.fileExtension) && registry.getResourceServiceProvider(uri) !== null
		]
		val hash = hash(modelpathEntry, models)
		if (modelpathHashes.get(containerHandle) != hash) {
			val request = new BuildRequest => [
				indexOnly = true
				/*
				 * TODO incremental indexing
				 * Only mark files as dirty that have changed in the entry,
				 * detect the deleted ones and reuse the existing index chunk for unchanged ones.
				 */
				dirtyFiles += models

				val indexChunk = new ResourceDescriptionsData(emptyList)
				val fileMappings = new Source2GeneratedMapping
				state = new IndexState(indexChunk, fileMappings)
				preparResourceSet(containerHandle, indexChunk, gradleRequest)
			]

			val result = doBuild(request, gradleRequest)
			val resultingIndex = result.indexState
			index.setContainer(containerHandle, resultingIndex.resourceDescriptions)
			modelpathHashes.put(containerHandle, hash)
		}
	}

	/**
	 * Names the part of the index that holds the models of a model path entry.
	 * Builds that read other kinds of files from the same entry use another part.
	 */
	private def containerHandle(File modelpathEntry, GradleBuildRequest gradleRequest) {
		modelpathEntry.path + "?" + gradleRequest.modelpathFileExtensions.sort.join(",")
	}

	/**
	 * A folder is identified by the paths and contents of its models, an archive by its whole content.
	 */
	private def HashCode hash(File modelpathEntry, Iterable<URI> models) {
		val hasher = Hashing.sha256.newHasher
		if (modelpathEntry.isDirectory) {
			models.map[toFileString].sort.forEach [ model |
				hasher.putString(model, StandardCharsets.UTF_8)
				Files.asByteSource(new File(model)).copyTo(Funnels.asOutputStream(hasher))
			]
		} else {
			Files.asByteSource(modelpathEntry).copyTo(Funnels.asOutputStream(hasher))
		}
		hasher.hash
	}

	private def preparResourceSet(BuildRequest it, String containerHandle, ResourceDescriptionsData indexChunk, GradleBuildRequest gradleRequest) {
		resourceSet = sharedInjector.getInstance(XtextResourceSet) => [
			classpathURIContext = gradleRequest.jvmTypesLoader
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

	private def doBuild(BuildRequest request, GradleBuildRequest gradleRequest) {
		try {
			val registry = IResourceServiceProvider.Registry.INSTANCE
			if(needsCleanBuild(gradleRequest)) {
				doClean(gradleRequest)
			}
			incrementalbuilder.build(request, [uri|registry.getResourceServiceProvider(uri)])
		} finally {
			cleanup(gradleRequest, request)
		}
	}

	private def doClean(GradleBuildRequest request) {
		request.generatorConfigsByLanguage.values.map[outputConfigs].flatten.filter[cleanAutomatically].map[target].forEach [
			deleteRecursive
		]
	}

	private def void deleteRecursive(File file) {
		if(file.isDirectory) {
			file.listFiles.forEach[deleteRecursive]
		}
		file.delete
	}

	private def boolean needsCleanBuild(GradleBuildRequest request) {
		!request.incremental || !request.dirtyModelpathEntries.isEmpty || index.getContainer(request.containerHandle) === null
	}

	private def getJvmTypesLoader(GradleBuildRequest gradleRequest) {
		new NonCachingURLClassLoader(gradleRequest.allClasspathEntries.map[toURI.toURL],
			JdkClasses.of(gradleRequest.javaHome, gradleRequest.javaRelease))
	}

	private def cleanup(GradleBuildRequest gradleRequest, BuildRequest request) {
		val resourceSet = request.resourceSet
		val jvmTypesLoader = resourceSet.classpathURIContext
		if(jvmTypesLoader instanceof Closeable) {
			try {
				jvmTypesLoader.close
			} catch(Exception e) {
				gradleRequest.logger.debug("Couldn't close jvm types classloader", e)
			}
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
}
