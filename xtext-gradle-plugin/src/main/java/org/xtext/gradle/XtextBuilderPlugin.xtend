package org.xtext.gradle;

import com.google.common.base.CaseFormat
import java.io.File
import java.util.LinkedHashSet
import java.util.Map
import java.util.Set
import java.util.concurrent.Callable
import org.gradle.api.GradleException
import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.api.artifacts.Configuration
import org.gradle.api.file.FileTree
import org.gradle.api.plugins.JavaPluginExtension
import org.gradle.api.provider.Provider
import org.gradle.api.tasks.TaskProvider
import org.gradle.api.tasks.compile.JavaCompile
import org.gradle.plugins.ide.eclipse.model.EclipseModel
import org.xtext.gradle.tasks.LanguageSettings
import org.xtext.gradle.tasks.XtextEclipseSettings
import org.xtext.gradle.tasks.XtextGenerate
import org.xtext.gradle.internal.DefaultXtextSourceSetOutputs
import org.xtext.gradle.internal.EclipsePreferenceMapper
import org.xtext.gradle.internal.GeneratedFilesService
import org.xtext.gradle.internal.InstallDebugInfo
import org.xtext.gradle.internal.MinimumVersions
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest.GradleSourceInstallerConfig

class XtextBuilderPlugin implements Plugin<Project> {

	Project project
	XtextExtension xtext
	Configuration xtextLanguages
	Provider<GeneratedFilesService> generatedFilesService

	override void apply(Project project) {
		this.project = project

		project.pluginManager.apply("base")
		project.pluginManager.apply("jvm-ecosystem")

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
				group = "build"
				description = '''Generates the code of the Xtext languages for the «sourceSet.name» source set.'''
				sourceDirectories.from([sourceSet.srcDirs] as Callable<Set<File>>)
				sources.from([sourceSet.files] as Callable<FileTree>)
				val task = it
				xtext.languages.all [ language |
					task.languages.create(language.name).mirror(language, sourceSet)
				]
				it.generatedFilesService.set(generatedFilesService)
				usesService(generatedFilesService)
			]
			(sourceSet.output as DefaultXtextSourceSetOutputs).builtBy(generatorTask)
			setupXtextClasspath(sourceSet, generatorTask)
		]
	}

	/**
	 * Makes the values that the build script set for a language the defaults of a generator task.
	 */
	private def void mirror(LanguageSettings settings, Language language, XtextSourceDirectorySet sourceSet) {
		val generator = language.generator
		settings.setup.convention(language.setup)
		settings.qualifiedName.convention(language.qualifiedName)
		settings.fileExtensions.convention(language.fileExtensions)
		settings.suppressWarningsAnnotation.convention(generator.suppressWarningsAnnotation)
		settings.javaSourceLevel.convention(generator.javaSourceLevel)
		settings.generatedAnnotationActive.convention(generator.generatedAnnotation.active)
		settings.dateIncludedInGeneratedAnnotation.convention(generator.generatedAnnotation.includeDate)
		settings.generatedAnnotationComment.convention(generator.generatedAnnotation.comment)
		settings.preferences.convention(language.preferences.zip(language.validator.severities) [ preferences, severities |
			val merged = newLinkedHashMap
			merged.putAll(preferences)
			severities.forEach[code, severity|merged.put(code, severity.toString)]
			merged
		])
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

	private def Provider<Map<String, GradleSourceInstallerConfig>> getSourceInstallersByFileExtension() {
		project.provider [
			val installers = <String, GradleSourceInstallerConfig>newLinkedHashMap
			for (language : xtext.languages) {
				val installer = new GradleSourceInstallerConfig => [
					sourceInstaller = GradleInstallDebugInfoRequest.SourceInstaller.valueOf(language.debugger.sourceInstaller.get.name)
					hideSyntheticVariables = language.debugger.hideSyntheticVariables.get
				]
				language.fileExtensions.get.forEach[installers.put(it, installer)]
			}
			installers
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
			language.debugger.sourceInstaller.convention(SourceInstaller.SMAP)
			language.debugger.hideSyntheticVariables.convention(true)
			language.generator.outlets.all [ outlet |
				outlet.producesJava.convention(false)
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
						project.files(javaProducingOutlets.map[xtextSourceSet.output.dir(it)]).builtBy(generatorTask)
					] as Callable<Iterable<File>>)
					javaCompile.configure [
						dependsOn(generatorTask)
						usesService(generatedFilesService)
						doLast(new InstallDebugInfo(
							sourceInstallersByFileExtension,
							xtextSourceSet.output.dirs,
							generatorTask.map[languages.map[setup.get].toSet],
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
		project.pluginManager.withPlugin("eclipse") [
			val settingsTask = project.tasks.register("xtextEclipseSettings", XtextEclipseSettings) [
				group = "ide"
				description = "Writes the Eclipse settings of the Xtext languages."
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
			if (version !== null && !MinimumVersions.isSupportedXtextVersion(version)) {
				throw new GradleException('''Xtext «version» is no longer supported. The minimum version is «MinimumVersions.XTEXT»''')
			}
			version
		}
	}
}
