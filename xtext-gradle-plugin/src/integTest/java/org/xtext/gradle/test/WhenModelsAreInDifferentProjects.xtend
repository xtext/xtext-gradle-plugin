package org.xtext.gradle.test

import java.io.File
import java.nio.charset.StandardCharsets
import org.gradle.testkit.runner.TaskOutcome
import org.junit.Test
import org.xtext.gradle.test.GradleBuildTester.ProjectUnderTest

import static org.junit.Assert.*

class WhenModelsAreInDifferentProjects extends AbstractIntegrationTest {

	ProjectUnderTest upStreamProject
	ProjectUnderTest downStreamProject
	File order

	override setup() {
		super.setup
		upStreamProject = createSubProject("upStream")
		downStreamProject = createSubProject("downStream")
		upStreamProject.buildFile = javaProject
		downStreamProject.buildFile = '''
			«javaProject»

			dependencies {
				implementation project('«upStreamProject.path»')
			}
		'''
		order = upStreamProject.createFile('src/main/resources/Order.dmodel', '''
			package shop {
				entity Order {
				}
			}
		''')
		downStreamProject.createFile('src/main/resources/OrderStatus.statemachine', '''
			statemachine shop.OrderStatus for shop.Order

			state open
			end
		''')
	}

	private def getJavaProject() '''
		apply plugin: 'java-library'
		apply plugin: 'org.xtext.builder'

		«testLanguages»
	'''

	@Test
	def void upStreamModelsCanBeReferredTo() {
		build('classes')

		downStreamProject.file('build/statemachine/main/shop/OrderStatus.java').shouldExist
		downStreamProject.file('build/classes/java/main/shop/OrderStatus.class').shouldExist
	}

	@Test
	def void theModelsOfAnApiDependencyAreHandedOn() {
		downStreamProject.buildFile << '''
			dependencies {
				api project('«upStreamProject.path»')
			}
		'''

		build(furtherDownStreamProject.path + ':generateXtext')
	}

	@Test
	def void theModelsOfAnImplementationDependencyAreNotHandedOn() {
		val result = buildAndFail(furtherDownStreamProject.path + ':generateXtext')

		assertTrue(result.output.contains("Couldn't resolve reference to Type 'shop.Order'"))
	}

	private def getFurtherDownStreamProject() {
		val project = createSubProject("furtherDownStream")
		project.buildFile = '''
			«javaProject»

			dependencies {
				implementation project('«downStreamProject.path»')
			}
		'''
		project.createFile('src/main/resources/Return.dmodel', '''
			package shop {
				entity Return {
					order: shop.Order
				}
			}
		''')
		project
	}

	@Test
	def void aFolderThatATaskFillsWithModelsIsFilledFirst() {
		upStreamProject.buildFile << '''
			def writeCustomer = tasks.register('writeCustomer') {
				def folder = layout.buildDirectory.dir('written-models')
				outputs.dir(folder)
				doLast {
					folder.get().file('Customer.dmodel').asFile.text = 'package shop { entity Customer {} }'
				}
			}

			xtext.sourceSets.main.sources.srcDir(writeCustomer)
		'''
		downStreamProject.createFile('src/main/resources/CustomerStatus.statemachine', '''
			statemachine shop.CustomerStatus for shop.Customer

			state active
			end
		''')

		build(downStreamProject.path + ':generateXtext')
	}

	@Test
	def void downStreamModelsCannotBeReferredTo() {
		build('classes')

		order.content = '''
			package shop {
				entity Order {
					status: shop.OrderStatus
				}
			}
		'''
		val result = buildAndFail('classes')

		assertTrue(result.output.contains("Couldn't resolve reference to Type 'shop.OrderStatus'"))
	}

	@Test
	def void aChangeToAnUpStreamModelRegeneratesTheDownStreamModelsThatReferToIt() {
		build('classes')
		val snapshot = snapshot(downStreamProject.projectDir)

		order.content = '''
			package shop {
				entity Order {
					previous: shop.Order
				}
			}
		'''
		build('classes')

		snapshot.assertChangedClasses('OrderStatus')
	}

	@Test
	def void aProjectSeesTheUpStreamModelsAfterAnotherProjectSawAnotherVersionOfThem() {
		val otherDownStreamProject = createSubProject("otherDownStream")
		otherDownStreamProject.buildFile = downStreamProject.buildFile.contentAsString
		otherDownStreamProject.createFile('src/main/resources/Customer.dmodel', '''
			package shop {
				entity Customer {
				}
			}
		''')
		val originalOrder = order.contentAsString
		build('generateXtext')

		order.content = order.contentAsString.replace('Order', 'Purchase')
		build(otherDownStreamProject.path + ':generateXtext')
		order.content = originalOrder
		downStreamProject.file('src/main/resources/OrderStatus.statemachine') << '''
			state closed
			end
		'''

		build(downStreamProject.path + ':generateXtext')
	}

	@Test
	def void anotherDaemonOnlyGeneratesTheDownStreamModelsThatChanged() {
		downStreamProject.createFile('src/main/resources/OrderPayment.statemachine', '''
			statemachine shop.OrderPayment for shop.Order

			state unpaid
			end
		''')
		build('generateXtext')

		inAnotherDaemon [
			val snapshot = snapshot(downStreamProject.projectDir)
			downStreamProject.file('src/main/resources/OrderStatus.statemachine') << '''
				state closed
				end
			'''
			build('generateXtext')
			snapshot.assertChangedClasses('OrderStatus')
		]
	}

	@Test
	def void anUpStreamModelCanMoveToAnotherSourceFolder() {
		build('generateXtext')

		val movedOrder = upStreamProject.file('src/main/java/Order.dmodel')
		movedOrder.content = order.contentAsString
		order.delete
		build('generateXtext').getXtextTask(downStreamProject).shouldBeUpToDate
		downStreamProject.file('src/main/resources/OrderStatus.statemachine') << '''
			state closed
			end
		'''

		build('generateXtext')
	}

	@Test
	def void theDownStreamCodeIsTakenFromTheCacheInAnotherLocation() {
		useLocalBuildCache
		downStreamProject.createFile('src/main/resources/OrderPayment.statemachine', '''
			statemachine shop.OrderPayment for shop.Order

			state unpaid
			end
		''')
		build('generateXtext', '--build-cache')

		relocate
		build('generateXtext', '--build-cache').getXtextTask(downStreamProject).shouldBe(TaskOutcome.FROM_CACHE)
		val snapshot = snapshot(downStreamProject.projectDir)
		downStreamProject.file('src/main/resources/OrderStatus.statemachine') << '''
			state closed
			end
		'''
		build('generateXtext', '--build-cache')

		snapshot.assertChangedClasses('OrderStatus')
	}

	@Test
	def void theIndexOfTheDownStreamProjectHasNoAbsolutePaths() {
		build('generateXtext')

		val index = new String(downStreamProject.file('build/tmp/generateXtext/xtext-index').content, StandardCharsets.UTF_8)
		assertFalse(index.contains(rootProject.projectDir.parentFile.name))
	}

	@Test
	def void anUpStreamModelCannotBeReferredToAfterItWasRemoved() {
		build('classes')

		order.delete
		val result = buildAndFail('classes')

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'shop.Order'"))
	}
}
