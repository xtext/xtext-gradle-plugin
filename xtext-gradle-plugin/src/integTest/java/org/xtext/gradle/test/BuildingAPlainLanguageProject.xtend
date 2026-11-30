package org.xtext.gradle.test

import org.gradle.testkit.runner.TaskOutcome
import org.junit.Test

import static org.junit.Assert.*

class BuildingAPlainLanguageProject extends AbstractIntegrationTest {

	override setup() {
		super.setup
		buildFile << '''
			apply plugin: 'org.xtext.builder'

			«testLanguages»

			xtext.sourceSets {
				main {
					sources.srcDir 'src/main/models'
				}
			}
		'''
	}

	@Test
	def theGeneratorShouldRunOnValidInput() {
		file('src/main/models/HelloWorld.dmodel').content = '''
			entity HelloWorld {}
		'''

		build("generateXtext")

		file('build/dmodel/main/HelloWorld.java').shouldExist
	}

	@Test
	def void theJavaVersionIsTheOneOfTheBuildWithoutAJavaCompiler() {
		buildFile << '''
			tasks.register('printJavaVersion') {
				def javaVersion = tasks.named('generateXtext').flatMap { it.languages.dmodel.javaSourceLevel }
				doLast {
					println "generates Java ${javaVersion.get()}, build runs on Java ${JavaVersion.current().majorVersion}"
				}
			}
		'''

		val output = build('printJavaVersion').output

		val versions = java.util.regex.Pattern.compile('generates Java (\\d+), build runs on Java (\\d+)').matcher(output)
		assertTrue(versions.find)
		assertEquals(versions.group(2), versions.group(1))
	}

	@Test
	def void theFirstEntryOfTheModelpathWins() {
		createFile('first/shop/Order.dmodel', '''
			package shop {
				entity Order {
					fromFirst: Order
				}
			}
		''')
		createFile('second/shop/Order.dmodel', '''
			package shop {
				entity Order {
					fromSecond: Order
				}
			}
		''')
		createFile('src/main/models/Special.dmodel', '''
			entity Special extends shop.Order {}
		''')
		val modelpath = "generateXtext.modelpath.from('first', 'second')"
		buildFile << modelpath

		build('generateXtext')
		val firstWins = file('build/dmodel/main/Special.java').contentAsString
		buildFile.content = buildFile.contentAsString.replace(modelpath, "generateXtext.modelpath.from('second', 'first')")
		build('generateXtext')
		val secondWins = file('build/dmodel/main/Special.java').contentAsString

		assertTrue(firstWins, firstWins.contains('PROPERTIES = {"fromFirst"}'))
		assertTrue(secondWins, secondWins.contains('PROPERTIES = {"fromSecond"}'))
	}

	@Test
	def theGeneratorShouldNotRunWhenAllFilesAreUpToDate() {
		file('src/main/models/HelloWorld.dmodel').content = '''
			entity HelloWorld {}
		'''

		build("generateXtext")
		val secondResult = build("generateXtext")
		secondResult.xtextTask.shouldBeUpToDate
	}

	@Test
	def theGeneratorShouldOnlyRunForAffectedFiles() {
		val upStream = createFile('src/main/models/UpStream.dmodel', '''
			entity UpStream {}
		''')
		createFile('src/main/models/DownStream.dmodel', '''
			entity DownStream {
				upStream: UpStream
			}
		''')
		createFile('src/main/models/Unrelated.dmodel', '''
			entity Unrelated {}
		''')
		build("generateXtext")
		val snapshot = snapshot(projectDir)

		upStream.content = '''
			entity UpStream {
				unrelated: Unrelated
			}
		'''
		build("generateXtext")

		snapshot.assertChangedClasses("UpStream", "DownStream")
	}

	@Test
	def void aSourceSetCanReferToTheModelsOnItsModelpath() {
		putMainModelsOnTheModelpathOfTheTests

		build("generateTestXtext")

		file('build/dmodel/test/DownStream.java').shouldExist
	}

	@Test
	def void theModelsOfAFolderCannotBeReferredToAfterItWasRemoved() {
		putMainModelsOnTheModelpathOfTheTests
		build("generateTestXtext")

		file('src/main/models/UpStream.dmodel').delete
		file('src/main/models').delete
		val result = buildAndFail("generateTestXtext")

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'UpStream'"))
	}

