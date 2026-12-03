package org.xtext.gradle

import org.eclipse.xtend.lib.annotations.Accessors
import org.eclipse.xtend.lib.annotations.FinalFieldsConstructor
import org.gradle.api.Action
import org.gradle.api.file.Directory
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.file.SourceDirectorySet
import org.gradle.api.provider.Provider

/**
 * The Xtend part of a Java source set. It is the extension named xtend of that source set,
 * for example sourceSets.main.xtend.
 */
@FinalFieldsConstructor
class XtendSourceSet {

	/**
	 * The directories with the Xtend files and with everything they refer to.
	 * These are the sources of the Xtext source set with the same name.
	 */
	@Accessors val SourceDirectorySet sources

	/**
	 * The directory that the Java code of the Xtend files is generated into. Tasks that read the generated code should
	 * use {@link #getGeneratedSources()} instead.
	 */
	@Accessors val DirectoryProperty outputDir

	/**
	 * The directory that the Java code of the Xtend files is generated into, for tasks that read the generated code.
	 * Tasks that use it run after the task that generates the code.
	 */
	@Accessors val Provider<Directory> generatedSources

	def void sources(Action<? super SourceDirectorySet> action) {
		action.execute(sources)
	}
}
