package org.xtext.gradle;

import java.io.File
import java.util.LinkedHashSet
import java.util.Set
import java.util.concurrent.Callable
import org.apache.maven.artifact.versioning.ComparableVersion
import org.gradle.api.GradleException
import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.api.artifacts.Configuration
import org.gradle.api.file.FileTree
import org.gradle.api.plugins.JavaBasePlugin
import org.gradle.api.plugins.JavaPluginExtension
import org.gradle.api.provider.Provider
import org.gradle.api.tasks.Delete
import org.gradle.api.tasks.TaskProvider
import org.gradle.api.tasks.compile.JavaCompile
import org.gradle.plugins.ide.eclipse.EclipsePlugin
import org.gradle.plugins.ide.eclipse.model.EclipseModel
import org.xtext.gradle.protocol.GradleInstallDebugInfoRequest.SourceInstaller
import org.xtext.gradle.tasks.Language
import org.xtext.gradle.tasks.LanguageSettings
import org.xtext.gradle.tasks.Outlet
import org.xtext.gradle.tasks.OutletSettings
import org.xtext.gradle.tasks.XtextEclipseSettings
import org.xtext.gradle.tasks.XtextExtension
import org.xtext.gradle.tasks.XtextGenerate
import org.xtext.gradle.tasks.XtextSourceDirectorySet
import org.xtext.gradle.tasks.internal.EclipsePreferenceMapper
import org.xtext.gradle.tasks.internal.GeneratedFilesService
import org.xtext.gradle.tasks.internal.InstallDebugInfo

class XtextBuilderPlugin implements Plugin<Project> {

	Project project
	XtextExtension xtext
	Configuration xtextLanguages
	Provider<GeneratedFilesService> generatedFilesService

	override void apply(Project project) {
		this.project = project

		project.plugins.apply("base")
		project.plugins.apply("jvm-ecosystem")

		xtext = project.extensions.create("xtext", XtextExtension);
		xtextLanguages = project.configurations.create("xtextLanguages")
		generatedFilesService = project.gradle.sharedServices.registerIfAbsent(GeneratedFilesService.NAME, GeneratedFilesService)[]
		createGeneratorTasks
		configureDefaults
		integrateWithJavaPlugin
		integrateWithEclipsePlugin
	}

	private def createGeneratorTasks() {
		xtext.sourceSets.all [ sourceSet |
			val generatorTask = project.tasks.register(sourceSet.generatorTaskName, XtextGenerate) [
				sourceDirectories.from([sourceSet.srcDirs] as Callable<Set<File>>)
				sources.from([sourceSet.files] as Callable<FileTree>)
				languages.set(project.provider[xtext.languages.map[toSettings(sourceSet)].toList])
				options.incremental.convention(true)
				options.encoding.convention("UTF-8")
				it.generatedFilesService.set(generatedFilesService)
				usesService(generatedFilesService)
			]
			setupXtextClasspath(sourceSet, generatorTask)
			project.tasks.register('clean' + sourceSet.generatorTaskName.toFirstUpper, Delete) [
				delete([
					xtext.languages.map[generator.outlets].flatten.filter[cleanAutomatically.get].map [
						sourceSet.output.getDir(it)
					].toSet
				] as Callable<Set<File>>)
			]
		]
	}

	private def toSettings(Language language, XtextSourceDirectorySet sourceSet) {
		new LanguageSettings => [
			name = language.name
			qualifiedName = language.qualifiedName.get
			setup = language.setup.get
			fileExtensions = newLinkedHashSet(language.fileExtensions.get)
			suppressWarningsAnnotation = language.generator.suppressWarningsAnnotation.get
			javaSourceLevel = language.generator.javaSourceLevel.orNull
			generatedAnnotationActive = language.generator.generatedAnnotation.active.get
			dateIncludedInGeneratedAnnotation = language.generator.generatedAnnotation.includeDate.get
			generatedAnnotationComment = language.generator.generatedAnnotation.comment.orNull
			sourceInstaller = language.debugger.sourceInstaller.get
			hideSyntheticVariables = language.debugger.hideSyntheticVariables.get
			preferences = newLinkedHashMap
			language.preferences.get.forEach[key, value|preferences.put(key, value.toString)]
			language.validator.severities.get.forEach[code, severity|preferences.put(code, severity.toString)]
			outlets = language.generator.outlets.map [ outlet |
				new OutletSettings => [
					name = outlet.name
					cleanAutomatically = outlet.cleanAutomatically.get
					directory = sourceSet.output.getDir(outlet)
				]
			].toList
		]
	}

	private def setupXtextClasspath(XtextSourceDirectorySet sourceSet, TaskProvider<XtextGenerate> generatorTask) {
		val xtextTooling = project.configurations.create(sourceSet.qualifyConfigurationName("xtextTooling"))
		xtextTooling.extendsFrom(xtextLanguages)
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

		val xtextVersion = new LazyXtextVersion(xtext, xtextLanguages, generatorTask)
		generatorTask.configure [
			xtextClasspath.from(project.provider[if (xtextVersion.getVersion === null) project.files() else xtextTooling])
		]
		xtextTooling.resolutionStrategy.eachDependency [
			val version = xtextVersion.getVersion
			if (version === null) {
				return
			}
			if (requested.group == "org.eclipse.xtext" || requested.group == "org.eclipse.xtend") {
				useVersion(version)
			}
		]
	}

