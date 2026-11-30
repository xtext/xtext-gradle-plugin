package org.xtext.gradle.test

import org.junit.Test

import static org.junit.Assert.*

class WhenTheXtextVersionIsTooOld extends AbstractIntegrationTest {

	@Test
	def void theGeneratorFails() {
		buildFile << '''
			apply plugin: 'org.xtext.xtend'

			xtext.version = '2.39.0'
		'''
		createFile('src/main/java/HelloWorld.xtend', 'class HelloWorld {}')

		val result = buildAndFail('generateXtext')

		assertTrue(result.output.contains('Xtext 2.39.0 is no longer supported. The minimum version is'))
	}
}
