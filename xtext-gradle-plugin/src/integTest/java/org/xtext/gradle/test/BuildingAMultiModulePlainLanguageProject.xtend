package org.xtext.gradle.test

import org.junit.Test
import org.xtext.gradle.test.GradleBuildTester.ProjectUnderTest

import static org.junit.Assert.*

//TODO use a different language than Xtend
class BuildingAMultiModulePlainLanguageProject extends AbstractIntegrationTest {

	ProjectUnderTest upStreamProject
	ProjectUnderTest downStreamProject

	override setup() {
		super.setup
		upStreamProject = createSubProject("upStream")
		downStreamProject = createSubProject("downStream")
		upStreamProject.buildFile = plainLanguageProject
		downStreamProject.buildFile = '''
			«plainLanguageProject»

			dependencies {
				compile project('«upStreamProject.path»')
			}
		'''
	}

	private def getPlainLanguageProject() '''
		apply plugin: 'org.xtext.builder'

		configurations.create('compile')

		dependencies {
			compile 'org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»'
			xtextLanguages 'org.eclipse.xtext:org.eclipse.xtend.core:«xtextVersion»'
		}

		xtext {
			version = '«xtextVersion»'
			languages {
				xtend {
					setup = 'org.eclipse.xtend.core.XtendStandaloneSetup'
				}
			}
			sourceSets {
				main {
					sources.srcDir 'src/main/java'
				}
			}
		}

		generateXtext.classpath .from(configurations.compile)

		task jar(type:Jar) {
			from(xtext.sourceSets.main.sources)
		}

		artifacts {
			'default' jar
		}
	'''

	@Test
	def void upStreamModelsCanBeReferenced() {
		upStreamProject.createFile("src/main/java/A.xtend", '''class A {}''')
		downStreamProject.createFile("src/main/java/B.xtend", '''class B extends A {}''')
		build("generateXtext")
	}

	@Test
	def void aLanguageFromAnotherProjectIsUsedAsAJar() {
		val languageProject = createSubProject("language")
		languageProject.buildFile = '''
			apply plugin: 'java-library'

			dependencies {
				api 'org.eclipse.xtext:org.eclipse.xtend.core:«xtextVersion»'
			}
		'''
		upStreamProject.buildFile << '''
			dependencies {
				xtextLanguages project('«languageProject.path»')
			}

			tasks.register('printXtextClasspath') {
				def xtextClasspath = generateXtext.xtextClasspath
				inputs.files(xtextClasspath)
				doLast {
					xtextClasspath.each { println "on the Xtext classpath: ${it.name}" }
				}
			}
		'''

		val result = build('''«upStreamProject.path»:printXtextClasspath''')

		assertTrue(result.output.contains("on the Xtext classpath: language.jar"))
	}

	@Test
	def void generatorOnlyRunsForLocalModels() {
		upStreamProject.createFile("src/main/java/A.xtend", '''class A {}''')
		downStreamProject.createFile("src/main/java/B.xtend", '''class B extends A {}''')
		build("generateXtext")
		val outputs = downStreamProject.file("build/xtend/main").listFiles
		assertTrue(!outputs.exists[name.equals("A.java")])
	}

	@Test
	def void upStreamChangesArePickedUpDownStream() {
		val upStream = upStreamProject.createFile("src/main/java/A.xtend", '''class A {}''')
		downStreamProject.createFile("src/main/java/B.xtend", '''class B extends A {}''')
		build("generateXtext")
		val snapshot = snapshot(downStreamProject.projectDir)

		upStream.content = '''
			class A implements Cloneable {}
		'''
		build("generateXtext", "-i")
		snapshot.assertChangedClasses("B")
	}
}