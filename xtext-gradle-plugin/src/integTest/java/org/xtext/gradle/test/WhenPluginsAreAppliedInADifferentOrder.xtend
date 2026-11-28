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

			tasks.register('printEncoding') {
				def encoding = tasks.named('generateXtext').flatMap { it.options.encoding }
				doLast {
					println "encoding: ${encoding.get()}"
				}
			}
		'''

		val result = build('printEncoding')

		assertTrue(result.output.contains('encoding: ISO-8859-1'))
	}
}
