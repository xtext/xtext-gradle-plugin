package org.xtext.gradle

import org.gradle.api.plugins.JavaBasePlugin
import org.gradle.api.plugins.JavaPluginExtension
import org.junit.Test
import org.xtext.gradle.tasks.XtextGenerate

import static org.junit.Assert.*

class XtextBuilderPluginTest extends AbstractPluginTest {

	override getPluginClass() {
		XtextBuilderPlugin
	}

	override getPluginId() {
		'org.xtext.builder'
	}

	@Test
	def void xtextExtensionIsAdded() {
		project.apply(pluginClass)

		assertNotNull(project.extensions.getByType(XtextExtension))
	}

	@Test
	def void languagesAreDeclaredInAConfigurationThatCannotBeResolvedOrConsumed() {
		project.apply(pluginClass)

		val languages = project.configurations.getByName('xtextLanguages')
		assertFalse(languages.canBeResolved)
		assertFalse(languages.canBeConsumed)
	}

	@Test
	def void theToolingOfASourceSetCanOnlyBeResolved() {
		project.apply(pluginClass)
		val sourceSet = project.extensions.getByType(XtextExtension).sourceSets.create('main')

		val tooling = project.configurations.getByName(sourceSet.toolingConfigurationName)
		assertTrue(tooling.canBeResolved)
		assertFalse(tooling.canBeConsumed)
		assertTrue(tooling.extendsFrom.contains(project.configurations.getByName('xtextLanguages')))
	}

	@Test
	def void generateXtextTaskIsAddedForEverySourceSet() {
		project.apply(JavaBasePlugin)
		val java = project.extensions.getByType(JavaPluginExtension)
		java.sourceSets => [
			create('main')
			create('custom')
			create('test')
		]

		project.apply(pluginClass)

		val taskNames = project.tasks.withType(XtextGenerate).names
		assertTrue(taskNames.contains('generateXtext'))
		assertTrue(taskNames.contains('generateCustomXtext'))
		assertTrue(taskNames.contains('generateTestXtext'))
	}

}