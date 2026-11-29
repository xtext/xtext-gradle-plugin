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
	def void aClassIsReadFromTheFirstEntryOfTheClasspathThatHasIt() {
		val otherUpStreamProject = rootProject.createSubProject("otherUpStream")
		otherUpStreamProject.buildFile = xtendPluginSnippet
		upStreamProject.createFile("src/main/java/Helper.java", '''
			public class Helper {
				public static String fromUpStream() {
					return "";
				}
			}
		''')
		otherUpStreamProject.createFile("src/main/java/Helper.java", '''
			public class Helper {
				public static String fromOtherUpStream() {
					return "";
				}
			}
		''')
		val uses = downStreamProject.createFile("src/main/java/Uses.xtend", '''
			class Uses {
				def use() {
					Helper.fromUpStream
				}
			}
		''')
		downStreamProject.buildFile << '''
			dependencies {
				«implementationScope» project('«otherUpStreamProject.path»')
			}
		'''
		build(downStreamProject.path + ":compileJava")

		downStreamProject.buildFile = '''
			«xtendPluginSnippet»

			dependencies {
				«implementationScope» project('«otherUpStreamProject.path»')
				«implementationScope» project('«upStreamProject.path»')
			}
		'''
		uses.content = uses.contentAsString.replace("fromUpStream", "fromOtherUpStream")
		build(downStreamProject.path + ":compileJava")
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
		runActiveAnnotationsFromUpStreamProject
		downStreamProject.file("src/main/java/Foo.xtend") << '''
			@ReadingAnnotation class Foo {}
		'''
		downStreamProject.file("src/main/resources/Foo.txt") << '''
			FOO!
		'''
		build('build')
	}

	@Test
	def void activeAnnotationsOnlyRunFromTheAnnotationProcessorPath() {
		createAddingAnnotation("first")
		downStreamProject.file("src/main/java/Foo.xtend") << '''
			@Adding class Foo {}
		'''

		val result = buildAndFail('build')

		assertTrue(result.output.contains("AddingProcessor is on the classpath, but not on the annotation processor path."))
	}

	@Test
	def void aChangeToAnActiveAnnotationRegeneratesTheCodeThatUsesIt() {
		createAddingAnnotation("first")
		runActiveAnnotationsFromUpStreamProject
		downStreamProject.file("src/main/java/Foo.xtend") << '''
			@Adding class Foo {}
		'''
		build('build')
		val generated = downStreamProject.file("build/xtend/main/Foo.java")
		assertTrue(generated.contentAsString.contains("first()"))

		createAddingAnnotation("second")
		build('build')

		assertTrue(generated.contentAsString.contains("second()"))
		assertFalse(generated.contentAsString.contains("first()"))
	}

	private def void createAddingAnnotation(String methodName) {
		upStreamProject.file("src/main/java/Adding.xtend").content = '''
			import org.eclipse.xtend.lib.macro.*
			@Active(AddingProcessor)
			annotation Adding {}
		'''
		upStreamProject.file("src/main/java/AddingProcessor.xtend").content = '''
			import org.eclipse.xtend.lib.macro.*
			import org.eclipse.xtend.lib.macro.declaration.*
			class AddingProcessor extends AbstractClassProcessor {
				override doTransform(MutableClassDeclaration annotatedClass, extension TransformationContext context) {
					annotatedClass.addMethod('«methodName»') [
						body = ['']
					]
				}
			}
		'''
	}

	private def void runActiveAnnotationsFromUpStreamProject() {
		downStreamProject.buildFile << '''

			dependencies {
				annotationProcessor project('«upStreamProject.path»')
			}
		'''
	}

}