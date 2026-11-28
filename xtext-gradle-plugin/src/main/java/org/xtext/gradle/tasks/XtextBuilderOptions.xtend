package org.xtext.gradle.tasks

import org.gradle.api.provider.Property
import org.gradle.api.tasks.Input

abstract class XtextBuilderOptions {

	/**
	 * Whether the builder only generates the files again that a change affects.
	 */
	@Input
	abstract def Property<Boolean> getIncremental()

	/**
	 * The encoding of the source files and of the generated files.
	 */
	@Input
	abstract def Property<String> getEncoding()
}
