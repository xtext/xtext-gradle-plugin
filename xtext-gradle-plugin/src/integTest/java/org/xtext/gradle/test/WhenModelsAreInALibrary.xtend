package org.xtext.gradle.test

import org.junit.Test
import org.xtext.gradle.test.GradleBuildTester.ProjectUnderTest

import static org.junit.Assert.*

/**
 * The library is a Java project without the Xtext plugin. Other projects only get its jar.
 */
class WhenModelsAreInALibrary extends AbstractIntegrationTest {

	ProjectUnderTest library
	ProjectUnderTest consumer

	override setup() {
		super.setup
		library = createSubProject("library")
		library.buildFile = '''
			apply plugin: 'java-library'
		'''
		library.createFile('src/main/resources/Order.dmodel', '''
			package shop {
				entity Order {
				}
			}
		''')
		consumer = createSubProject("consumer")
		consumer.buildFile = '''
			apply plugin: 'java'
			apply plugin: 'org.xtext.builder'

			«testLanguages»
		'''
		consumer.createFile('src/main/resources/OrderStatus.statemachine', '''
			statemachine shop.OrderStatus for shop.Order

			state open
			end
		''')
	}

	@Test
	def void theModelsOfALibraryInTheModelsConfigurationCanBeReferredTo() {
		consumer.buildFile << '''
			dependencies {
				xtextModels project('«library.path»')
			}
		'''

		build(consumer.path + ':generateXtext')

		consumer.file('build/statemachine/main/shop/OrderStatus.java').shouldExist
	}

	@Test
	def void aChangeToTheClassesOfALibraryWithModelsRegeneratesNothing() {
		consumer.buildFile << '''
			dependencies {
				xtextModels project('«library.path»')
			}
		'''
		val prices = library.createFile('src/main/java/shop/Prices.java', '''
			package shop;

			public class Prices {
			}
		''')
		build(consumer.path + ':generateXtext')
		val snapshot = snapshot(consumer.projectDir)

		prices.content = prices.contentAsString.replace('{', '{ public static int total() { return 0; }')
		val result = build(consumer.path + ':generateXtext')

		result.getXtextTask(consumer).shouldNotBeUpToDate
		snapshot.assertChangedClasses()
	}

	@Test
	def void aLibraryOnTheCompileClasspathIsNotSearchedForModels() {
		consumer.buildFile << '''
			dependencies {
				implementation project('«library.path»')
			}
		'''

		val result = buildAndFail(consumer.path + ':generateXtext')

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'shop.Order'"))
	}

	@Test
	def void aLibraryFromARepositoryIsPutOnTheModelpath() {
		consumer.buildFile << '''
			dependencies {
				xtextModels 'com.google.guava:guava:33.5.0-jre'
			}

			tasks.register('printModelpath') {
				def modelpath = generateXtext.modelpath
				inputs.files(modelpath)
				doLast {
					modelpath.each { println "on the model path: ${it.name}" }
				}
			}
		'''

		val result = build(consumer.path + ':printModelpath')

		assertTrue(result.output.contains("on the model path: guava-33.5.0-jre.jar"))
		assertTrue(result.output, result.output.contains("on the model path: failureaccess-"))
	}

	@Test
	def void theModelsOfALibraryThatWasRemovedCannotBeReferredTo() {
		val dependency = '''
			dependencies {
				xtextModels project('«library.path»')
			}
		'''
		consumer.buildFile << dependency
		build(consumer.path + ':generateXtext')

		consumer.buildFile.content = consumer.buildFile.contentAsString.replace(dependency, '')
		val result = buildAndFail(consumer.path + ':generateXtext')

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'shop.Order'"))
	}
}
