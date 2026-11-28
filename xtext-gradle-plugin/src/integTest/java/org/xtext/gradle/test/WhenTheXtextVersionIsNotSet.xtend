package org.xtext.gradle.test

import org.junit.Test

import static org.junit.Assert.*

class WhenTheXtextVersionIsNotSet extends AbstractIntegrationTest {

	@Test
	def void itIsTakenFromTheLanguages() {
		buildFile << '''
			apply plugin: 'org.xtext.builder'

			configurations {
				libraries
			}

			dependencies {
				libraries 'org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»'
				xtextLanguages 'org.eclipse.xtext:org.eclipse.xtend.core:«xtextVersion»'
			}

			xtext {
				languages {
					xtend {
						setup = 'org.eclipse.xtend.core.XtendStandaloneSetup'
					}
				}
				sourceSets {
					main {
						sources.srcDir 'src/main/xtend'
					}
				}
			}

			generateXtext.classpath.from(configurations.libraries)

			tasks.register('printXtextVersion') {
				def version = xtext.version
				doLast {
					println "Xtext version: ${version.get()}"
				}
			}
		'''
		createFile('src/main/xtend/HelloWorld.xtend', 'class HelloWorld {}')

		val result = build('generateXtext', 'printXtextVersion')

		assertTrue(result.output.contains('''Xtext version: «xtextVersion»'''))
		file('build/xtend/main/HelloWorld.java').shouldExist
	}

	@Test
	def void itIsTakenFromTheCompileClasspath() {
		buildFile << '''
			apply plugin: 'org.xtext.xtend'

			dependencies {
				implementation 'org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»'
			}

			tasks.register('printXtextVersion') {
				def version = xtext.version
				doLast {
					println "Xtext version: ${version.get()}"
				}
			}
		'''

		val result = build('printXtextVersion')

		assertTrue(result.output.contains('''Xtext version: «xtextVersion»'''))
	}

	@Test
	def void theGeneratorFailsWhenTheVersionCannotBeFound() {
		buildFile << '''
			apply plugin: 'org.xtext.xtend'
		'''
		createFile('src/main/java/HelloWorld.xtend', 'class HelloWorld {}')

		val result = buildAndFail('generateXtext')

		assertTrue(result.output.contains('The Xtext classpath of :generateXtext is empty'))
	}

	@Test
	def void aProjectWithoutSourcesBuildsWhenTheVersionCannotBeFound() {
		buildFile << '''
			apply plugin: 'org.xtext.xtend'
		'''

		build('build')
	}
}
