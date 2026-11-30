package org.xtext.gradle.test

import org.junit.Test

class WhenALanguageProducesNoJava extends AbstractIntegrationTest {

	@Test
	def void theGeneratorStillRunsBeforeTheJavaCompiler() {
		buildFile << '''
			apply plugin: 'java'
			apply plugin: 'org.xtext.builder'

			dependencies {
				implementation 'org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»'
				xtextLanguages 'org.eclipse.xtext:org.eclipse.xtend.core:«xtextVersion»'
			}

			xtext.languages {
				xtend {
					setup = 'org.eclipse.xtend.core.XtendStandaloneSetup'
				}
			}
		'''
		createFile('src/main/java/HandWritten.java', 'public class HandWritten {}')
		createFile('src/main/java/Generated.xtend', 'class Generated {}')

		build('compileJava')

		file('build/xtend/main/Generated.java').shouldExist
		file('build/classes/java/main/HandWritten.class').shouldExist
		file('build/classes/java/main/Generated.class').shouldNotExist
	}
}
