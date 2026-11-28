package org.xtext.gradle.internal

import com.google.common.io.Files
import java.io.File
import java.util.List
import org.eclipse.xtend.lib.annotations.FinalFieldsConstructor
import org.gradle.api.Action
import org.gradle.api.Task
import org.gradle.api.file.FileCollection
import org.gradle.api.provider.Provider
import org.gradle.api.tasks.compile.AbstractCompile
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest.GradleSourceInstallerConfig
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest.SourceInstaller
import org.xtext.gradle.tasks.LanguageSettings

/**
 * Installs the debug information of generated Java files into the class files of a compile task.
 * Only the files generated during the current build are processed, unless there are none.
 */
@FinalFieldsConstructor
class InstallDebugInfo implements Action<Task> {
	val Provider<List<LanguageSettings>> languages
	val Provider<String> encoding
	val FileCollection xtextClasspath
	val FileCollection mainSources
	val Provider<GeneratedFilesService> generatedFilesService

	override execute(Task compile) {
		if (mainSources.empty) {
			return
		}
		val languages = languages.get
		val request = new GradleInstallDebugInfoRequest => [
			generatedJavaFiles = findGeneratedFiles(languages).filter[name.endsWith(".java")].toSet
			classesDir = (compile as AbstractCompile).destinationDirectory.get.asFile
			sourceInstallerByFileExtension = newLinkedHashMap
			for (language : languages) {
				val installerConfig = new GradleSourceInstallerConfig => [
					sourceInstaller = SourceInstaller.valueOf(language.sourceInstaller)
					hideSyntheticVariables = language.hideSyntheticVariables
				]
				for (fileExtension : language.fileExtensions) {
					sourceInstallerByFileExtension.put(fileExtension, installerConfig)
				}
			}
		]
		val builder = IncrementalXtextBuilderProvider.getBuilder(
			languages.map[setup].toSet,
			encoding.get,
			xtextClasspath.files
		)
		builder.installDebugInfo(request)
	}

	private def Iterable<File> findGeneratedFiles(List<LanguageSettings> languages) {
		val outputDirectories = languages.map[outlets].flatten.map[directory].toSet
		val generatedInThisBuild = generatedFilesService.get.files.filter [ file |
			outputDirectories.exists[file.toPath.startsWith(toPath)]
		]
		if (generatedInThisBuild.empty) {
			outputDirectories.map[Files.fileTraverser.depthFirstPreOrder(it)].flatten
		} else {
			generatedInThisBuild
		}
	}
}
