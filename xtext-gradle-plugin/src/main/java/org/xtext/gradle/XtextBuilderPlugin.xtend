package org.xtext.gradle;

import com.google.common.base.CaseFormat
import java.io.File
import java.util.LinkedHashSet
import java.util.List
import java.util.Set
import java.util.concurrent.Callable
import javax.inject.Inject
import org.gradle.api.GradleException
import org.gradle.api.JavaVersion
import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.api.artifacts.Configuration
import org.gradle.api.artifacts.component.ModuleComponentIdentifier
import org.gradle.api.artifacts.component.ProjectComponentIdentifier
import org.gradle.api.attributes.AttributeContainer
import org.gradle.api.attributes.Bundling
import org.gradle.api.attributes.Category
import org.gradle.api.attributes.LibraryElements
import org.gradle.api.attributes.Usage
import org.gradle.api.attributes.java.TargetJvmEnvironment
import org.gradle.api.component.AdhocComponentWithVariants
import org.gradle.api.component.SoftwareComponentFactory
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.file.FileCollection
import org.gradle.api.file.FileTree
import org.gradle.api.file.SourceDirectorySet
import org.gradle.api.plugins.JavaPluginExtension
import org.gradle.api.provider.Provider
import org.gradle.api.specs.Spec
import org.gradle.api.tasks.SourceSet
import org.gradle.api.tasks.TaskProvider
import org.gradle.api.tasks.bundling.Jar
import org.gradle.api.tasks.compile.JavaCompile
import org.gradle.language.jvm.tasks.ProcessResources
import org.gradle.plugins.ide.eclipse.model.EclipseModel
import org.xtext.gradle.tasks.LanguageSettings
import org.xtext.gradle.tasks.XtextEclipseSettings
import org.xtext.gradle.tasks.XtextFormat
import org.xtext.gradle.tasks.XtextGenerate
import org.xtext.gradle.internal.ApplyFormat
import org.xtext.gradle.internal.CheckFormat
import org.xtext.gradle.internal.DefaultXtextSourceSetOutputs
import org.xtext.gradle.internal.CompilationStart
import org.xtext.gradle.internal.EclipsePreferenceMapper
import org.xtext.gradle.internal.DebugInfoSettings
import org.xtext.gradle.internal.InstallDebugInfo
import org.xtext.gradle.internal.LibrariesCanHaveModels
import org.xtext.gradle.internal.MinimumVersions
import org.xtext.gradle.internal.XtextBuilders
import org.xtext.gradle.internal.XtextLibraries

import static org.xtext.gradle.internal.FilesWithExtensions.*

class XtextBuilderPlugin implements Plugin<Project> {

	static val MODEL_JAR = "xtext-model-jar"
	static val MODELS_JAR_TASK_NAME = "xtextModelsJar"

	val SoftwareComponentFactory softwareComponentFactory
	Project project
	XtextExtension xtext
	Configuration xtextLanguages
	Provider<XtextBuilders> builders
	AdhocComponentWithVariants publishedModels
	ConfigurableFileCollection formattedFiles

	@Inject
	new(SoftwareComponentFactory softwareComponentFactory) {
		this.softwareComponentFactory = softwareComponentFactory
	}

	override void apply(Project project) {
		this.project = project

		project.pluginManager.apply("base")
		project.pluginManager.apply("jvm-ecosystem")
		project.dependencies.attributesSchema.attribute(Usage.USAGE_ATTRIBUTE).compatibilityRules.add(LibrariesCanHaveModels)

		xtext = project.extensions.create("xtext", XtextExtension);
		xtext.version.convention(project.provider[findXtextVersionInUse])
		xtext.version.finalizeValueOnRead
		builders = project.gradle.sharedServices.registerIfAbsent(XtextBuilders.NAME, XtextBuilders) []
		xtextLanguages = project.configurations.create("xtextLanguages") [
			description = "The Xtext languages that generate code in this project."
			canBeConsumed = false
			canBeResolved = false
		]
		publishedModels = softwareComponentFactory.adhoc("xtext")
		project.components.add(publishedModels)
		formattedFiles = project.objects.fileCollection
		createGeneratorTasks
		createFormatTasks
		configureDefaults
		integrateWithJavaPlugin
		letTestModelsReferToMainModels
		integrateWithEclipsePlugin
	}

