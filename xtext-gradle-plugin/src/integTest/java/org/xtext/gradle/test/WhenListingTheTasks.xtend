package org.xtext.gradle.test

import org.junit.Test

import static org.junit.Assert.*

class WhenListingTheTasks extends AbstractXtendIntegrationTest {

	@Test
	def void theTasksOfThePluginAreListedWithADescription() {
		buildFile << '''
			apply plugin: 'eclipse'
		'''

		val output = build('tasks').output

		assertTrue(output.contains('generateXtext - Generates the code of the Xtext languages for the main source set.'))
		assertTrue(output.contains('generateTestXtext - Generates the code of the Xtext languages for the test source set.'))
		assertTrue(output.contains('xtextEclipseSettings - Writes the Eclipse settings of the Xtext languages.'))
		assertTrue(output.contains('xtextFormat - Organizes the imports of the files of the Xtext languages and formats them.'))
		assertTrue(output.contains('xtextFormatCheck - Checks that the files of the Xtext languages are formatted.'))
		assertFalse(output.contains('XtextFormat'))
	}
}
