package org.xtext.gradle.test

import java.io.File
import org.junit.Test

import static org.junit.Assert.*

class WhenLanguagesReferToEachOther extends AbstractIntegrationTest {

	File order
	File orderStatus

	override setup() {
		super.setup
		buildFile << '''
			apply plugin: 'java'
			apply plugin: 'org.xtext.builder'

			«testLanguages»
		'''
		order = createFile('src/main/resources/Order.dmodel', '''
			package shop {
				entity Order {
					status: shop.OrderStatus
				}
			}
		''')
		orderStatus = createFile('src/main/resources/OrderStatus.statemachine', '''
			statemachine shop.OrderStatus for shop.Order

			events
				pay
			end

			state open
				pay => paid
			end

			state paid
			end
		''')
		createFile('src/main/resources/Customer.dmodel', '''
			package shop {
				entity Customer {
				}
			}
		''')
	}

	@Test
	def void theCodeOfBothLanguagesIsGeneratedAndCompiled() {
		build('classes')

		file('build/dmodel/main/shop/Order.java').shouldExist
		file('build/statemachine/main/shop/OrderStatus.java').shouldExist
		file('build/classes/java/main/shop/Order.class').shouldExist
		file('build/classes/java/main/shop/OrderStatus.class').shouldExist
	}

	@Test
	def void aChangeToAStatemachineRegeneratesTheEntityThatUsesIt() {
		build('generateXtext')
		val snapshot = snapshot(projectDir)

		orderStatus << '''
			state shipped
			end
		'''
		build('generateXtext')

		snapshot.assertChangedClasses('OrderStatus', 'Order')
	}

	@Test
	def void aChangeToAnEntityRegeneratesTheStatemachineThatTracksIt() {
		build('generateXtext')
		val snapshot = snapshot(projectDir)

		order.content = '''
			package shop {
				entity Order {
					status: shop.OrderStatus
					customer: shop.Customer
				}
			}
		'''
		build('generateXtext')

		snapshot.assertChangedClasses('Order', 'OrderStatus')
	}

	@Test
	def void anEntityCannotUseAStatemachineThatWasRemoved() {
		build('generateXtext')

		orderStatus.delete
		val result = buildAndFail('generateXtext')

		assertTrue(result.output.contains("Couldn't resolve reference to Type 'shop.OrderStatus'"))
	}

	@Test
	def void aStatemachineCannotTrackAnEntityThatWasRemoved() {
		build('generateXtext')

		order.delete
		val result = buildAndFail('generateXtext')

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'shop.Order'"))
	}
}