	@Test
	def void theModelsOfAFolderCannotBeReferredToAfterItWasRemovedAndAllTasksRunAgain() {
		putMainModelsOnTheModelpathOfTheTests
		build("generateTestXtext")

		file('src/main/models/UpStream.dmodel').delete
		file('src/main/models').delete
		val result = buildAndFail("generateTestXtext", "--rerun-tasks")

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'UpStream'"))
	}

	@Test
	def void aChangeToAFileThatIsNoModelInAFolderOfTheModelpathRunsNothingAgain() {
		putMainModelsOnTheModelpathOfTheTests
		build("generateTestXtext")

		createFile('src/main/models/notes.txt', 'Not a model')
		val result = build("generateTestXtext")

		result.task(':generateTestXtext').shouldBeUpToDate
	}

	private def void putMainModelsOnTheModelpathOfTheTests() {
		buildFile << '''
			xtext.sourceSets {
				test {
					sources.srcDir 'src/test/models'
				}
			}

			generateTestXtext.modelpath.from(xtext.sourceSets.main.sources.sourceDirectories)
		'''
		createFile('src/main/models/UpStream.dmodel', '''
			entity UpStream {}
		''')
		createFile('src/test/models/DownStream.dmodel', '''
			entity DownStream extends UpStream {}
		''')
	}

	@Test
	def void generateOnceFoldersAreNotCleanedByCleanBuilds() {
		buildFile << '''xtext.languages.dmodel.generator.outlet.cleanAutomatically = false'''
		file('src/main/models/com/example/HelloWorld.dmodel').content = '''
			package com.example {
				entity HelloWorld {}
			}
		'''
		val staleFile = file('build/dmodel/main/com/example/Foo.java')
		staleFile.content = '''
			package com.example;
			public class Foo {}
		'''

		build('generateXtext')

		staleFile.shouldExist
	}

	@Test
	def void generateOnceFilesAreNotOverwrittenWhenTheirSourceChanges() {
		buildFile << '''xtext.languages.dmodel.generator.outlet.cleanAutomatically = false'''
		val sourceFile = file('src/main/models/com/example/HelloWorld.dmodel')
		sourceFile.content = '''
			package com.example {
				entity HelloWorld {}
			}
		'''
		build('generateXtext')
		val snapshot = snapshot(projectDir)

		sourceFile << "//change"
		build('generateXtext')
		snapshot.assertChangedClasses()
	}

	@Test
	def void generateOnceFoldersAreNotCleanedByGradleClean() {
		buildFile << '''xtext.languages.dmodel.generator.outlet.cleanAutomatically = false'''
		file('src/main/models/com/example/HelloWorld.dmodel').content = '''
			package com.example {
				entity HelloWorld {}
			}
		'''
		val staleFile = file('build/dmodel/main/com/example/Foo.java')
		staleFile.content = '''
			package com.example;
			public class Foo {}
		'''

		build('cleanGenerateXtext')

		staleFile.shouldExist
	}

	@Test
	def void languagesPublishedWithTheOldXtendCoordinatesUseTheConfiguredXtextVersion() {
		buildFile << '''
			dependencies {
				xtextLanguages 'org.eclipse.xtend:org.eclipse.xtend.lib:2.35.0'
			}

			tasks.register('printXtextClasspath') {
				def xtextClasspath = generateXtext.xtextClasspath
				doLast {
					xtextClasspath.each { println it.name }
				}
			}
		'''

		val output = build('printXtextClasspath').output

		assertTrue(output.contains('''org.eclipse.xtend.lib-«xtextVersion».jar'''))
		assertFalse(output.contains('org.eclipse.xtend.lib-2.35.0.jar'))
	}

	/*
	 * We currently lack a language with multiple file extensions,
	 * so we test that an empty set will be detected as "no sources"
	 * to at least have some coverage for the fact that fileExtensions
	 * is indeed a Set.
	 */
	@Test
	def void canOverrideFileExtensions() {
		buildFile << '''xtext.languages.dmodel.fileExtensions = []'''
		file('src/main/models/HelloWorld.dmodel').content = '''entity HelloWorld {}'''
		build('generateXtext').xtextTask.shouldBe(TaskOutcome.NO_SOURCE)
	}
}