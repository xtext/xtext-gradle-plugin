package org.xtext.gradle.tasks

import org.gradle.api.Named
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.provider.Property
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.Internal

/**
 * The settings of one outlet of a language for a generator task.
 */
abstract class OutletSettings implements Named {

	@Input
	override String getName()

	/**
	 * Whether all files in the directory belong to the generator. It then removes the files whose source is gone. It
	 * also empties the directory before a full build.
	 */
	@Input
	abstract def Property<Boolean> getCleanAutomatically()

	@Internal
	abstract def DirectoryProperty getDirectory()
}
