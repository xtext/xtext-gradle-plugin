package org.xtext.gradle.test

import org.junit.Test
import org.xtext.gradle.test.GradleBuildTester.ProjectUnderTest

import static org.junit.Assert.*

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
				xtextModels project('«upStreamProject.path»')
			}
		'''
	}

	private def getPlainLanguageProject() '''
		apply plugin: 'org.xtext.builder'

		«testLanguages»

		xtext.sourceSets {
			main {
				sources.srcDir 'src/main/models'
			}
		}
	'''

	@Test
	def void upStreamModelsCanBeReferenced() {
		upStreamProject.createFile("src/main/models/A.dmodel", '''entity A {}''')
		downStreamProject.createFile("src/main/models/B.dmodel", '''entity B extends A {}''')
		downStreamProject.createFile("src/main/models/AStatus.statemachine", '''
			statemachine AStatus for A

			state initial
			end
		''')
		build("generateXtext")
	}

	@Test
	def void theModelsOfADependencyOfADependencyCanBeReferenced() {
		val furtherDownStreamProject = createSubProject("furtherDownStream")
		furtherDownStreamProject.buildFile = '''
			«plainLanguageProject»

			dependencies {
				xtextModels project('«downStreamProject.path»')
			}
		'''
		upStreamProject.createFile("src/main/models/A.dmodel", '''entity A {}''')
		furtherDownStreamProject.createFile("src/main/models/C.dmodel", '''entity C extends A {}''')

		build("generateXtext")
	}

	@Test
	def void theDownStreamCodeIsKeptWhenAnUpStreamChangeBreaksIt() {
		val upStream = upStreamProject.createFile("src/main/models/A.dmodel", '''entity A {}''')
		downStreamProject.createFile("src/main/models/B.dmodel", '''entity B extends A {}''')
		build("generateXtext")
		val generated = downStreamProject.file('build/dmodel/main/B.java')
		val original = generated.contentAsString

		upStream.content = '''entity Renamed {}'''
		buildAndFail("generateXtext")

		generated.shouldContain(original)
	}

	@Test
	def void downStreamModelsCannotBeReferencedUpStream() {
		val upStream = upStreamProject.createFile("src/main/models/A.dmodel", '''entity A {}''')
		downStreamProject.createFile("src/main/models/B.dmodel", '''entity B extends A {}''')
		build("generateXtext")

		upStream.content = '''entity A extends B {}'''
		val result = buildAndFail("generateXtext")

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'B'"))
	}

	@Test
	def void modelsOfAProjectThatIsNotADependencyCannotBeReferenced() {
		val unrelatedProject = createSubProject("unrelated")
		unrelatedProject.buildFile = plainLanguageProject
		upStreamProject.createFile("src/main/models/A.dmodel", '''entity A {}''')
		val unrelated = unrelatedProject.createFile("src/main/models/C.dmodel", '''entity C {}''')
		build("generateXtext")

		unrelated.content = '''entity C extends A {}'''
		val result = buildAndFail("generateXtext")

		assertTrue(result.output.contains("Couldn't resolve reference to Entity 'A'"))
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
		upStreamProject.createFile("src/main/models/A.dmodel", '''entity A {}''')
		downStreamProject.createFile("src/main/models/B.dmodel", '''entity B extends A {}''')
		build("generateXtext")
		val outputs = downStreamProject.file("build/dmodel/main").listFiles
		assertTrue(!outputs.exists[name.equals("A.java")])
	}

	@Test
	def void upStreamChangesArePickedUpDownStream() {
		val upStream = upStreamProject.createFile("src/main/models/A.dmodel", '''entity A {}''')
		downStreamProject.createFile("src/main/models/B.dmodel", '''entity B extends A {}''')
		build("generateXtext")
		val snapshot = snapshot(downStreamProject.projectDir)

		upStream.content = '''
			entity A {
				self: A
			}
		'''
		build("generateXtext", "-i")
		snapshot.assertChangedClasses("B")
	}
}