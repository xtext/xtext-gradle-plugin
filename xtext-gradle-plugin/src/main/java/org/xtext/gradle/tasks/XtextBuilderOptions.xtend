package org.xtext.gradle.tasks

import org.gradle.api.provider.Property
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.Optional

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

	/**
	 * The release of the Java platform whose classes the files can refer to, like the release option of the Java
	 * compiler. By default it is the release of the Java compiler of the source set.
	 */
	@Input
	@Optional
	abstract def Property<Integer> getRelease()
}
