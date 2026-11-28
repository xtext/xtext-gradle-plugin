package org.xtext.gradle.internal

import com.google.common.io.Files
import java.io.File
import java.util.Map
import java.util.Set
import org.eclipse.xtend.lib.annotations.FinalFieldsConstructor
import org.gradle.api.Action
import org.gradle.api.Task
import org.gradle.api.file.FileCollection
import org.gradle.api.provider.Provider
import org.gradle.api.tasks.compile.AbstractCompile
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest.GradleSourceInstallerConfig

/**
 * Installs the debug information of generated Java files into the class files of a compile task.
 * Only the files generated during the current build are processed, unless there are none.
 */
@FinalFieldsConstructor
class InstallDebugInfo implements Action<Task> {
	val Provider<Map<String, GradleSourceInstallerConfig>> sourceInstallersByFileExtension
	val FileCollection generatedDirectories
	val Provider<Set<String>> languageSetups
	val Provider<String> encoding
	val FileCollection xtextClasspath
	val FileCollection mainSources
	val Provider<GeneratedFilesService> generatedFilesService

	override execute(Task compile) {
		if (mainSources.empty) {
			return
		}
		val request = new GradleInstallDebugInfoRequest => [
			generatedJavaFiles = findGeneratedFiles.filter[name.endsWith(".java")].toSet
			classesDir = (compile as AbstractCompile).destinationDirectory.get.asFile
			sourceInstallerByFileExtension = sourceInstallersByFileExtension.get
		]
		val builder = IncrementalXtextBuilderProvider.getBuilder(
			languageSetups.get,
			encoding.get,
			xtextClasspath.files
		)
		builder.installDebugInfo(request)
	}

	private def Iterable<File> findGeneratedFiles() {
		val directories = generatedDirectories.files
		val generatedInThisBuild = generatedFilesService.get.files.filter [ file |
			directories.exists[file.toPath.startsWith(toPath)]
		]
		if (generatedInThisBuild.empty) {
			directories.map[Files.fileTraverser.depthFirstPreOrder(it)].flatten
		} else {
			generatedInThisBuild
		}
	}
}
