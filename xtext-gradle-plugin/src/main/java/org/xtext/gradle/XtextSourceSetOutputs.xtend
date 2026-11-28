package org.xtext.gradle

import org.gradle.api.file.Directory
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.file.FileCollection
import org.gradle.api.provider.Provider

/**
 * The directories that the code of a source set is generated into. There is one for each outlet of each language.
 */
interface XtextSourceSetOutputs {

	/**
	 * All directories of the source set. Tasks that use the collection run after the task that generates into them.
	 */
	def FileCollection getDirs()

	/**
	 * The directory that the given outlet is generated into. Tasks that read the generated code should use
	 * {@link #generatedSources(Outlet)} instead.
	 */
	def DirectoryProperty dir(Outlet outlet)

	/**
	 * The directory that the given outlet is generated into, for tasks that read the generated code. Tasks that use it
	 * run after the task that generates into it. The directory is set with {@link #dir(Outlet)}.
	 */
	def Provider<Directory> generatedSources(Outlet outlet)
}
