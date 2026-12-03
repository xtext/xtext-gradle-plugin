package org.xtext.gradle.internal

import java.io.File
import java.nio.file.Files
import java.util.TreeSet
import org.gradle.api.DefaultTask
import org.gradle.api.GradleException
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import org.gradle.work.DisableCachingByDefault

/**
 * Fails when a source differs from its formatted version, and names these sources. A source that the formatting was
 * applied to in the same build matches its formatted version.
 */
@DisableCachingByDefault(because = "It has no outputs")
abstract class CheckFormat extends DefaultTask {
	public static val NAME = "xtextFormatCheck"

	val projectDir = project.projectDir

	/**
	 * The output directories of the formatter tasks. They contain the formatted files at their paths relative to the
	 * project.
	 */
	@InputFiles
	@PathSensitive(PathSensitivity.RELATIVE)
	abstract def ConfigurableFileCollection getFormattedFiles()

	@TaskAction
	def check() {
		val unformatted = new TreeSet<String>
		formattedFiles.asFileTree.visit [
			if (!directory && file.differsFrom(new File(projectDir, relativePath.pathString))) {
				unformatted += relativePath.pathString
			}
		]
		if (!unformatted.empty) {
			throw new GradleException('''These files need formatting. Run the task «ApplyFormat.NAME» to format them:'''
				+ unformatted.map["\n  " + it].join)
		}
	}

	private def boolean differsFrom(File formatted, File source) {
		!source.isFile || Files.mismatch(formatted.toPath, source.toPath) != -1
	}
}
