package org.xtext.gradle.test

import java.io.File
import org.gradle.testkit.runner.BuildResult
import org.gradle.testkit.runner.BuildTask
import org.junit.Before
import org.junit.Rule
import org.xtext.gradle.internal.MinimumVersions
import org.xtext.gradle.test.GradleBuildTester.ProjectUnderTest

abstract class AbstractIntegrationTest {

	@Rule public extension GradleBuildTester tester = new GradleBuildTester
	protected extension ProjectUnderTest rootProject

	final static String XTEXT_VERSION = System.getProperty("xtext.version", MinimumVersions.XTEXT)
	final static String TEST_LANGUAGES = System.getProperty("test.languages")

	@Before
	def void setup() {
		rootProject = tester.rootProject
		createFile('settings.gradle', '''
			dependencyResolutionManagement {
				«repositories»
			}
		''')
		buildFile = '''
			plugins {
				id 'org.xtext.builder' apply false
			}
		'''
		createFile('gradle.properties', 'org.gradle.jvmargs=-XX:MaxMetaspaceSize=512m')
	}

	protected def CharSequence getRepositories() '''
		repositories {
			mavenCentral()
		}
	'''

	/**
	 * Adds the languages of the xtext-gradle-test-languages project. An entity of the domain model language can use
	 * a state machine as the type of a feature. A state machine names the entity whose state it tracks.
	 */
	protected def CharSequence getTestLanguages() '''
		dependencies {
			xtextLanguages files(«TEST_LANGUAGES.split(File.pathSeparator).map["'" + replace("\\", "/") + "'"].join(", ")»)
		}

		xtext {
			version = '«xtextVersion»'
			languages {
				dmodel {
					setup = 'org.example.domainmodel.DomainmodelStandaloneSetup'
					generator.outlet.producesJava = true
				}
				statemachine {
					setup = 'org.example.statemachine.StatemachineStandaloneSetup'
					generator.outlet.producesJava = true
				}
			}
		}
	'''

	/**
	 * The languages of {@link #getTestLanguages()} for a build script in the Kotlin DSL.
	 */
	protected def CharSequence getKotlinTestLanguages() '''
		dependencies {
			xtextLanguages(files(«TEST_LANGUAGES.split(File.pathSeparator).map['"' + replace("\\", "/") + '"'].join(", ")»))
		}

		xtext {
			version = "«xtextVersion»"
			languages {
				create("dmodel") {
					setup = "org.example.domainmodel.DomainmodelStandaloneSetup"
					generator.outlet.producesJava = true
				}
				create("statemachine") {
					setup = "org.example.statemachine.StatemachineStandaloneSetup"
					generator.outlet.producesJava = true
				}
			}
		}
	'''

	/**
	 * A build script for a project without Java that uses the test languages for the models in src/main/models.
	 */
	protected def CharSequence getPlainLanguageBuildScript() '''
		apply plugin: 'org.xtext.builder'

		«testLanguages»

		xtext.sourceSets {
			main {
				sources.srcDir 'src/main/models'
			}
		}
	'''

	/**
	 * A model with an entity without features in the package shop.
	 */
	protected def CharSequence entity(String name) '''
		package shop {
			entity «name» {
			}
		}
	'''

	/**
	 * A model with a state machine in the package shop. It tracks an entity of that package and has a single state.
	 */
	protected def CharSequence statemachine(String name, String entity) '''
		statemachine shop.«name» for shop.«entity»

		state open
		end
	'''

	/**
	 * A task that prints a line "label: value" for each label and provider. The providers are Groovy expressions.
	 */
	@SafeVarargs
	protected static def CharSequence printValuesTask(String name, Pair<String, String>... labeledProviders) '''
		tasks.register('«name»') {
			def values = [«FOR provider : labeledProviders SEPARATOR ', '»'«provider.key»': «provider.value»«ENDFOR»]
			doLast {
				values.each { label, value -> println "${label}: ${value.get()}" }
			}
		}
	'''

	/**
	 * A task that prints a line "label: name" for each of some files. The files are a Groovy expression. They are the
	 * inputs of the task, so the tasks that create them run first.
	 */
	protected def CharSequence printFileNamesTask(String name, Pair<String, String> labeledFiles) '''
		tasks.register('«name»') {
			def printedFiles = «labeledFiles.value»
			inputs.files(printedFiles)
			doLast {
				printedFiles.each { println "«labeledFiles.key»: ${it.name}" }
			}
		}
	'''

	def BuildTask getXtextTask(BuildResult buildResult) {
		buildResult.getXtextTask(rootProject)
	}

	def BuildTask getXtextTask(BuildResult buildResult, ProjectUnderTest project) {
		val taskName = '''«project.path»:generateXtext'''
		return buildResult.task(taskName)
	}

	def OutputSnapshot snapshot(File baseDir) {
		new OutputSnapshot(baseDir)
	}

	def DebugInfo debugInfo(File classFile) {
		classFile.shouldExist
		new DebugInfo(classFile)
	}

	/**
	 * Lets the builds of a test share a local build cache. It stays where it is when the build is relocated.
	 * The builds have to run with --build-cache.
	 */
	def void useLocalBuildCache() {
		file('settings.gradle') << '''

			buildCache {
				local {
					directory = new File(rootDir, '../build-cache')
				}
			}
		'''
	}

	/**
	 * Gradle starts another daemon for builds with other JVM arguments.
	 */
	def void inAnotherDaemon(()=>void work) {
		val properties = file('gradle.properties')
		val original = properties.contentAsString
		properties.content = original + ' -Xmx600m'
		try {
			work.apply
		} finally {
			properties.content = original
		}
	}

	def String getXtextVersion() {
		XTEXT_VERSION
	}

	def String getGradleVersion() {
		GradleBuildTester.GRADLE_VERSION
	}

	def String getImplementationScope() {
		'implementation'
	}

}
