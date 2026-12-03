package org.xtext.gradle

import org.gradle.api.plugins.JavaPlugin
import org.junit.Test
import org.xtext.gradle.tasks.XtextGenerate

import static org.junit.Assert.*

class XtendLanguagePluginTest extends AbstractPluginTest {

	override getPluginClass() {
		XtendLanguagePlugin
	}

	override getPluginId() {
		'org.xtext.xtend'
	}

	@Test
	def void expectedPluginsAreAdded() {
		project.apply(pluginClass)

		assertTrue(project.plugins.hasPlugin(JavaPlugin))
		assertTrue(project.plugins.hasPlugin(XtendLanguageBasePlugin))
	}
	
	@Test
	def void toolingConfigurationsAreNamedLikeTheConfigurationsOfTheJavaPlugin() {
		project.apply(pluginClass)

		assertNotNull(project.configurations.findByName('xtextTooling'))
		assertNotNull(project.configurations.findByName('testXtextTooling'))
	}

	@Test
	def void generateXtextTasksAreAvailable() {
		project.apply(pluginClass)
		
		val taskNames = project.tasks.withType(XtextGenerate).names
		assertTrue(taskNames.contains('generateXtext'))
		assertTrue(taskNames.contains('generateTestXtext'))
	}

}