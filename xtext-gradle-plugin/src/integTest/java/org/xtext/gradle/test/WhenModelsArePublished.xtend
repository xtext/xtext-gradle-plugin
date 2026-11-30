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

			«publish('java')»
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

	private def publish(String component) '''
		publishing {
			publications {
				library(MavenPublication) {
					from components.«component»
				}
			}
			repositories {
				maven {
					url = layout.projectDirectory.dir('../repository')
				}
			}
		}
	'''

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
	def void theModelsThatAPublishedLibraryReadsAreHandedOn() {
		val base = createSubProject("base")
		base.buildFile = '''
			apply plugin: 'java-library'
			apply plugin: 'org.xtext.builder'
			apply plugin: 'maven-publish'

			group = 'org.example'
			version = '1.0'

			«testLanguages»

			«publish('java')»
		'''
		base.createFile('src/main/java/Customer.dmodel', '''
			package shop {
				entity Customer {
				}
			}
		''')
		library.buildFile << '''
			dependencies {
				xtextModels project('«base.path»')
			}
		'''
		consumer.createFile('src/main/resources/CustomerStatus.statemachine', '''
			statemachine shop.CustomerStatus for shop.Customer

			state new
			end
		''')
		build(base.path + ':publish', library.path + ':publish')

		build(consumer.path + ':generateXtext')

		consumer.file('build/statemachine/main/shop/CustomerStatus.java').shouldExist
	}

	@Test
	def void aProjectThatIsNoJavaLibraryCanPublishItsModels() {
		library.buildFile = '''
			apply plugin: 'org.xtext.builder'
			apply plugin: 'maven-publish'

			group = 'org.example'
			version = '1.0'

			«testLanguages»

			xtext.sourceSets {
				main {
					sources.srcDir 'src/main/java'
				}
			}

			«publish('xtext')»
		'''
		build(library.path + ':publish')

		build(consumer.path + ':generateXtext')

		consumer.file('build/statemachine/main/shop/OrderStatus.java').shouldExist
	}

	@Test
	def void theModelsCanBeAddedToTheComponentOfAnotherPlugin() {
		library.buildFile = '''
			import javax.inject.Inject
			import org.gradle.api.component.SoftwareComponentFactory

			class HeroLibraryPlugin implements Plugin<Project> {
				final SoftwareComponentFactory components

				@Inject
				HeroLibraryPlugin(SoftwareComponentFactory components) {
					this.components = components
				}

				void apply(Project project) {
					project.components.add(components.adhoc('heroLibrary'))
				}
			}

			apply plugin: HeroLibraryPlugin
			apply plugin: 'org.xtext.builder'
			apply plugin: 'maven-publish'

			group = 'org.example'
			version = '1.0'

			«testLanguages»

			xtext.sourceSets {
				main {
					sources.srcDir 'src/main/java'
				}
			}

			components.heroLibrary.addVariantsFromConfiguration(configurations.xtextModelElements) {}

			«publish('heroLibrary')»
		'''
		build(library.path + ':publish')

		build(consumer.path + ':generateXtext')

		consumer.file('build/statemachine/main/shop/OrderStatus.java').shouldExist
	}

	@Test
	def void theModelsCanBePublishedAndReferredToInKotlin() {
		library.buildFile.delete
		library.file('build.gradle.kts').content = '''
			plugins {
				id("org.xtext.builder")
				`maven-publish`
			}

			group = "org.example"
			version = "1.0"

			«kotlinTestLanguages»

			xtext {
				sourceSets {
					create("main") {
						sources.srcDir("src/main/java")
					}
				}
			}

			publishing {
				publications {
					create<MavenPublication>("library") {
						from(components["xtext"])
					}
				}
				repositories {
					maven {
						url = uri(layout.projectDirectory.dir("../repository"))
					}
				}
			}
		'''
		consumer.buildFile.delete
		consumer.file('build.gradle.kts').content = '''
			plugins {
				java
				id("org.xtext.builder")
			}

			repositories {
				maven {
					url = uri(layout.projectDirectory.dir("../repository"))
				}
				mavenCentral()
			}

			«kotlinTestLanguages»

			dependencies {
				xtextModels("org.example:library:1.0")
			}
		'''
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
