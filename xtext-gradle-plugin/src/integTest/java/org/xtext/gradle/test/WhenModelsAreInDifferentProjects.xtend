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
		order = upStreamProject.createFile('src/main/resources/Order.dmodel', entity('Order'))
		downStreamProject.createFile('src/main/resources/OrderStatus.statemachine', statemachine('OrderStatus', 'Order'))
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
		downStreamProject.createFile('src/main/resources/CustomerStatus.statemachine', statemachine('CustomerStatus', 'Customer'))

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
	def void projectsWithTheSameNameOfferTheirModelsSeparately() {
		val right = createProjectsWithTheSameName
		build('classes')
		val snapshot = snapshot(downStreamProject.projectDir)

		changeTheModelOf(right)
		build('classes')

		snapshot.assertChangedClasses('SupplierStatus')
	}

	@Test
	def void projectsWithTheSameNameOfferTheirModelsSeparatelyInAnotherLocation() {
		useLocalBuildCache
		val right = createProjectsWithTheSameName
		build('generateXtext', '--build-cache')

		relocate
		build('generateXtext', '--build-cache').getXtextTask(downStreamProject).shouldBe(TaskOutcome.FROM_CACHE)
		val snapshot = snapshot(downStreamProject.projectDir)
		changeTheModelOf(right)
		build('generateXtext', '--build-cache')

		snapshot.assertChangedClasses('SupplierStatus')
	}

	/**
	 * Two projects called shop, each with a model at the same path. Returns the second one.
	 */
	private def createProjectsWithTheSameName() {
		val left = createSubProject("left").createSubProject("shop")
		val right = createSubProject("right").createSubProject("shop")
		left.buildFile = javaProject
		right.buildFile = javaProject
		downStreamProject.buildFile << '''

			dependencies {
				implementation project('«left.path»')
				implementation project('«right.path»')
			}
		'''
		left.createFile('src/main/resources/Shop.dmodel', '''
			package left {
				entity Customer {
				}
			}
		''')
		right.createFile('src/main/resources/Shop.dmodel', '''
			package right {
				entity Supplier {
				}
			}
		''')
		downStreamProject.createFile('src/main/resources/CustomerStatus.statemachine', '''
			statemachine shop.CustomerStatus for left.Customer

			state open
			end
		''')
		downStreamProject.createFile('src/main/resources/SupplierStatus.statemachine', '''
			statemachine shop.SupplierStatus for right.Supplier

			state open
			end
		''')
		right
	}

	private def void changeTheModelOf(ProjectUnderTest right) {
		right.file('src/main/resources/Shop.dmodel').content = '''
			package right {
				entity Supplier {
					previous: right.Supplier
				}
			}
		'''
	}

	@Test
	def void aChangeThatExportsTheSameObjectsRegeneratesNothingDownStream() {
		build('classes')
		val snapshot = snapshot(downStreamProject.projectDir)

		order.content = '''
			package shop {

				entity Order {

				}
			}
		'''
		build('classes')

		snapshot.assertChangedClasses()
	}

	@Test
	def void aProjectSeesTheUpStreamModelsAfterAnotherProjectSawAnotherVersionOfThem() {
		val otherDownStreamProject = createSubProject("otherDownStream")
		otherDownStreamProject.buildFile = downStreamProject.buildFile.contentAsString
		otherDownStreamProject.createFile('src/main/resources/Customer.dmodel', entity('Customer'))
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
		downStreamProject.createFile('src/main/resources/OrderPayment.statemachine', statemachine('OrderPayment', 'Order'))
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
		downStreamProject.createFile('src/main/resources/OrderPayment.statemachine', statemachine('OrderPayment', 'Order'))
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
	def void anUpStreamChangeAfterTheCodeWasTakenFromTheCacheOnlyRegeneratesWhatRefersToIt() {
		useLocalBuildCache
		createUnrelatedModels
		build('generateXtext', '--build-cache')

		relocate
		build('generateXtext', '--build-cache').getXtextTask(downStreamProject).shouldBe(TaskOutcome.FROM_CACHE)
		val snapshot = snapshot(downStreamProject.projectDir)
		upStreamProject.file('src/main/resources/Order.dmodel').content = '''
			package shop {
				entity Order {
					previous: shop.Order
				}
			}
		'''
		build('generateXtext', '--build-cache')

		snapshot.assertChangedClasses('OrderStatus')
	}

	@Test
	def void afterAFailedBuildOnlyTheDownStreamModelsThatReferToAnUpStreamChangeAreGeneratedAgain() {
		createUnrelatedModels
		val broken = downStreamProject.createFile('src/main/resources/Broken.statemachine', statemachine('Broken', 'Order'))
		val valid = broken.contentAsString
		build('generateXtext')
		val snapshot = snapshot(downStreamProject.projectDir)

		order.content = '''
			package shop {
				entity Order {
					previous: shop.Order
				}
			}
		'''
		broken.content = valid.replace('shop.Order', 'shop.Missing')
		buildAndFail('generateXtext')
		broken.content = valid
		build('generateXtext')

		snapshot.assertChangedClasses('OrderStatus', 'Broken')
	}

	@Test
	def void aChangedUpStreamClassAndModelOnlyRegenerateTheDownStreamFilesThatReferToThem() {
		downStreamProject.buildFile << '''
			apply plugin: 'org.xtext.xtend'

			dependencies {
				implementation 'org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»'
			}
		'''
		createUnrelatedModels
		val prices = upStreamProject.createFile('src/main/java/shop/Prices.java', '''
			package shop;

			public class Prices {
				public static int total() {
					return 0;
				}
			}
		''')
		downStreamProject.createFile('src/main/java/shop/Report.xtend', '''
			package shop

			class Report {
				def total() {
					Prices.total
				}
			}
		''')
		downStreamProject.createFile('src/main/java/shop/Unrelated.xtend', '''
			package shop

			class Unrelated {}
		''')
		build('generateXtext')
		val snapshot = snapshot(downStreamProject.projectDir)

		prices.content = prices.contentAsString.replace('public static int total()', 'public static long total()')
		order.content = '''
			package shop {
				entity Order {
					previous: shop.Order
				}
			}
		'''
		build('generateXtext')

		snapshot.assertChangedClasses('Report', 'OrderStatus')
	}

	@Test
	def void onlyTheUpStreamModelsThatChangedAreIndexedAgain() {
		createUnrelatedModels
		build('generateXtext')

		order << '\n'
		val result = build('generateXtext', '--info')

		assertTrue(result.output, result.output.contains("Indexed 1 of 2 models of"))
	}

	private def void createUnrelatedModels() {
		upStreamProject.createFile('src/main/resources/Unrelated.dmodel', entity('Unrelated'))
		downStreamProject.createFile('src/main/resources/UnrelatedStatus.statemachine', statemachine('UnrelatedStatus', 'Unrelated'))
	}

	@Test
	def void theIndexOfTheDownStreamProjectHasNoAbsolutePaths() {
		build('generateXtext')

		val index = new String(downStreamProject.file('build/tmp/generateXtext/xtext-index').content, StandardCharsets.ISO_8859_1)
		assertFalse(index.replaceAll("[^ -~]", "|"), index.contains(rootProject.projectDir.parentFile.name))
	}

	@Test
	def void aNameRefersToTheFirstProjectThatExportsItAlsoAfterTheProjectsChangedPlaces() {
		val left = createSubProject("left")
		val right = createSubProject("right")
		left.buildFile = javaProject
		right.buildFile = javaProject
		left.createFile('src/main/resources/Order.dmodel', '''
			package shop {
				entity Order {
					fromLeft: shop.Order
				}
			}
		''')
		right.createFile('src/main/resources/legacy/Order.dmodel', '''
			package shop {
				entity Order {
					fromRight: shop.Order
				}
			}
		''')
		val consumer = createSubProject("consumer")
		consumer.createFile('src/main/resources/Return.dmodel', '''
			package shop {
				entity Return extends shop.Order {
				}
			}
		''')
		val returnClass = consumer.file('build/dmodel/main/shop/Return.java')
		consumer.buildFile = modelsOf(left, right)
		build(consumer.path + ':generateXtext')
		assertTrue(returnClass.contentAsString.contains('"fromLeft"'))

		consumer.buildFile = modelsOf(right, left)
		build(consumer.path + ':generateXtext')

		assertTrue(returnClass.contentAsString.contains('"fromRight"'))
	}

	private def modelsOf(ProjectUnderTest first, ProjectUnderTest second) '''
		«javaProject»

		dependencies {
			xtextModels project('«first.path»')
			xtextModels project('«second.path»')
		}
	'''

	@Test
	def void anUpStreamModelCanBeReferredToAfterItWasAdded() {
		build('classes')

		upStreamProject.createFile('src/main/resources/Customer.dmodel', entity('Customer'))
		downStreamProject.createFile('src/main/resources/CustomerStatus.statemachine', statemachine('CustomerStatus', 'Customer'))
		build('classes')

		downStreamProject.file('build/classes/java/main/shop/CustomerStatus.class').shouldExist
	}

	@Test
	def void anUpStreamModelCannotBeReferredToAfterItWasRemoved() {
		build('classes')

		order.delete
		val result = buildAndFail('classes')

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'shop.Order'"))
	}
}
