package org.xtext.gradle.test

import java.util.zip.ZipFile
import org.gradle.util.GradleVersion
import org.junit.Test
import org.xtext.gradle.test.GradleBuildTester.ProjectUnderTest

import static org.junit.Assert.*

class WhenModelsArePublished extends AbstractIntegrationTest {

	ProjectUnderTest library
	ProjectUnderTest consumer

	/**
	 * Before Gradle 9, isolated projects reports that publishing from a subproject reads the root project. These builds
	 * use the configuration cache without isolated projects there.
	 */
	override setup() {
		if (GradleVersion.version(GradleBuildTester.GRADLE_VERSION) < GradleVersion.version("9.0")) {
			switchOffIsolatedProjects
		}
		super.setup
		library = createSubProject("library")
		library.buildFile = '''
			apply plugin: 'java-library'
			apply plugin: 'org.xtext.builder'
			apply plugin: 'maven-publish'

			group = 'org.example'
			version = '1.0'

			«testLanguages»

			publishing {
				publications {
					library(MavenPublication) {
						from components.java
					}
				}
				repositories {
					maven {
						url = layout.projectDirectory.dir('../repository')
					}
				}
			}
		'''
		library.createFile('src/main/java/Order.dmodel', '''
			package shop {
				entity Order {
				}
			}
		''')
		consumer = createSubProject("consumer")
		consumer.buildFile = '''
			apply plugin: 'java'
			apply plugin: 'org.xtext.builder'

			repositories {
				maven {
					url = layout.projectDirectory.dir('../repository')
				}
				mavenCentral()
			}

			«testLanguages»

			dependencies {
				xtextModels 'org.example:library:1.0'
			}
		'''
		consumer.createFile('src/main/resources/OrderStatus.statemachine', '''
			statemachine shop.OrderStatus for shop.Order

			state open
			end
		''')
	}

	@Test
	def void aJarWithTheModelsIsPublished() {
		build(library.path + ':publish')

		val modelsJar = new ZipFile(file('repository/org/example/library/1.0/library-1.0-models.jar'))
		try {
			assertNotNull(modelsJar.getEntry('Order.dmodel'))
		} finally {
			modelsJar.close
		}
	}

	@Test
	def void thePublishedModelsCanBeReferredTo() {
		build(library.path + ':publish')

		build(consumer.path + ':generateXtext')

		consumer.file('build/statemachine/main/shop/OrderStatus.java').shouldExist
	}

	@Test
	def void aProjectWithoutModelsPublishesNoJarForThem() {
		library.buildFile << '''
			xtext.languages.configureEach {
				usesModelpath = false
			}
		'''

		build(library.path + ':publish')

		file('repository/org/example/library/1.0/library-1.0.jar').shouldExist
		file('repository/org/example/library/1.0/library-1.0-models.jar').shouldNotExist
	}
}
