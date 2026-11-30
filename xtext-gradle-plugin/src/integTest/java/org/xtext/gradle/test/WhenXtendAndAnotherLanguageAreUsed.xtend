package org.xtext.gradle.test

import org.junit.Test

class WhenXtendAndAnotherLanguageAreUsed extends AbstractXtendIntegrationTest {

	override setup() {
		super.setup
		buildFile << testLanguages
	}

	@Test
	def void theirCodeIsCompiledTogether() {
		createModelAndXtendClass
		createFile('src/main/java/shop/Uses.java', '''
			package shop;

			public class Uses {
				Customer customer = new Customer();
				Report report = new Report();
			}
		''')

		build('compileJava')

		file('build/dmodel/main/shop/Customer.java').shouldExist
		file('build/xtend/main/shop/Report.java').shouldExist
		file('build/classes/java/main/shop/Uses.class').shouldExist
	}

	@Test
	def void aChangedXtendFileDoesNotGenerateTheModelsAgain() {
		val report = createModelAndXtendClass
		build('generateXtext')
		val snapshot = snapshot(projectDir)

		report.content = report.contentAsString.replace('"Customers"', '"All customers"')
		build('generateXtext')

		snapshot.assertChangedClasses('Report')
	}

	@Test
	def void aChangedModelDoesNotGenerateTheXtendFilesAgain() {
		createModelAndXtendClass
		build('generateXtext')
		val snapshot = snapshot(projectDir)

		file('src/main/resources/shop/Customer.dmodel').content = '''
			package shop {
				entity Customer {
					friend: Customer
				}
			}
		'''
		build('generateXtext')

		snapshot.assertChangedClasses('Customer')
	}

	private def createModelAndXtendClass() {
		createFile('src/main/resources/shop/Customer.dmodel', '''
			package shop {
				entity Customer {}
			}
		''')
		createFile('src/main/java/shop/Report.xtend', '''
			package shop

			class Report {
				def title() {
					"Customers"
				}
			}
		''')
	}
}
