package org.xtext.gradle.test

import org.junit.Test

class WhenRegisteringAGeneratorTask extends AbstractIntegrationTest {

	@Test
	def void theTaskGeneratesWithoutASourceSet() {
		buildFile << '''
			apply plugin: 'org.xtext.builder'

			configurations {
				greetingsTooling
				greetingsLibraries
			}

			dependencies {
				greetingsTooling platform('org.eclipse.xtext:xtext-dev-bom:«xtextVersion»')
				greetingsTooling 'org.eclipse.xtext:org.eclipse.xtend.core:«xtextVersion»'
				greetingsTooling 'org.eclipse.xtext:org.eclipse.xtext.smap:«xtextVersion»'
				greetingsTooling 'org.eclipse.xtext:org.eclipse.xtext.java:«xtextVersion»'
				greetingsLibraries 'org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»'
			}

			tasks.register('generateGreetings', org.xtext.gradle.tasks.XtextGenerate) {
				sourceDirectories.from('greetings')
				sources.from(fileTree('greetings'))
				classpath.from(configurations.greetingsLibraries)
				xtextClasspath.from(configurations.greetingsTooling)
				languages.register('xtend') {
					setup = 'org.eclipse.xtend.core.XtendStandaloneSetup'
					outlets.register('DEFAULT_OUTPUT') {
						directory = layout.buildDirectory.dir('greetings')
					}
				}
			}
		'''
		createFile('greetings/Greeting.xtend', '''
			class Greeting {}
		''')

		build('generateGreetings')

		file('build/greetings/Greeting.java').shouldExist
	}
}
