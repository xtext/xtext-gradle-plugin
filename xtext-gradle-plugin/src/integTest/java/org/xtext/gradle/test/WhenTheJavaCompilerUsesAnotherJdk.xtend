package org.xtext.gradle.test

import org.gradle.testkit.runner.TaskOutcome
import org.junit.Test

import static org.junit.Assert.*

/**
 * The files can only refer to the classes that the Java compiler of the generated code uses.
 */
class WhenTheJavaCompilerUsesAnotherJdk extends AbstractXtendIntegrationTest {

	@Test
	def void theClassesOfGradleCannotBeUsed() {
		createFile('src/main/java/UsesGradle.xtend', '''
			class UsesGradle {
				def gradle() {
					typeof(org.gradle.api.Action)
				}
			}
		''')

		val result = buildAndFail('compileJava')

		assertEquals(TaskOutcome.FAILED, result.xtextTask.outcome)
		assertTrue(result.output.contains('org.gradle.api.Action cannot be resolved'))
	}

	@Test
	def void theClassesOfTheJdkOfTheCompilerCanBeUsed() {
		createFile('src/main/java/UsesJava21.xtend', usesJava21)

		build('compileJava')
	}

	@Test
	def void theClassesOfTheToolchainAreUsed() {
		buildFile << '''
			java.toolchain.languageVersion = JavaLanguageVersion.of(17)
		'''
		createFile('src/main/java/UsesJava21.xtend', usesJava21)

		val result = buildAndFail('compileJava')

		assertEquals(TaskOutcome.FAILED, result.xtextTask.outcome)
		assertTrue(result.output.contains('getFirst'))
		assertTrue(result.output.contains('1 error'))
	}

	@Test
	def void theClassesOfTheReleaseAreUsed() {
		buildFile << '''
			tasks.named('compileJava') {
				options.release = 17
			}
		'''
		createFile('src/main/java/UsesJava21.xtend', usesJava21)

		val result = buildAndFail('compileJava')

		assertEquals(TaskOutcome.FAILED, result.xtextTask.outcome)
		assertTrue(result.output.contains('getFirst'))
		assertTrue(result.output.contains('1 error'))
	}

	@Test
	def void theClassesOfTheReleaseAreUsedWithAJava11Compiler() {
		buildFile << '''
			java.toolchain.languageVersion = JavaLanguageVersion.of(11)
			tasks.named('compileJava') {
				options.release = 8
			}
		'''
		createFile('src/main/java/UsesJava11.xtend', '''
			class UsesJava11 {
				def blank(java.util.List<String> list) {
					list.isEmpty || list.get(0).isBlank
				}
			}
		''')

		val result = buildAndFail('compileJava')

		assertEquals(TaskOutcome.FAILED, result.xtextTask.outcome)
		assertTrue(result.output.contains('isBlank'))
		assertTrue(result.output.contains('1 error'))
	}

	private def getUsesJava21() '''
		class UsesJava21 {
			def first(java.util.List<String> list) {
				list.getFirst
			}
		}
	'''
}
