package org.xtext.gradle.tasks;

import java.io.File
import java.util.List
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
import org.gradle.api.provider.Property
import org.gradle.api.services.ServiceReference
import org.gradle.api.specs.Spec
import org.gradle.api.tasks.Classpath
import org.gradle.api.tasks.IgnoreEmptyDirectories
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.Internal
import org.gradle.api.tasks.Nested
import org.gradle.api.tasks.Optional
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.SkipWhenEmpty
import org.gradle.jvm.toolchain.JavaCompiler
import org.gradle.work.DisableCachingByDefault
import org.gradle.work.Incremental
import org.xtext.gradle.internal.XtextBuilders
import org.xtext.gradle.internal.protocol.GradleBuildRequest
import org.xtext.gradle.internal.protocol.GradleGeneratorConfig
import org.xtext.gradle.internal.protocol.GradleOutputConfig
import org.xtext.gradle.internal.protocol.IncrementalXtextBuilder

import static org.xtext.gradle.internal.FilesWithExtensions.*

/**
 * A task that reads the files of Xtext languages with the Xtext builder, together with everything that they can refer
 * to.
 */
@DisableCachingByDefault(because = "Each subclass decides whether its outputs can be cached")
abstract class XtextSourceTask extends DefaultTask {

	val projectName = project.name

	val projectDir = project.projectDir

	val models = project.files([readFromModelpath] as Callable<List<FileCollection>>)

	new() {
		options.incremental.convention(true)
		options.encoding.convention("UTF-8")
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
	@PathSensitive(PathSensitivity.RELATIVE)
	abstract def ConfigurableFileCollection getSources()

	@Nested
	abstract def NamedDomainObjectContainer<LanguageSettings> getLanguages()

	def void languages(Action<? super NamedDomainObjectContainer<LanguageSettings>> action) {
		action.execute(languages)
	}

	/**
	 * The libraries with the Java types that the sources can refer to. When it changes, the builder only generates the
	 * sources again that refer to a changed class. A class counts as changed when Xtext reads it differently, for
	 * example when its members or their order change, but not when only the code of its methods changes. The builder
	 * does not track changes to other files on the classpath. Models that the sources refer to belong on the model
	 * path.
	 */
	@Classpath
	@Incremental
	abstract def ConfigurableFileCollection getClasspath()

	/**
	 * The libraries with the active annotations that the sources use, together with the libraries that these need to
	 * run. Xtend's own active annotations, like @Accessors, need nothing here.
	 */
	@Classpath
	abstract def ConfigurableFileCollection getAnnotationProcessorPath()

	/**
	 * The folders and archives with the models that the sources can refer to. The task only reads it when one of the
	 * languages uses the model path. Otherwise Gradle does not even build its models.
	 */
	@Internal
	abstract def ConfigurableFileCollection getModelpath()

	/**
	 * What the task reads from the model path: the files of the languages in its folders, and its archives as a whole.
	 * Their order counts, because Xtext searches the model path in its order. The builder compares the models with its
	 * index itself. Other changes, like those to the classes in an archive, do not regenerate anything.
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
	 * The files of the languages with outlets. The files of the other languages are only read.
	 */
	@InputFiles
	@SkipWhenEmpty
	@IgnoreEmptyDirectories
	@PathSensitive(PathSensitivity.RELATIVE)
	def FileTree getMainSources() {
		withExtensions(sources.asFileTree, languages.filter[!outlets.empty].map[fileExtensions.get].flatten)
	}

	@ServiceReference(XtextBuilders.NAME)
	abstract def Property<XtextBuilders> getBuilders()

	/**
	 * The path of a file relative to the project, with forward slashes. The absolute path for a file on another drive.
	 */
	protected def String relativeToProject(File file) {
		val project = projectDir.toPath
		val path = file.toPath
		if (path.root != project.root) {
			return path.toString
		}
		project.relativize(path).toString.replace(File.separatorChar, '/')
	}

	/**
	 * Runs the work on the builder for the languages of this task.
	 */
	protected def void withBuilder((IncrementalXtextBuilder)=>void work) {
		if (xtextClasspath.empty) {
			throw new GradleException('''The Xtext classpath of «path» is empty. The plugin fills it when it knows the Xtext version. Set xtext.version, or add the Xtext libraries to the xtextLanguages configuration or to the compile classpath of a Java source set.''')
		}
		builders.get.withBuilder(languages.map[setup.get].toSet, options.encoding.get, xtextClasspath.files, work)
	}

	/**
	 * Fills the request with the files of this task and with everything that they can refer to.
	 */
	protected def void describeSources(GradleBuildRequest request) {
		val languagesByQualifiedName = languages.toMap[qualifiedName.get]
		request => [
			it.projectName = this.projectName
			it.projectDir = this.projectDir
			allFiles += sources.files
			allClasspathEntries += classpath.files
			it.annotationProcessorPath += this.annotationProcessorPath.files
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
		val extensions = modelpathFileExtensions
		if (extensions.empty) {
			return emptyList
		}
		modelpath.files.map [ modelpathEntry |
			val entry = modelpath.filter(new IsEntry(modelpathEntry))
			#[entry.filter(new IsArchive), withExtensions(entry.asFileTree, extensions)]
		].flatten.toList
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
