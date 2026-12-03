package org.xtext.gradle.internal

import javax.inject.Inject
import org.eclipse.xtend.lib.annotations.Accessors
import org.gradle.api.Action
import org.gradle.api.file.SourceDirectorySet
import org.gradle.api.model.ObjectFactory
import org.xtext.gradle.XtextExtension
import org.xtext.gradle.XtextSourceSet
import org.xtext.gradle.XtextSourceSetOutputs

class DefaultXtextSourceSet implements XtextSourceSet {
	@Accessors val String name
	@Accessors val SourceDirectorySet sources
	@Accessors val XtextSourceSetOutputs output

	@Inject
	new(String name, XtextExtension xtext, ObjectFactory objects) {
		this.name = name
		sources = objects.sourceDirectorySet(name, '''«name» Xtext sources''')
		output = objects.newInstance(DefaultXtextSourceSetOutputs, xtext)
	}

	override sources(Action<? super SourceDirectorySet> action) {
		action.execute(sources)
	}

	override output(Action<? super XtextSourceSetOutputs> action) {
		action.execute(output)
	}

	override getGeneratorTaskName() {
		"generate" + prefixed("xtext").toFirstUpper
	}

	override getToolingConfigurationName() {
		prefixed("xtextTooling")
	}

	override getModelsConfigurationName() {
		prefixed("xtextModels")
	}

	/**
	 * The name itself for the main source set. For the other source sets, the name of the source set comes first.
	 */
	private def prefixed(String name) {
		if (this.name == "main") name else this.name + name.toFirstUpper
	}

	override String toString() {
		"Xtext source set '" + name + "'"
	}
}