	private def createGeneratorTasks() {
		xtext.sourceSets.all [ sourceSet |
			val generatorTask = project.tasks.register(sourceSet.generatorTaskName, XtextGenerate) [
				group = "build"
				description = '''Generates the code of the Xtext languages for the «sourceSet.name» source set.'''
				sourceDirectories.from(sourceSet.sources.sourceDirectories)
				sources.from(sourceSet.sources)
				val task = it
				xtext.languages.all [ language |
					task.languages.create(language.name).mirror(language, sourceSet)
				]
			]
			(sourceSet.output as DefaultXtextSourceSetOutputs).builtBy(generatorTask)
			createFormatterTask(sourceSet, generatorTask)
			setupXtextClasspath(sourceSet, generatorTask)
			setupModelpath(sourceSet, generatorTask)
		]
	}

	/**
	 * Creates the task that writes the formatted files of a source set into a folder of its own. It reads the sources
	 * like the generator does.
	 */
	private def createFormatterTask(XtextSourceSet sourceSet, TaskProvider<XtextGenerate> generatorTask) {
		val formatterTask = project.tasks.register(sourceSet.generatorTaskName + "Format", XtextFormat) [
			description = '''Organizes the imports of the files of the Xtext languages for the «sourceSet.name» source set and formats them into a folder of its own.'''
			val generator = generatorTask.get
			sourceDirectories.from(generator.sourceDirectories)
			sources.from(generator.sources)
			classpath.from(generator.classpath)
			annotationProcessorPath.from(generator.annotationProcessorPath)
			modelpath.from(generator.modelpath)
			xtextClasspath.from(generator.xtextClasspath)
			javaCompiler.convention(generator.javaCompiler)
			options.encoding.convention(generator.options.encoding)
			options.release.convention(generator.options.release)
			outputDirectory.convention(project.layout.buildDirectory.dir('''xtextFormat/«sourceSet.name»'''))
			val task = it
			xtext.languages.all [ language |
				task.languages.create(language.name).mirror(language, sourceSet)
			]
		]
		formattedFiles.from(formatterTask.flatMap[outputDirectory])
	}

	/**
	 * Creates the tasks that format the files of all source sets and that check whether they are formatted.
	 */
	private def createFormatTasks() {
		project.tasks.register(ApplyFormat.NAME, ApplyFormat) [
			group = "formatting"
			description = "Organizes the imports of the files of the Xtext languages and formats them."
			it.formattedFiles.from(this.formattedFiles)
		]
		project.tasks.register(CheckFormat.NAME, CheckFormat) [
			group = "verification"
			description = "Checks that the files of the Xtext languages are formatted."
			it.formattedFiles.from(this.formattedFiles)
			mustRunAfter(ApplyFormat.NAME)
		]
	}

	/**
	 * Makes the values that the build script set for a language the defaults of a task.
	 */
	private def void mirror(LanguageSettings settings, Language language, XtextSourceSet sourceSet) {
		val generator = language.generator
		settings.setup.convention(language.setup)
		settings.qualifiedName.convention(language.qualifiedName)
		settings.fileExtensions.convention(language.fileExtensions)
		settings.usesModelpath.convention(language.usesModelpath)
		settings.suppressWarningsAnnotation.convention(generator.suppressWarningsAnnotation)
		val javaVersionOfTheBuild = settings.javaSourceLevel.get
		settings.javaSourceLevel.convention(
			generator.javaSourceLevel.orElse(javaCompilerVersion(sourceSet)).orElse(javaVersionOfTheBuild))
		settings.generatedAnnotationActive.convention(generator.generatedAnnotation.active)
		settings.dateIncludedInGeneratedAnnotation.convention(generator.generatedAnnotation.includeDate)
		settings.generatedAnnotationComment.convention(generator.generatedAnnotation.comment)
		settings.preferences.convention(EclipsePreferenceMapper.preferencesWithSeverities(language))
		generator.outlets.all [ outlet |
			settings.outlets.create(outlet.name) => [
				cleanAutomatically.convention(outlet.cleanAutomatically)
				directory.convention(sourceSet.output.dir(outlet))
			]
		]
		generator.outlets.whenObjectRemoved [ outlet |
			settings.outlets.remove(settings.outlets.getByName(outlet.name))
		]
	}

