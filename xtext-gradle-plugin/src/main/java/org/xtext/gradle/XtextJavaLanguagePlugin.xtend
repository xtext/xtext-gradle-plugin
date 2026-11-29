package org.xtext.gradle

import org.gradle.api.Project
import org.gradle.api.Plugin

class XtextJavaLanguagePlugin implements Plugin<Project> {

	override apply(Project project) {
		project.pluginManager.apply(XtextBuilderPlugin)
		val xtext = project.extensions.getByType(XtextExtension)
		xtext.languages.maybeCreate("java") => [
			setup.convention("org.eclipse.xtext.java.JavaSourceLanguageSetup")
			qualifiedName.convention("org.eclipse.xtext.java.Java")
			usesModelpath.convention(false)
			generator.outlets.clear
		]
	}
}
