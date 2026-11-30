package org.xtext.gradle.test

import org.junit.Test

import static org.junit.Assert.*

class WhenPluginsAreAppliedInADifferentOrder extends AbstractIntegrationTest {

	@Test
	def void anEncodingSetBeforeTheJavaPluginIsKept() {
		buildFile << '''
			apply plugin: 'org.xtext.builder'

			tasks.withType(org.xtext.gradle.tasks.XtextGenerate).configureEach {
				options.encoding = 'ISO-8859-1'
			}

			apply plugin: 'org.xtext.xtend'

			«printValuesTask('printEncoding', 'encoding' -> "tasks.named('generateXtext').flatMap { it.options.encoding }")»
		'''

		val result = build('printEncoding')

		assertTrue(result.output.contains('encoding: ISO-8859-1'))
	}

	@Test
	def void theXtendBasePluginWorksWithSourceSetsThatAreAddedLater() {
		buildFile.content = '''
			plugins {
				id 'org.xtext.xtend-base'
			}

			sourceSets {
				greetings
			}

			dependencies {
				greetingsImplementation 'org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»'
			}
		'''
		createFile('src/greetings/java/Greeting.xtend', 'class Greeting {}')

		build('greetingsClasses')

		file('build/classes/java/greetings/Greeting.class').shouldExist
	}

	@Test
	def void anXtendLanguageDeclaredBeforeTheXtendPluginIsKept() {
		buildFile << '''
			apply plugin: 'org.xtext.builder'

			xtext.languages {
				xtend {
					debugger.sourceInstaller = org.xtext.gradle.SourceInstaller.PRIMARY
				}
			}

			apply plugin: 'org.xtext.xtend'
		'''
		buildFile << printValuesTask('printXtend',
			'setup' -> 'xtext.languages.xtend.setup',
			'sourceInstaller' -> 'xtext.languages.xtend.debugger.sourceInstaller'
		)

		val result = build('printXtend')

		assertTrue(result.output.contains('setup: org.eclipse.xtend.core.XtendStandaloneSetup'))
		assertTrue(result.output.contains('sourceInstaller: PRIMARY'))
	}

	@Test
	def void aJavaLanguageDeclaredBeforeTheJavaPluginIsKept() {
		buildFile << '''
			apply plugin: 'org.xtext.builder'

			xtext.languages {
				java {
					qualifiedName = 'org.example.Java'
				}
			}

			apply plugin: 'java'
		'''
		buildFile << printValuesTask('printJava',
			'setup' -> 'xtext.languages.java.setup',
			'qualifiedName' -> 'xtext.languages.java.qualifiedName'
		)

		val result = build('printJava')

		assertTrue(result.output.contains('setup: org.eclipse.xtext.java.JavaSourceLanguageSetup'))
		assertTrue(result.output.contains('qualifiedName: org.example.Java'))
	}
}
