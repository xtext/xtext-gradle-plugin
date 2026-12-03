package org.xtext.gradle

import org.junit.Test

import static org.junit.Assert.*

class XtextJavaLanguagePluginTest extends AbstractPluginTest {

	override getPluginClass() {
		XtextJavaLanguagePlugin
	}

	override getPluginId() {
		'org.xtext.java'
	}

	@Test
	def void expectedPluginsAreAdded() {
		project.apply(pluginClass)

		assertTrue(project.plugins.hasPlugin(XtextBuilderPlugin))
	}

	@Test
	def void javaLanguageIsAdded() {
		project.apply(pluginClass)

		val ext = project.extensions.getByType(XtextExtension)
		val languageNames = ext.languages.names
		assertTrue(languageNames.contains('java'))
	}

}