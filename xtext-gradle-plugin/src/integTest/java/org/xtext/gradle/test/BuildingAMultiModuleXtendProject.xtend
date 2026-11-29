package org.xtext.gradle.test

import org.junit.Test
import org.xtext.gradle.test.GradleBuildTester.ProjectUnderTest

import static org.junit.Assert.*

class BuildingAMultiModuleXtendProject extends AbstractXtendIntegrationTest {

	ProjectUnderTest upStreamProject
	ProjectUnderTest downStreamProject

	override protected applyXtendPlugin() {
		upStreamProject = rootProject.createSubProject("upStream")
		downStreamProject = rootProject.createSubProject("downStream")
		upStreamProject.buildFile = xtendPluginSnippet
		downStreamProject.buildFile = '''
			«xtendPluginSnippet»

			dependencies {
				«implementationScope» project('«upStreamProject.path»')
			}
		'''
	}

	@Test
	def void upStreamClassesCanBeReferenced() {
		upStreamProject.createFile("src/main/java/A.xtend", '''class A {}''')
		downStreamProject.createFile("src/main/java/B.xtend", '''class B extends A {}''')
		build("build")
	}


	@Test
	def void theModelsOfUpStreamProjectsAreNotBuiltWhenNoLanguageUsesThem() {
		upStreamProject.createFile("src/main/java/A.xtend", '''class A {}''')
		downStreamProject.createFile("src/main/java/B.xtend", '''class B extends A {}''')

		val result = build("build")

		assertNull(result.task(upStreamProject.path + ":xtextModelsJar"))
	}

	@Test
	def void downStreamProjectsAreNotRebuiltWhenUpStreamClassesStayTheSame() {
		val upStreamFile = upStreamProject.createFile("src/main/java/A.xtend", '''class A {}''')
		downStreamProject.createFile("src/main/java/B.xtend", '''class B extends A {}''')
		build("build")

		upStreamFile.content = '''
			class A
			{}
		'''
		val secondResult = build("build")
		secondResult.getXtextTask(downStreamProject).shouldBeUpToDate
	}

	@Test
	def void upStreamChangesArePickedUpDownStream() {
		val upStream = upStreamProject.createFile("src/main/java/A.xtend", '''class A {}''')
		downStreamProject.createFile("src/main/java/B.xtend", '''class B extends A {}''')
		build("build")
		val snapshot = snapshot(downStreamProject.projectDir)

		upStream.content = '''
			class A implements Cloneable {}
		'''
		val result = build("build")
		snapshot.assertChangedClasses("B")
		assertTrue(result.output.contains("Reusing configuration cache."))
	}

	@Test
	def void activeAnnotationsCanReadResourcesByDefault() {
		upStreamProject.file("src/main/java/ReadingAnnotation.xtend") << '''
			import org.eclipse.xtend.lib.macro.*
			@Active(ReadingProcessor)
			annotation ReadingAnnotation {}
		'''
		upStreamProject.file("src/main/java/ReadingProcessor.xtend") << '''
			import org.eclipse.xtend.lib.macro.*
			import org.eclipse.xtend.lib.macro.declaration.*
			class ReadingProcessor extends AbstractClassProcessor {
				override doValidate(ClassDeclaration annotatedClass, @Extension ValidationContext context) {
					val exists = context.getProjectSourceFolders(annotatedClass.compilationUnit.filePath).exists [ folder |
						context.exists(folder.append(annotatedClass.simpleName + '.txt'))
					]
					if (!exists) {
						context.addError(annotatedClass, 'No corresponding text file found')
					}
				}
			}
		'''
		downStreamProject.file("src/main/java/Foo.xtend") << '''
			@ReadingAnnotation class Foo {}
		'''
		downStreamProject.file("src/main/resources/Foo.txt") << '''
			FOO!
		'''
		build('build')
	}

}