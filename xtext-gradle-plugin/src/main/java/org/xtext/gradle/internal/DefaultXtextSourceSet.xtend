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
		if (name == "main") {
			"generateXtext"
		} else {
			"generate" + name.toFirstUpper + "Xtext"
		}
	}

	override getToolingConfigurationName() {
		if (name == "main") {
			"xtextTooling"
		} else {
			name + "XtextTooling"
		}
	}

	override getModelsConfigurationName() {
		if (name == "main") {
			"xtextModels"
		} else {
			name + "XtextModels"
		}
	}

	override String toString() {
		"Xtext source set '" + name + "'"
	}
}
