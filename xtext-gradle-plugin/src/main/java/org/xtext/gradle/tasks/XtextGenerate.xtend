package org.xtext.gradle.tasks;

import com.google.common.io.Files
import java.io.File
import java.util.List
import java.util.UUID
import java.util.concurrent.Callable
import org.eclipse.xtend.lib.annotations.FinalFieldsConstructor
import org.gradle.api.Action
import org.gradle.api.DefaultTask
import org.gradle.api.GradleException
import org.gradle.api.JavaVersion
import org.gradle.api.NamedDomainObjectContainer
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.FileCollection
import org.gradle.api.file.FileTree
import org.gradle.api.file.RegularFileProperty
import org.gradle.api.provider.Property
import org.gradle.api.specs.Spec
import org.gradle.api.tasks.Classpath
import org.gradle.api.tasks.IgnoreEmptyDirectories
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.Internal
import org.gradle.api.tasks.LocalState
import org.gradle.api.tasks.Nested
import org.gradle.api.tasks.Optional
import org.gradle.api.tasks.OutputDirectories
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.services.ServiceReference
import org.gradle.api.tasks.SkipWhenEmpty
import org.gradle.api.tasks.TaskAction
import org.gradle.work.ChangeType
import org.gradle.work.DisableCachingByDefault
import org.gradle.work.Incremental
import org.gradle.jvm.toolchain.JavaCompiler
import org.gradle.work.InputChanges
import org.xtext.gradle.internal.protocol.GradleBuildRequest
import org.xtext.gradle.internal.protocol.GradleGeneratorConfig
import org.xtext.gradle.internal.protocol.GradleOutputConfig
import org.xtext.gradle.internal.XtextBuilders

import static java.nio.charset.StandardCharsets.UTF_8

/**
 * Validates the files of Xtext languages and generates code from them.
 */
@DisableCachingByDefault(because = "Build cache support is not implemented")
abstract class XtextGenerate extends DefaultTask {

	val projectName = project.name

	val projectDir = project.projectDir

	val models = project.files([readFromModelpath] as Callable<List<FileCollection>>)

