package org.xtext.gradle

import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.api.plugins.ExtensionAware
import org.gradle.api.plugins.JavaBasePlugin
import org.gradle.api.plugins.JavaPluginExtension

class XtendLanguageBasePlugin implements Plugin<Project> {

	override apply(Project project) {
		project.pluginManager.apply(JavaBasePlugin)
		project.pluginManager.apply(XtextBuilderPlugin)
		val xtext = project.extensions.getByType(XtextExtension)
		xtext.sourceSets.all [
			project.dependencies.add(toolingConfigurationName, 'org.eclipse.xtext:org.eclipse.xtend.core')
		]
		val xtend = xtext.languages.maybeCreate("xtend") => [
			setup.convention("org.eclipse.xtend.core.XtendStandaloneSetup")
			usesModelpath.convention(false)
			generator.outlet.producesJava.convention(true)
		]
		project.extensions.add("xtend", xtend)
		val java = project.extensions.getByType(JavaPluginExtension)
		java.sourceSets.all [ sourceSet |
			val xtextSourceSet = xtext.sourceSets.getAt(sourceSet.name)
			val outputDir = xtextSourceSet.output.dir(xtend.generator.outlet)
			val generatedSources = xtextSourceSet.output.generatedSources(xtend.generator.outlet);
			(sourceSet as ExtensionAware).extensions.create("xtend", XtendSourceSet, xtextSourceSet.sources, outputDir,
				generatedSources)
		]
	}
}