	/**
	 * The Java version that the Java compiler of the source set is set to. It has no value when there is no such compiler.
	 */
	private def Provider<Integer> javaCompilerVersion(XtextSourceSet sourceSet) {
		project.provider [
			val java = project.extensions.findByType(JavaPluginExtension)
			val javaSourceSet = java?.sourceSets?.findByName(sourceSet.name)
			if (javaSourceSet === null) {
				return null
			}
			val javaCompile = project.tasks.named(javaSourceSet.compileJavaTaskName, JavaCompile).get
			javaCompile.options.release.orNull ?: majorVersion(javaCompile.sourceCompatibility)
		]
	}

	private def Integer majorVersion(Object javaVersion) {
		Integer.parseInt(JavaVersion.toVersion(javaVersion).majorVersion)
	}

	/**
	 * Installs the debug information of the languages after each run of the Java compiler.
	 * The debugger settings become an input of the compile task, so that all classes are compiled again when they change.
	 * The trace files are not an input. A change to any additional file input would make the Java compiler
	 * compile all classes again.
	 */
	private def installDebugInfo(JavaCompile javaCompile, XtextSourceSet sourceSet, TaskProvider<XtextGenerate> generatorTask) {
		val languages = debugInfoSettings(sourceSet)
		javaCompile.inputs.property("xtextDebugInfo", languages.map [
			toMap([fileExtensions.sort.join(",")], [sourceInstaller + (if (hideSyntheticVariables) " hiding synthetic variables" else "")])
		])
		javaCompile.doFirst(new CompilationStart)
		javaCompile.doLast(new InstallDebugInfo(
			languages,
			generatorTask.map[it.languages.map[setup.get].toSet],
			generatorTask.flatMap[options.encoding],
			project.files(generatorTask.map[xtextClasspath]),
			project.files(generatorTask.map[mainSources]),
			builders
		))
		javaCompile.usesService(builders)
	}

	private def Provider<List<DebugInfoSettings>> debugInfoSettings(XtextSourceSet sourceSet) {
		project.provider [
			xtext.languages.map [ language |
				new DebugInfoSettings(
					language.fileExtensions.get,
					language.debugger.sourceInstaller.get,
					language.debugger.hideSyntheticVariables.get,
					language.generator.outlets.filter[producesJava.get].map[sourceSet.output.dir(it).get.asFile].toSet
				)
			].filter[!javaDirectories.empty].toList
		]
	}

	/**
	 * The folders of a Java source directory set, together with the tasks that produce them. They are for the Xtext
	 * source set of the same name. A build can add an output folder of the generator to the Java source directory set.
	 * This leaves out such a folder, so that the generator does not read its own output.
	 */
	private def FileCollection foldersOf(SourceDirectorySet javaSources, XtextSourceSet xtextSourceSet) {
		javaSources.sourceDirectories.filter([ File folder |
			val outletFolders = outlets.map[xtextSourceSet.output.dir(it).get.asFile.normalized].toSet
			!outletFolders.contains(folder.normalized)
		] as Spec<File>)
	}

	private def getOutlets() {
		xtext.languages.map[generator.outlets].flatten
	}

	private def File normalized(File file) {
		file.toPath.toAbsolutePath.normalize.toFile
	}

	private def setupXtextClasspath(XtextSourceSet sourceSet, TaskProvider<XtextGenerate> generatorTask) {
		val xtextTooling = project.configurations.create(sourceSet.toolingConfigurationName) [
			description = '''Xtext and the languages that generate the code of the «sourceSet.name» source set.'''
			extendsFrom(xtextLanguages)
			resolveAsRuntimeClasspath
		]
		#[
			'org.eclipse.xtext:org.eclipse.xtext',
			'org.eclipse.xtext:org.eclipse.xtext.smap',
			'org.eclipse.xtext:org.eclipse.xtext.xbase',
			'org.eclipse.xtext:org.eclipse.xtext.java'
		].forEach [
			project.dependencies.add(xtextTooling.name, it)
		]
		project.dependencies.add(xtextTooling.name,
			project.dependencies.enforcedPlatform('''org.eclipse.xtext:xtext-dev-bom'''))

