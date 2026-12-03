package org.xtext.gradle.tasks

import java.util.List
import javax.inject.Inject
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.file.FileSystemOperations
import org.gradle.api.tasks.CacheableTask
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.TaskAction
import org.xtext.gradle.internal.protocol.GradleFormatRequest

/**
 * Creates a folder with only the files that need formatting, in their formatted version. The sources stay as they are.
 * This task does the bulk of the work, so that the work can be cached and the tasks that check and apply the formatting
 * can share it. The check fails when the folder contains a file. Applying the formatting copies the folder over the
 * sources.
 * <p>
 * The task organizes the imports of the files of Xtext languages and formats them, the way the languages do it in the
 * IDE. It leaves out the files with syntax errors and the files outside the project directory. It only organizes the
 * imports of a file when all its references can be resolved. The formatter reads its settings from the preferences of
 * the language, for example "line.width.max" or "indentation".
 */
@CacheableTask
abstract class XtextFormat extends XtextSourceTask {

	/**
	 * Receives the formatted version of each file that formatting changes, at the path of the file relative to the
	 * project.
	 */
	@OutputDirectory
	abstract def DirectoryProperty getOutputDirectory()

	/**
	 * The folders of the sources, relative to the project. The output directory has the formatted files at their paths
	 * relative to the project. So Gradle only uses formatted files from the build cache when the sources are in the same
	 * folders.
	 */
	@Input
	def List<String> getSourceFolders() {
		sourceDirectories.files.map[relativeToProject].toList
	}

	@Inject
	protected abstract def FileSystemOperations getFileSystemOperations()

	@TaskAction
	def format() {
		fileSystemOperations.delete[delete(outputDirectory)]
		withBuilder[format(createFormatRequest)]
	}

	private def createFormatRequest() {
		val request = new GradleFormatRequest
		describeSources(request)
		request.filesToFormat += mainSources.files
		request.outputDirectory = outputDirectory.get.asFile
		request
	}
}
