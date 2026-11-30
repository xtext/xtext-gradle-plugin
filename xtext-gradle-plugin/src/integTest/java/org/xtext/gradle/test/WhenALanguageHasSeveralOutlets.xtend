package org.xtext.gradle.test

import org.junit.Test

/**
 * The domain model language writes a properties file for each entity into its outlet RESOURCES, in addition to the Java
 * code in its default outlet.
 */
class WhenALanguageHasSeveralOutlets extends AbstractIntegrationTest {

	override setup() {
		super.setup
		buildFile << '''
			apply plugin: 'java'
			apply plugin: 'org.xtext.builder'

			«testLanguages»

			xtext.languages.dmodel.generator.outlets {
				RESOURCES {
					producesResources = true
				}
			}
		'''
		createFile('src/main/resources/shop/Customer.dmodel', '''
			package shop {
				entity Customer {
					friend: Customer
				}
			}
		''')
	}

	@Test
	def void theFilesOfAnOutletForResourcesAreResources() {
		createFile('src/test/resources/shop/Supplier.dmodel', '''
			package shop {
				entity Supplier {}
			}
		''')

		build('testClasses')

		file('build/dmodelResources/main/shop/Customer.properties').shouldContain('''
			name=Customer
			features=friend
		''')
		file('build/resources/main/shop/Customer.properties').shouldExist
		file('build/dmodelResources/test/shop/Supplier.properties').shouldExist
		file('build/resources/test/shop/Supplier.properties').shouldExist
		file('build/dmodel/main/shop/Customer.properties').shouldNotExist
	}

	@Test
	def void theOutletIsAnOutputOfTheGenerator() {
		build('generateXtext')
		file('build/dmodelResources/main/shop/Customer.properties').delete

		val result = build('generateXtext')

		result.xtextTask.shouldNotBeUpToDate
		file('build/dmodelResources/main/shop/Customer.properties').shouldExist
	}

	@Test
	def void aFileOfTheOutletIsRemovedWithItsModel() {
		createFile('src/main/resources/shop/Supplier.dmodel', '''
			package shop {
				entity Supplier {}
			}
		''')
		build('generateXtext')

		file('src/main/resources/shop/Customer.dmodel').delete
		build('generateXtext')

		file('build/dmodelResources/main/shop/Customer.properties').shouldNotExist
		file('build/dmodelResources/main/shop/Supplier.properties').shouldExist
	}

	@Test
	def void staleFilesInTheOutletAreRemovedWhenEverythingIsGeneratedAgain() {
		build('generateXtext')
		createFile('build/dmodelResources/main/Stale.properties', 'stale=true')

		build('generateXtext', '--rerun-tasks')

		file('build/dmodelResources/main/Stale.properties').shouldNotExist
		file('build/dmodelResources/main/shop/Customer.properties').shouldExist
	}

	@Test
	def void theFolderOfTheOutletCanBeChanged() {
		buildFile << '''
			xtext.sourceSets.main.output.dir(xtext.languages.dmodel.generator.outlets.RESOURCES).set(layout.projectDirectory.dir('src-gen/resources'))
		'''

		build('processResources')

		file('src-gen/resources/shop/Customer.properties').shouldExist
		file('build/resources/main/shop/Customer.properties').shouldExist
		file('build/dmodelResources').shouldNotExist
	}
}
