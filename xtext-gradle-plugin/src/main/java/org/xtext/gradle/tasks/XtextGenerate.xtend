package org.xtext.gradle.tasks;

import org.gradle.api.DefaultTask
import org.gradle.api.GradleException
import org.gradle.api.JavaVersion
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.FileTree
import org.gradle.api.provider.ListProperty
import org.gradle.api.provider.Property
import org.gradle.api.tasks.Classpath
import org.gradle.api.tasks.IgnoreEmptyDirectories
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.Internal
import org.gradle.api.tasks.Nested
import org.gradle.api.tasks.OutputDirectories
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.SkipWhenEmpty
import org.gradle.api.tasks.TaskAction
import org.gradle.work.ChangeType
import org.gradle.work.DisableCachingByDefault
import org.gradle.work.Incremental
import org.gradle.work.InputChanges
import org.xtext.gradle.internal.protocol.GradleBuildRequest
import org.xtext.gradle.internal.protocol.GradleGeneratorConfig
import org.xtext.gradle.internal.protocol.GradleOutputConfig
import org.xtext.gradle.internal.GeneratedFilesService
import org.xtext.gradle.internal.IncrementalXtextBuilderProvider

@DisableCachingByDefault(because = "Build cache support is not implemented")
abstract class XtextGenerate extends DefaultTask {

	val projectName = project.name

	val projectDir = project.projectDir

	@Internal
	abstract def ConfigurableFileCollection getSourceDirectories()

	@InputFiles
	@Incremental
	@PathSensitive(PathSensitivity.ABSOLUTE)
	abstract def ConfigurableFileCollection getSources()

	@Nested
	abstract def ListProperty<LanguageSettings> getLanguages()

	@Classpath
	@Incremental
	abstract def ConfigurableFileCollection getClasspath()

	@Classpath
	abstract def ConfigurableFileCollection getXtextClasspath()

	@Nested
	abstract def XtextBuilderOptions getOptions()

	@Internal
	abstract def Property<GeneratedFilesService> getGeneratedFilesService()

	@InputFiles
	@SkipWhenEmpty
	@IgnoreEmptyDirectories
	@PathSensitive(PathSensitivity.ABSOLUTE)
	def FileTree getMainSources() {
		val patterns = languages.get.filter[!outlets.empty].map[fileExtensions].flatten.map["**/*." + it].toSet
		sources.asFileTree.matching [
			if (patterns.empty) {
				exclude("**")
			} else {
				include(patterns)
			}
		]
	}

	@OutputDirectories
	def getOutputDirectories() {
		languages.get.map[outlets].flatten.filter[cleanAutomatically].map[directory].toSet
	}

	@TaskAction
	def generate(InputChanges inputs) {
		if (xtextClasspath.empty) {
			throw new GradleException('''The Xtext classpath of «path» is empty. Set xtext.version or add the Xtext libraries to the classpath of the task or to the xtextLanguages configuration.''')
		}
		val request = createBuildRequest
		addIncrementalInputs(request, inputs)
		val builder = IncrementalXtextBuilderProvider.getBuilder(
			languages.get.map[setup].toSet,
			options.encoding.get,
			xtextClasspath.files
		)
		val response = builder.build(request)
		generatedFilesService.get.add(response.generatedFiles)
	}

	private def createBuildRequest() {
		val languagesByQualifiedName = languages.get.toMap[qualifiedName]
		new GradleBuildRequest => [
			it.projectName = this.projectName
			it.projectDir = this.projectDir
			it.containerHandle = this.containerHandle
			allFiles += sources.files
			allClasspathEntries += classpath.files
			sourceFolders += sourceDirectories.files
			generatorConfigsByLanguage += languagesByQualifiedName.mapValues[toGeneratorConfig]
			preferencesByLanguage += languagesByQualifiedName.mapValues[preferences]
			it.logger = this.logger
		]
	}

	private def getContainerHandle() {
		projectDir + ':' + name
	}

	private def toGeneratorConfig(LanguageSettings language) {
		new GradleGeneratorConfig => [
			generateSyntheticSuppressWarnings = language.suppressWarningsAnnotation
			generateGeneratedAnnotation = language.generatedAnnotationActive
			includeDateInGeneratedAnnotation = language.dateIncludedInGeneratedAnnotation
			generatedAnnotationComment = language.generatedAnnotationComment
			javaSourceLevel = JavaVersion.toVersion(language.javaSourceLevel ?: JavaVersion.current.majorVersion)
			outputConfigs = language.outlets.map [ outlet |
				new GradleOutputConfig => [
					outletName = outlet.name
					target = outlet.directory
					cleanAutomatically = outlet.cleanAutomatically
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
		val classpathRoots = classpath.files
		inputs.getFileChanges(classpath)
			.forEach[change |
				if (change.normalizedPath.isEmpty) {
					request.dirtyClasspathEntries += change.file
				} else {
					val root = classpathRoots.findFirst[change.file.toPath.startsWith(toPath)]
					if (root !== null) {
						request.dirtyClasspathEntries += root
					} else {
						request.incremental = false
					}
				}
			]
	}
}
