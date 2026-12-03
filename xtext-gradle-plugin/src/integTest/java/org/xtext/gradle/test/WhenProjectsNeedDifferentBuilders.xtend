package org.xtext.gradle.test

import org.junit.Test

import static org.junit.Assert.*

class WhenProjectsNeedDifferentBuilders extends AbstractXtendIntegrationTest {

	override protected applyXtendPlugin() {
		#["UTF-8", "ISO-8859-1", "US-ASCII"].forEach [ encoding, index |
			val project = rootProject.createSubProject("project" + index)
			project.buildFile = '''
				«xtendPluginSnippet»

				tasks.withType(JavaCompile).configureEach {
					options.encoding = '«encoding»'
				}
			'''
			(1 .. 20).forEach [
				project.createFile('''src/main/java/Greeting«it».xtend''', '''
					class Greeting«it» {
						def greet() {
							#['hello', 'world'].map[toFirstUpper].join(' ')
						}
					}
				''')
			]
		]
	}

	@Test
	def void theyCanBeBuiltInParallel() {
		build("build", "--parallel")
	}

	@Test
	def void theyCanBeBuiltOneAfterTheOther() {
		build("build")
	}

	@Test
	def void theBuilderOfAProjectIsKeptForTheNextBuild() {
		build("build")

		val result = build(":project0:build", "--rerun-tasks", "--info")

		assertFalse(result.output.contains("Creating an Xtext builder"))
	}

	@Test
	def void theBuildersThatABuildDidNotUseAreClosedWhenItEnds() {
		build("build")

		val result = build(":project0:build", "--rerun-tasks", "--info")

		assertEquals(2, result.output.split("Closing the Xtext builder").length - 1)
	}
}