		generatorTask.configure [
			xtextClasspath.from(project.provider[if (supportedXtextVersion === null) project.files() else xtextTooling])
		]
		xtextTooling.withDependencies [
			val version = supportedXtextVersion
			if (version !== null) {
				xtextTooling.resolutionStrategy.eachDependency [
					if (requested.group == "org.eclipse.xtext" || requested.group == "org.eclipse.xtend") {
						useVersion(version)
					}
				]
			}
		]
	}

	private def setupModelpath(XtextSourceSet sourceSet, TaskProvider<XtextGenerate> generatorTask) {
		val models = project.configurations.create(sourceSet.modelsConfigurationName) [
			description = '''The projects and libraries whose models the «sourceSet.name» source set can refer to.'''
			canBeConsumed = false
			attributes[describeAsModels]
		]
		generatorTask.configure [
			modelpath.from(models)
		]
		if (sourceSet.name == "main") {
			offerModels(sourceSet, models)
		}
	}

	/**
	 * Offers the models of a source set to the projects that depend on this one, as a jar of a variant of its own.
	 * The jar only contains the files of the languages that use the model path. So the projects that read it do not
	 * search all source folders of this one. The jar is the same on every machine. So the generators of those projects
	 * can take their results from the build cache.
	 */
	private def offerModels(XtextSourceSet sourceSet, Configuration models) {
		val modelsJar = project.tasks.register(MODELS_JAR_TASK_NAME, Jar) [
			group = "build"
			description = "Assembles a jar with the models that other projects can refer to."
			archiveClassifier.set("models")
			preserveFileTimestamps = false
			reproducibleFileOrder = true
			from([modelsIn(sourceSet)] as Callable<FileTree>)
		]
		val modelElements = project.configurations.create("xtextModelElements") [
			description = "The models that other projects can refer to."
			canBeResolved = false
			extendsFrom(models)
			attributes[describeAsModelJar]
			outgoing.artifact(modelsJar)
		]
		letModelsBePublished(modelElements)
	}

	private def FileTree modelsIn(XtextSourceSet sourceSet) {
		withExtensions(sourceSet.sources, modelFileExtensions)
	}

	private def Set<String> getModelFileExtensions() {
		xtext.languages.filter[usesModelpath.get].map[fileExtensions.get].flatten.toSet
	}

	/**
	 * A Java library publishes the jar with its models along with its other variants.
	 * Every other project can publish the models as a component of their own, called xtext.
	 */
	private def letModelsBePublished(Configuration modelElements) {
		publishedModels.addModelsJar(modelElements)
		project.pluginManager.withPlugin("java") [
			(project.components.getByName("java") as AdhocComponentWithVariants).addModelsJar(modelElements)
		]
	}

	/**
	 * A project without models publishes no jar for them.
	 */
	private def addModelsJar(AdhocComponentWithVariants component, Configuration modelElements) {
		component.addVariantsFromConfiguration(modelElements) [
			if (modelFileExtensions.empty) {
				skip
			}
		]
	}

	/**
	 * Describes the models of a library, in whatever form they come.
	 * Gradle takes the jar of a library that does not offer its models.
	 */
	private def void describeAsModels(AttributeContainer attributes) {
		val objects = project.objects
		attributes.attribute(Usage.USAGE_ATTRIBUTE, objects.named(Usage, LibrariesCanHaveModels.MODELS))
		attributes.attribute(Category.CATEGORY_ATTRIBUTE, objects.named(Category, Category.LIBRARY))
	}

	private def void describeAsModelJar(AttributeContainer attributes) {
		describeAsModels(attributes)
		attributes.attribute(LibraryElements.LIBRARY_ELEMENTS_ATTRIBUTE, project.objects.named(LibraryElements, MODEL_JAR))
	}

	/**
	 * The model jars of the projects on the compile classpath of a Java source set.
	 * This leaves out a project that does not offer one, and does not search its Java jar for models.
	 */
	private def FileCollection modelsOnTheCompileClasspath(SourceSet javaSourceSet) {
		project.configurations.getByName(javaSourceSet.compileClasspathConfigurationName).incoming.artifactView [
			withVariantReselection
			lenient = true
			componentFilter[it instanceof ProjectComponentIdentifier]
			attributes[describeAsModelJar]
		].files
	}

	private def void resolveAsRuntimeClasspath(Configuration configuration) {
		val objects = project.objects
		configuration.canBeConsumed = false
		configuration.attributes [
			attribute(Usage.USAGE_ATTRIBUTE, objects.named(Usage, Usage.JAVA_RUNTIME))
			attribute(Category.CATEGORY_ATTRIBUTE, objects.named(Category, Category.LIBRARY))
			attribute(LibraryElements.LIBRARY_ELEMENTS_ATTRIBUTE, objects.named(LibraryElements, LibraryElements.JAR))
			attribute(Bundling.BUNDLING_ATTRIBUTE, objects.named(Bundling, Bundling.EXTERNAL))
			attribute(TargetJvmEnvironment.TARGET_JVM_ENVIRONMENT_ATTRIBUTE, objects.named(TargetJvmEnvironment, TargetJvmEnvironment.STANDARD_JVM))
		]
	}

	private def String getSupportedXtextVersion() {
		val version = xtext.version.orNull
		if (version !== null && !MinimumVersions.isSupportedXtextVersion(version)) {
			throw new GradleException('''Xtext «version» is no longer supported. The minimum version is «MinimumVersions.XTEXT»''')
		}
		version
	}

	/**
	 * The version of the Xtext libraries that the project depends on already.
	 * This searches the languages first, then the compile classpaths of the Java source sets.
	 */
	private def String findXtextVersionInUse() {
		val languages = project.configurations.detachedConfiguration
		languages.dependencies.addAllLater(project.provider[xtextLanguages.allDependencies])
		languages.resolveAsRuntimeClasspath
		val classpaths = newArrayList(languages)
		val java = project.extensions.findByType(JavaPluginExtension)
		if (java !== null) {
			classpaths += java.sourceSets.map[project.configurations.getByName(compileClasspathConfigurationName)]
		}
		classpaths.map[incoming.resolutionResult.allComponents].flatten.map[id].filter(ModuleComponentIdentifier).map [
			XtextLibraries.xtextVersionOf(group, module, version)
		].filterNull.head
	}

	private def configureDefaults() {
		xtext.languages.all [ language |
			language.fileExtensions.convention(project.provider[#{language.name}])
			language.qualifiedName.convention(language.setup.map[it.replace("StandaloneSetup", "")])
			language.usesModelpath.convention(true)
			language.generator.outlets.create(Outlet.DEFAULT_OUTLET)
			language.generator.suppressWarningsAnnotation.convention(true)
			language.generator.generatedAnnotation.active.convention(false)
			language.generator.generatedAnnotation.includeDate.convention(false)
			language.debugger.sourceInstaller.convention(SourceInstaller.SMAP)
			language.debugger.hideSyntheticVariables.convention(true)
			language.generator.outlets.all [ outlet |
				outlet.producesJava.convention(false)
				outlet.producesResources.convention(false)
				outlet.cleanAutomatically.convention(true)
				xtext.sourceSets.all [ sourceSet |
					sourceSet.output.dir(outlet).convention(
						project.layout.buildDirectory.dir('''«language.name»«outlet.folderFragment»/«sourceSet.name»'''))
				]
			]
		]
	}

	private def getFolderFragment(Outlet outlet) {
		if (outlet.name == Outlet.DEFAULT_OUTLET) {
			""
		} else {
			CaseFormat.LOWER_UNDERSCORE.to(CaseFormat.UPPER_CAMEL, outlet.name)
		}
	}

	private def integrateWithJavaPlugin() {
		project.pluginManager.withPlugin("java-base") [
			project.pluginManager.apply(XtextJavaLanguagePlugin)
			val java = project.extensions.getByType(JavaPluginExtension)
			java.sourceSets.all [ javaSourceSet |
				val javaCompile = project.tasks.named(javaSourceSet.compileJavaTaskName, JavaCompile)
				xtext.sourceSets.maybeCreate(javaSourceSet.name) => [ xtextSourceSet |
					val generatorTask = project.tasks.named(xtextSourceSet.generatorTaskName, XtextGenerate)
					xtextSourceSet.sources.srcDir(foldersOf(javaSourceSet.java, xtextSourceSet))
					xtextSourceSet.sources.srcDir(foldersOf(javaSourceSet.resources, xtextSourceSet))
					javaSourceSet.allSource.srcDir(project.files([
						val directoriesUnknownToJava = new LinkedHashSet(xtextSourceSet.sources.srcDirs)
						directoriesUnknownToJava.removeAll(javaSourceSet.java.srcDirs)
						directoriesUnknownToJava.removeAll(javaSourceSet.resources.srcDirs)
						directoriesUnknownToJava
					] as Callable<Set<File>>).builtBy(xtextSourceSet.sources.sourceDirectories))
					val generatedJava = project.objects.sourceDirectorySet("xtextGeneratedJava",
						'''«javaSourceSet.name» Java source generated by Xtext''')
					generatedJava.include("**/*.java")
					generatedJava.srcDir(project.files([
						outlets.filter[producesJava.get].map[xtextSourceSet.output.dir(it)].toList
					] as Callable<List<DirectoryProperty>>).builtBy(generatorTask))
					javaSourceSet.allJava.source(generatedJava)
					javaSourceSet.allSource.source(generatedJava)
					val generatedResources = project.files([
						outlets.filter[producesResources.get].map[xtextSourceSet.output.dir(it)].toList
					] as Callable<List<DirectoryProperty>>).builtBy(generatorTask)
					javaSourceSet.allSource.srcDir(generatedResources)
					project.tasks.named(javaSourceSet.processResourcesTaskName, ProcessResources).configure [
						from(generatedResources)
					]
					javaCompile.configure [
						source(generatedJava)
						installDebugInfo(xtextSourceSet, generatorTask)
					]
					generatorTask.configure [
						options.encoding.convention(project.provider[javaCompile.get.options.encoding ?: "UTF-8"])
						options.release.convention(javaCompile.flatMap[options.release])
						javaCompiler.convention(javaCompile.flatMap[it.javaCompiler])
						classpath.from(project.provider[javaSourceSet.compileClasspath])
						annotationProcessorPath.from(project.provider[javaSourceSet.annotationProcessorPath])
						modelpath.from(modelsOnTheCompileClasspath(javaSourceSet))
					]
				]
			]
		]
	}

	/**
	 * The Java plugin lets the tests of a project use its main code. The same holds for the models.
	 */
	private def letTestModelsReferToMainModels() {
		project.pluginManager.withPlugin("java") [
			val testGenerator = xtext.sourceSets.getByName(SourceSet.TEST_SOURCE_SET_NAME).generatorTaskName
			project.tasks.named(testGenerator, XtextGenerate).configure [
				modelpath.from(project.tasks.named(MODELS_JAR_TASK_NAME))
			]
		]
	}

	private def integrateWithEclipsePlugin() {
		project.pluginManager.withPlugin("eclipse") [
			val settingsTask = project.tasks.register("xtextEclipseSettings", XtextEclipseSettings) [
				group = "ide"
				description = "Writes the Eclipse settings of the Xtext languages."
				preferences.set(project.provider [
					val java = project.extensions.findByType(JavaPluginExtension)
					val javaVersion = if (java !== null) majorVersion(java.sourceCompatibility)
					new EclipsePreferenceMapper(project.projectDir, xtext, javaVersion).preferencesByLanguage
				])
			]

			val eclipse = project.extensions.getByType(EclipseModel)
			eclipse.project.buildCommand("org.eclipse.xtext.ui.shared.xtextBuilder")
			eclipse.project.natures("org.eclipse.xtext.ui.shared.xtextNature")
			eclipse.synchronizationTasks(settingsTask)
		]
	}

}