	new() {
		options.incremental.convention(true)
		options.encoding.convention("UTF-8")
		indexVersionFile.convention(project.layout.buildDirectory.file('''tmp/«name»/xtext-index-version'''))
		languages.configureEach [ language |
			language.qualifiedName.convention(language.setup.map[replace("StandaloneSetup", "")])
			language.fileExtensions.convention(#{language.name})
			language.usesModelpath.convention(true)
			language.suppressWarningsAnnotation.convention(true)
			language.javaSourceLevel.convention(Integer.parseInt(JavaVersion.current.majorVersion))
			language.generatedAnnotationActive.convention(false)
			language.dateIncludedInGeneratedAnnotation.convention(false)
			language.outlets.configureEach[cleanAutomatically.convention(true)]
		]
	}

	/**
	 * The root directories of the sources. Xtext uses them to tell where a source file belongs.
	 */
	@Internal
	abstract def ConfigurableFileCollection getSourceDirectories()

	/**
	 * The files of the languages and all other files that they can refer to, for example Java sources.
	 */
	@InputFiles
	@Incremental
	@PathSensitive(PathSensitivity.ABSOLUTE)
	abstract def ConfigurableFileCollection getSources()

	@Nested
	abstract def NamedDomainObjectContainer<LanguageSettings> getLanguages()

	def void languages(Action<? super NamedDomainObjectContainer<LanguageSettings>> action) {
		action.execute(languages)
	}

	/**
	 * The libraries with the Java types that the sources can refer to.
	 */
	@Classpath
	abstract def ConfigurableFileCollection getClasspath()

	/**
	 * The folders and archives with the models that the sources can refer to. The task only reads it when one of the
	 * languages uses the model path. Otherwise Gradle does not even build its models.
	 */
	@Internal
	abstract def ConfigurableFileCollection getModelpath()

	/**
	 * What the task reads from the model path: the files of the languages in its folders, and its archives as a whole.
	 * Their order counts, because Xtext searches the model path in its order.
	 */
	@Classpath
	@Incremental
	def FileCollection getModels() {
		models
	}

	/**
	 * The libraries that contain Xtext and the languages.
	 */
	@Classpath
	abstract def ConfigurableFileCollection getXtextClasspath()

	/**
	 * The Java compiler that compiles the generated code. The files can refer to the classes of its JDK, as the compiler
	 * does. Without it, they can refer to the classes of the JDK that runs the build. By default it is the Java compiler
	 * of the source set.
	 */
	@Nested
	@Optional
	abstract def Property<JavaCompiler> getJavaCompiler()

	@Nested
	abstract def XtextBuilderOptions getOptions()

	def void options(Action<? super XtextBuilderOptions> action) {
		action.execute(options)
	}

	/**
	 * Names the state of the Xtext index that the generated code was made from. The index is kept in the memory of
	 * one Gradle daemon. When the daemon that runs this task does not have that state, everything is generated again.
	 */
	@LocalState
	abstract def RegularFileProperty getIndexVersionFile()

	@InputFiles
	@SkipWhenEmpty
	@IgnoreEmptyDirectories
	@PathSensitive(PathSensitivity.ABSOLUTE)
	def FileTree getMainSources() {
		val patterns = languages.filter[!outlets.empty].map[fileExtensions.get].flatten.map["**/*." + it].toSet
		sources.asFileTree.matching [
			if (patterns.empty) {
				exclude("**")
			} else {
				include(patterns)
			}
		]
	}

	@ServiceReference(XtextBuilders.NAME)
	abstract def Property<XtextBuilders> getBuilders()

	@OutputDirectories
	def getOutputDirectories() {
		languages.map[outlets].flatten.filter[cleanAutomatically.get].map[directory].toList
	}

	@TaskAction
	def generate(InputChanges inputs) {
		if (xtextClasspath.empty) {
			throw new GradleException('''The Xtext classpath of «path» is empty. The plugin fills it when it knows the Xtext version. Set xtext.version, or add the Xtext libraries to the xtextLanguages configuration or to the compile classpath of a Java source set.''')
		}
		val request = createBuildRequest
		addIncrementalInputs(request, inputs)
		val indexVersionFile = indexVersionFile.get.asFile
		request.indexVersionOfGeneratedCode = if (indexVersionFile.exists) Files.asCharSource(indexVersionFile, UTF_8).read
		request.nextIndexVersion = UUID.randomUUID.toString
		builders.get.withBuilder(languages.map[setup.get].toSet, options.encoding.get, xtextClasspath.files) [
			build(request)
		]
		Files.createParentDirs(indexVersionFile)
		Files.asCharSink(indexVersionFile, UTF_8).write(request.nextIndexVersion)
	}

	private def createBuildRequest() {
		val languagesByQualifiedName = languages.toMap[qualifiedName.get]
		new GradleBuildRequest => [
			it.projectName = this.projectName
			it.projectDir = this.projectDir
			it.containerHandle = this.containerHandle
			allFiles += sources.files
			allClasspathEntries += classpath.files
			it.modelpathFileExtensions += this.modelpathFileExtensions
			if (!it.modelpathFileExtensions.empty) {
				allModelpathEntries += modelpath.files
			}
			val compiler = javaCompiler.orNull
			if (compiler !== null) {
				javaHome = compiler.metadata.installationPath.asFile
				val release = options.release.orNull
				if (release !== null && release < compiler.metadata.languageVersion.asInt) {
					javaRelease = release
				}
			}
			sourceFolders += sourceDirectories.files
			generatorConfigsByLanguage += languagesByQualifiedName.mapValues[toGeneratorConfig]
			preferencesByLanguage += languagesByQualifiedName.mapValues[preferences.get]
			it.logger = this.logger
		]
	}

	private def getModelpathFileExtensions() {
		languages.filter[usesModelpath.get].map[fileExtensions.get].flatten.toSet
	}

	private def List<FileCollection> readFromModelpath() {
		val patterns = modelpathFileExtensions.map["**/*." + it]
		if (patterns.empty) {
			return emptyList
		}
		modelpath.files.map [ modelpathEntry |
			val entry = modelpath.filter(new IsEntry(modelpathEntry))
			val modelsInFolder = entry.asFileTree.matching[include(patterns)]
			#[entry.filter(new IsArchive), modelsInFolder]
		].flatten.toList
	}

	private def getContainerHandle() {
		projectDir + ':' + name
	}

	private def toGeneratorConfig(LanguageSettings language) {
		new GradleGeneratorConfig => [
			generateSyntheticSuppressWarnings = language.suppressWarningsAnnotation.get
			generateGeneratedAnnotation = language.generatedAnnotationActive.get
			includeDateInGeneratedAnnotation = language.dateIncludedInGeneratedAnnotation.get
			generatedAnnotationComment = language.generatedAnnotationComment.orNull
			javaSourceLevel = language.javaSourceLevel.get
			outputConfigs = language.outlets.map [ outlet |
				new GradleOutputConfig => [
					outletName = outlet.name
					target = outlet.directory.get.asFile
					cleanAutomatically = outlet.cleanAutomatically.get
				]
			].toSet
		]
	}

	private def addIncrementalInputs(GradleBuildRequest request, InputChanges inputs) {
		request.incremental = options.incremental.get && inputs.incremental
		inputs.getFileChanges(sources).forEach [
			if (changeType == ChangeType.REMOVED) {
				request.deletedFiles += file
			} else {
				request.dirtyFiles += file
			}
		]
		val modelpathEntries = modelpath.files
		inputs.getFileChanges(models).forEach [ change |
			val modelpathEntry = modelpathEntries.findFirst[change.file.toPath.startsWith(toPath)]
			if (modelpathEntry !== null) {
				request.dirtyModelpathEntries += modelpathEntry
			} else {
				request.incremental = false
			}
		]
	}

	private static class IsArchive implements Spec<File> {
		override isSatisfiedBy(File modelpathEntry) {
			modelpathEntry.isFile
		}
	}

	@FinalFieldsConstructor
	private static class IsEntry implements Spec<File> {
		val File entry

		override isSatisfiedBy(File modelpathEntry) {
			modelpathEntry == entry
		}
	}
}
