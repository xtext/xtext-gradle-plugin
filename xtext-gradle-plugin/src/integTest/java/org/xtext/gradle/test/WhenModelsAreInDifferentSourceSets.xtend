package org.xtext.gradle.test

import java.io.File
import org.junit.Test

import static org.junit.Assert.*

class WhenModelsAreInDifferentSourceSets extends AbstractIntegrationTest {

	File order

	override setup() {
		super.setup
		buildFile << '''
			apply plugin: 'java'
			apply plugin: 'org.xtext.builder'

			«testLanguages»

			sourceSets {
				unrelated
			}
		'''
		order = createFile('src/main/resources/Order.dmodel', '''
			package shop {
				entity Order {
				}
			}
		''')
		createFile('src/test/resources/OrderStatus.statemachine', '''
			statemachine shop.OrderStatus for shop.Order

			state open
			end
		''')
	}

	@Test
	def void testModelsCanReferToMainModels() {
		build('testClasses')

		file('build/statemachine/test/shop/OrderStatus.java').shouldExist
		file('build/classes/java/test/shop/OrderStatus.class').shouldExist
	}

	@Test
	def void theModelsInEverySourceFolderCanBeReferredTo() {
		buildFile << '''
			xtext.sourceSets.main.sources.srcDir('src/main/models')
		'''
		createFile('src/main/java/Customer.dmodel', '''
			package shop {
				entity Customer {
				}
			}
		''')
		createFile('src/main/models/Shipment.dmodel', '''
			package shop {
				entity Shipment {
				}
			}
		''')
		createFile('src/test/resources/Delivery.dmodel', '''
			package shop {
				entity Delivery {
					customer: shop.Customer
					shipment: shop.Shipment
				}
			}
		''')

		build('testClasses')
	}

	@Test
	def void theModelsOfALanguageThatDoesNotUseTheModelpathCannotBeReferredTo() {
		buildFile << '''
			xtext.languages.dmodel.usesModelpath = false
		'''

		val result = buildAndFail('testClasses')

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'shop.Order'"))
	}

	@Test
	def void mainModelsCannotReferToTestModels() {
		build('testClasses')

		order.content = '''
			package shop {
				entity Order {
					status: shop.OrderStatus
				}
			}
		'''
		val result = buildAndFail('testClasses')

		assertTrue(result.output.contains("Couldn't resolve reference to Type 'shop.OrderStatus'"))
	}

	@Test
	def void modelsOfASourceSetThatIsNotADependencyCannotBeReferredTo() {
		val shipment = createFile('src/unrelated/resources/Shipment.dmodel', '''
			package shop {
				entity Shipment {
				}
			}
		''')
		build('classes', 'unrelatedClasses')

		shipment.content = '''
			package shop {
				entity Shipment {
					order: shop.Order
				}
			}
		'''
		val result = buildAndFail('classes', 'unrelatedClasses')

		assertTrue(result.output.contains("Couldn't resolve reference to Type 'shop.Order'"))
	}

	@Test
	def void aSourceSetThatDependsOnItsProjectCanReferToTheMainModels() {
		buildFile << '''
			dependencies {
				unrelatedImplementation project(path)
			}
		'''
		createFile('src/unrelated/resources/Shipment.dmodel', '''
			package shop {
				entity Shipment {
					order: shop.Order
				}
			}
		''')

		build('unrelatedClasses')
	}

	@Test
	def void aChangeToAMainModelRegeneratesTheTestModelsThatReferToIt() {
		build('testClasses')
		val snapshot = snapshot(projectDir)

		order.content = '''
			package shop {
				entity Order {
					previous: shop.Order
				}
			}
		'''
		build('testClasses')

		snapshot.assertChangedClasses('Order', 'OrderStatus')
	}

	@Test
	def void aMainModelCannotBeReferredToAfterItWasRemoved() {
		createFile('src/main/resources/Customer.dmodel', '''
			package shop {
				entity Customer {
				}
			}
		''')
		build('testClasses')

		order.delete
		val result = buildAndFail('testClasses')

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'shop.Order'"))
	}
}