	private def configureDefaults() {
		xtext.languages.all [ language |
			language.fileExtensions.convention(project.provider[#{language.name}])
			language.qualifiedName.convention(language.setup.map[it.replace("StandaloneSetup", "")])
			language.generator.outlets.create(Outlet.DEFAULT_OUTLET)
			language.generator.suppressWarningsAnnotation.convention(true)
			language.generator.generatedAnnotation.active.convention(false)
			language.generator.generatedAnnotation.includeDate.convention(false)
			language.debugger.sourceInstaller.convention(SourceInstaller.NONE.name)
			language.debugger.hideSyntheticVariables.convention(true)
			language.generator.outlets.all [ outlet |
				outlet.producesJava.convention(false)
				outlet.cleanAutomatically.convention(true)
				xtext.sourceSets.all [ sourceSet |
					val output = sourceSet.output
					output.dir(outlet, project.layout.buildDirectory.dir('''«language.name»«outlet.folderFragment»/«sourceSet.name»'''))
				]
			]
		]
	}

	private def integrateWithJavaPlugin() {
		project.plugins.withType(JavaBasePlugin) [
			project.apply[plugin(XtextJavaLanguagePlugin)]
			val java = project.extensions.getByType(JavaPluginExtension)
			xtext.languages.all [
				generator.javaSourceLevel.convention(project.provider[java.sourceCompatibility.majorVersion])
			]
			java.sourceSets.all [ javaSourceSet |
				val javaCompile = project.tasks.named(javaSourceSet.compileJavaTaskName, JavaCompile)
				xtext.sourceSets.maybeCreate(javaSourceSet.name) => [ xtextSourceSet |
					val generatorTask = project.tasks.named(xtextSourceSet.generatorTaskName, XtextGenerate)
					xtextSourceSet.srcDirs([javaSourceSet.java.srcDirs] as Callable<Set<File>>)
					xtextSourceSet.srcDirs([javaSourceSet.resources.srcDirs] as Callable<Set<File>>)
					javaSourceSet.allSource.srcDirs([
						val dslSources = new LinkedHashSet(xtextSourceSet.srcDirs)
						dslSources.removeAll(javaSourceSet.java.srcDirs)
						dslSources.removeAll(javaSourceSet.resources.srcDirs)
						dslSources
					] as Callable<Set<File>>)
					javaSourceSet.java.srcDirs([
						val javaProducingOutlets = xtext.languages.map[generator.outlets].flatten.filter[producesJava.get]
						project.files(javaProducingOutlets.map[xtextSourceSet.output.getDir(it)]).builtBy(generatorTask)
					] as Callable<Iterable<File>>)
					javaCompile.configure [
						dependsOn(generatorTask)
						usesService(generatedFilesService)
						doLast(new InstallDebugInfo(
							generatorTask.flatMap[languages],
							generatorTask.flatMap[options.encoding],
							project.files(generatorTask.map[xtextClasspath]),
							project.files(generatorTask.map[mainSources]),
							generatedFilesService
						))
					]
					generatorTask.configure [
						options.encoding.convention(project.provider[javaCompile.get.options.encoding ?: "UTF-8"])
						classpath.from(project.provider[javaSourceSet.compileClasspath])
					]
				]
			]
		]
	}

	private def integrateWithEclipsePlugin() {
		project.plugins.withType(EclipsePlugin) [
			val settingsTask = project.tasks.register("xtextEclipseSettings", XtextEclipseSettings) [
				preferences.set(project.provider[new EclipsePreferenceMapper(project.projectDir, xtext).preferencesByLanguage])
			]

			val eclipse = project.extensions.getByType(EclipseModel)
			eclipse.project.buildCommand("org.eclipse.xtext.ui.shared.xtextBuilder")
			eclipse.project.natures("org.eclipse.xtext.ui.shared.xtextNature")
			eclipse.synchronizationTasks(settingsTask)
		]
	}

	private static class LazyXtextVersion {
		val XtextExtension xtext
		val Configuration languages
		val TaskProvider<XtextGenerate> task
		var String version

		new(XtextExtension xtext, Configuration languages, TaskProvider<XtextGenerate> task) {
			this.xtext = xtext
			this.languages = languages
			this.task = task
		}

		def String getVersion() {
			if (version === null) {
				version = xtext.getXtextVersion(task.get.classpath) ?: xtext.getXtextVersion(languages)
			}
			if (version !== null && new ComparableVersion(version) < new ComparableVersion(MinimumVersions.XTEXT)) {
				throw new GradleException('''Xtext «version» is no longer supported. The minimum version is «MinimumVersions.XTEXT»''')
			}
			version
		}
	}
}
