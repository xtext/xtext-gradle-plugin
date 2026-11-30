package org.xtext.gradle.test

import java.util.regex.Pattern
import org.junit.Test

import static org.junit.Assert.*

/**
 * Tests for Xtend projects that do not use the default configuration.
 */
class BuildingANonStandardXtendProject extends AbstractXtendIntegrationTest {

	@Test
	def void compilesToJava8SourceWhenConfigured() {
		createHelloWorld
		buildFile << '''
			java.sourceCompatibility = "1.8"
		'''

		build('generateXtext')

		val generatedJava = file('build/xtend/main/HelloWorld.java').contentAsString
		val lambda = Pattern.compile('''\(String \w+\) -> \{''')
		assertTrue(lambda.matcher(generatedJava).find)
	}

	@Test
	def void failsWhenTheJavaVersionIsTooOldForXtext() {
		createHelloWorld
		buildFile << '''
			xtend.generator.javaSourceLevel = 7
		'''

		val result = buildAndFail('generateXtext')

		assertTrue(result.output.contains('Xtext cannot generate code for Java 7. The oldest supported version is Java 8.'))
	}

	@Test
	def void theJavaVersionIsTheSourceCompatibilityOfTheCompiler() {
		buildFile << '''
			java.sourceCompatibility = "11"
			compileTestJava.sourceCompatibility = "17"
		'''

		val output = build('printJavaVersions').output

		assertTrue(output.contains('generateXtext generates Java 11'))
		assertTrue(output.contains('generateTestXtext generates Java 17'))
	}

	@Test
	def void theJavaVersionIsTheReleaseOfTheCompilerIfItIsSet() {
		buildFile << '''
			java.sourceCompatibility = "17"
			compileJava.options.release = 11
		'''

		val output = build('printJavaVersions').output

		assertTrue(output.contains('generateXtext generates Java 11'))
		assertTrue(output.contains('generateTestXtext generates Java 17'))
	}

	@Test
	def void aJavaVersionSetOnTheLanguageWins() {
		buildFile << '''
			java.sourceCompatibility = "17"
			xtend.generator.javaSourceLevel = 11
		'''

		val output = build('printJavaVersions').output

		assertTrue(output.contains('generateXtext generates Java 11'))
		assertTrue(output.contains('generateTestXtext generates Java 11'))
	}

	override setup() {
		super.setup
		buildFile << '''
			tasks.register('printJavaVersions') {
				def javaVersions = tasks.withType(org.xtext.gradle.tasks.XtextGenerate).collectEntries { generator ->
					[generator.name, generator.languages.xtend.javaSourceLevel]
				}
				doLast {
					javaVersions.each { generator, javaVersion -> println "${generator} generates Java ${javaVersion.get()}" }
				}
			}
		'''
	}

	@Test
	def void javaSourcesAreReadWithTheJavaVersionOfTheProject() {
		buildFile << '''
			java.sourceCompatibility = "17"
			xtend.generator.javaSourceLevel = 8
		'''
		createFile('src/main/java/Point.java', '''
			public record Point(int x, int y) {}
		''')
		createFile('src/main/java/Origin.xtend', '''
			class Origin {
				def int sum() {
					val origin = new Point(0, 0)
					origin.x + origin.y
				}
			}
		''')

		build('generateXtext')

		file('build/xtend/main/Origin.java').shouldExist
	}

	@Test
	def void failsOnConstantBooleanExpressionWhenConfigured() {
		createFile('src/main/java/HelloWorld.xtend', '''
			class HelloWorld {
				
				def void helloWorld() {
					if (true) {
					}
				}
				
			}
		''')
		buildFile << '''
			xtext.languages.xtend.validator {
				error 'org.eclipse.xtext.xbase.validation.IssueCodes.constant_condition'
			}
		'''

		val result = buildAndFail('build')

		assertTrue(result.output, Pattern.compile('HelloWorld\\.xtend:4:\\d+: error: Constant condition is always true').matcher(result.output).find)
		assertTrue(result.output.contains('Xtext validation failed; see the errors below.'))
		assertTrue(result.output.contains('1 error'))
	}

	@Test
	def void aSeverityWinsOverAPreferenceWithTheSameKey() {
		createFile('src/main/java/HelloWorld.xtend', '''
			class HelloWorld {
				def void helloWorld() {
					if (true) {
					}
				}
			}
		''')
		buildFile << '''
			xtext.languages.xtend {
				validator {
					error 'org.eclipse.xtext.xbase.validation.IssueCodes.constant_condition'
				}
				preferences('org.eclipse.xtext.xbase.validation.IssueCodes.constant_condition' : 'ignore')
			}
		'''

		val result = buildAndFail('build')

		assertTrue(result.output.contains('Constant condition is always true'))
	}

	@Test
	def void theOutputsFollowTheBuildDirectory() {
		createHelloWorld
		buildFile << '''
			layout.buildDirectory = file('out')
		'''

		build('build')

		file('out/xtend/main/HelloWorld.java').shouldExist
		file('out/classes/java/main/HelloWorld.class').shouldExist
		file('build').shouldNotExist
	}

	@Test
	def void xtendFilesInAFolderOfTheJavaSourceSetAreCompiled() {
		buildFile << '''
			sourceSets.main.java.srcDir 'src'
		'''
		createFile('src/Named.java', '''
			public interface Named {}
		''')
		createFile('src/Person.xtend', '''
			class Person implements Named {}
		''')

		build('build')

		file('build/classes/java/main/Person.class').shouldExist
	}

	@Test
	def void aFolderThatJavaDoesNotKnowCanBeAdded() {
		buildFile << '''
			sourceSets.main.xtend.sources.srcDir 'src/main/xtend'
		'''
		createFile('src/main/java/Named.java', '''
			public interface Named {}
		''')
		createFile('src/main/xtend/Person.xtend', '''
			class Person implements Named {}
		''')

		build('build')

		file('build/classes/java/main/Person.class').shouldExist
	}

	@Test
	def void theFolderOfTheGeneratedCodeCanAlsoBeAJavaSourceFolder() {
		createHelloWorld
		buildFile << '''
			sourceSets.main.xtend.outputDir = file('xtend-gen')
			sourceSets.main.java.srcDir 'xtend-gen'
		'''

		build('build')
		val secondBuild = build('build')

		file('build/classes/java/main/HelloWorld.class').shouldExist
		secondBuild.xtextTask.shouldBeUpToDate
	}

	@Test
	def void xtendCanReferToJavaSourcesFromAnotherTask() {
		buildFile << '''
			def generateJava = tasks.register('generateJava') {
				def generatedJava = layout.buildDirectory.dir('generated-java')
				outputs.dir(generatedJava)
				doLast {
					generatedJava.get().file('Generated.java').asFile.text = 'public class Generated {}'
				}
			}

			sourceSets.main.java.srcDir(generateJava)
		'''
		createFile('src/main/java/Special.xtend', '''
			class Special extends Generated {}
		''')

		build('build')

		file('build/classes/java/main/Generated.class').shouldExist
		file('build/classes/java/main/Special.class').shouldExist
	}

}