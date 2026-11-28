package org.xtext.gradle

import org.eclipse.xtend.lib.annotations.Delegate
import org.eclipse.xtend.lib.annotations.FinalFieldsConstructor
import org.gradle.api.file.Directory
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.provider.Provider

@FinalFieldsConstructor
class XtendSourceDirectorySet implements XtextSourceDirectorySet {
	@Delegate
	val XtextSourceDirectorySet delegate

	val Outlet xtendGen

	/**
	 * The directory that the Java code of the Xtend files of this source set is generated into. Tasks that read the
	 * generated code use {@link #getGeneratedSources()} instead.
	 */
	def DirectoryProperty getOutputDir() {
		delegate.output.dir(xtendGen)
	}

	/**
	 * The directory that the Java code of the Xtend files of this source set is generated into, for tasks that read the
	 * generated code. It carries the task that generates the code, so that such tasks run after it.
	 */
	def Provider<Directory> getGeneratedSources() {
		delegate.output.generatedSources(xtendGen)
	}
}
