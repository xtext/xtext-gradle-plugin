package org.xtext.gradle.test

import org.junit.Test

import static org.junit.Assert.*

class WhenUsingXtendForTestsOnly extends AbstractXtendIntegrationTest {

	override getImplementationScope() {
		'testImplementation'
	}

	@Test
	def theGeneratorShouldRunOnValidInput() {
		file('src/main/java/HelloWorld.java').content = '''
			public class HelloWorld {}
		'''

		file('src/test/java/HelloWorldTest.xtend').content = '''
			class HelloWorldTest {
				val HelloWorld = new HelloWorld
			}
		'''

		build("testClasses")

		file('build/xtend/test/HelloWorldTest.java').shouldExist
		file('build/xtend/test/.HelloWorldTest.java._trace').shouldExist
	}

	@Test
	def theBuildFailsWhenASourceSetWithoutXtextLibrariesContainsXtendFiles() {
		file('src/main/java/HelloWorld.xtend').content = '''
			class HelloWorld {}
		'''

		val result = buildAndFail("generateXtext")

		assertTrue(result.output.contains("Couldn't find the mandatory library 'org.eclipse.xtext.xbase.lib'"))
	}
}
