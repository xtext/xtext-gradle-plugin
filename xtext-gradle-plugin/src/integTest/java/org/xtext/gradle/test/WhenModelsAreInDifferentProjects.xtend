package org.xtext.gradle.test

import java.io.File
import org.junit.Test
import org.xtext.gradle.test.GradleBuildTester.ProjectUnderTest

import static org.junit.Assert.*

/**
 * The models are resources. They are in the jar of their project. A project that depends on it reads that jar.
 */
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
		apply plugin: 'java'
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
	def void anUpStreamModelCannotBeReferredToAfterItWasRemoved() {
		build('classes')

		order.delete
		val result = buildAndFail('classes')

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'shop.Order'"))
	}
}
