package org.xtext.gradle.internal

import java.io.File
import org.gradle.api.DefaultTask
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import org.gradle.work.DisableCachingByDefault

/**
 * Replaces the sources with their formatted versions.
 */
@DisableCachingByDefault(because = "It changes the sources")
abstract class ApplyFormat extends DefaultTask {
	public static val NAME = "xtextFormat"

	val projectDir = project.projectDir

	/**
	 * The output directories of the formatter tasks. They contain the formatted files at their paths relative to the
	 * project.
	 */
	@InputFiles
	@PathSensitive(PathSensitivity.RELATIVE)
	abstract def ConfigurableFileCollection getFormattedFiles()

	@TaskAction
	def apply() {
		formattedFiles.asFileTree.visit [
			if (!directory) {
				copyTo(new File(projectDir, relativePath.pathString))
			}
		]
	}
}
