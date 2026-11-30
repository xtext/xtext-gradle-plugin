package org.xtext.gradle.test

import org.gradle.testkit.runner.TaskOutcome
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
	def void anUpStreamChangeOnlyGeneratesTheDownStreamCodeThatRefersToTheChangedClasses() {
		val upStream = upStreamProject.createFile("src/main/java/A.xtend", '''class A {}''')
		upStreamProject.createFile("src/main/java/Other.xtend", '''class Other {}''')
		downStreamProject.createFile("src/main/java/B.xtend", '''class B extends A {}''')
		downStreamProject.createFile("src/main/java/C.xtend", '''class C extends Other {}''')
		downStreamProject.createFile("src/main/java/D.xtend", '''class D {}''')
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
	def void aChangeToAMethodBodyUpStreamGeneratesNothingDownStream() {
		val upStream = upStreamProject.createFile("src/main/java/A.xtend", '''class A { def String foo() { "foo" } }''')
		downStreamProject.createFile("src/main/java/B.xtend", '''class B { def bar() { new A().foo } }''')
		build("build")
		val snapshot = snapshot(downStreamProject.projectDir)

		upStream.content = '''class A { def String foo() { "changed" } }'''
		build("build")

		snapshot.assertChangedClasses()
	}

	@Test
	def void aChangeToTheOrderOfUpStreamConstructorsGeneratesTheDownStreamSubClassAgain() {
		val base = upStreamProject.createFile("src/main/java/Base.xtend", '''
			class Base {
				new(String name) {}
				new(int id) {}
			}
		''')
		downStreamProject.createFile("src/main/java/Sub.xtend", '''
			import org.eclipse.xtend.lib.annotations.FinalFieldsConstructor

			@FinalFieldsConstructor
			class Sub extends Base {
				val int x
			}
		''')
		build("build")

		base.content = '''
			class Base {
				new(int id) {}
				new(String name) {}
			}
		'''
		build("build")

		assertTrue(downStreamProject.file("build/xtend/main/Sub.java").contentAsString.contains("public Sub(final int arg0, final int x)"))
	}

	@Test
	def void aChangeToAnUpStreamSuperClassGeneratesTheDownStreamCodeThatUsesItsSubClasses() {
		val base = upStreamProject.createFile("src/main/java/Base.xtend", '''class Base { def String foo() { "" } }''')
		upStreamProject.createFile("src/main/java/Sub.xtend", '''class Sub extends Base {}''')
		downStreamProject.createFile("src/main/java/C.xtend", '''class C { def bar() { new Sub().foo } }''')
		downStreamProject.createFile("src/main/java/D.xtend", '''class D { def baz() { new C().bar } }''')
		downStreamProject.createFile("src/main/java/E.xtend", '''class E {}''')
		build("build")
		val snapshot = snapshot(downStreamProject.projectDir)

		base.content = '''class Base { def int foo() { 0 } }'''
		build("build")

		snapshot.assertChangedClasses("C", "D")
		assertTrue(downStreamProject.file("build/xtend/main/C.java").contentAsString.contains("public int bar()"))
		assertTrue(downStreamProject.file("build/xtend/main/D.java").contentAsString.contains("public int baz()"))
	}

	@Test
	def void anUpStreamClassThatIsRemovedBreaksTheDownStreamCodeThatRefersToIt() {
		val upStream = upStreamProject.createFile("src/main/java/A.xtend", '''class A {}''')
		downStreamProject.createFile("src/main/java/B.xtend", '''class B extends A {}''')
		downStreamProject.createFile("src/main/java/C.xtend", '''class C {}''')
		build("build")

		upStream.delete
		val result = buildAndFail("build")

		assertTrue(result.output.contains("A cannot be resolved to a type"))

		upStreamProject.createFile("src/main/java/A.xtend", '''class A {}''')
		build("build")
		downStreamProject.file("build/xtend/main/B.java").shouldExist
	}

	@Test
	def void anUpStreamChangeAfterTheCodeWasTakenFromTheCacheOnlyGeneratesWhatIsAffected() {
		useLocalBuildCache
		upStreamProject.createFile("src/main/java/A.xtend", '''class A {}''')
		upStreamProject.createFile("src/main/java/Other.xtend", '''class Other {}''')
		downStreamProject.createFile("src/main/java/B.xtend", '''class B extends A {}''')
		downStreamProject.createFile("src/main/java/C.xtend", '''class C extends Other {}''')
		build("build", "--build-cache")
		relocate
		build("build", "--build-cache").getXtextTask(downStreamProject).shouldBe(TaskOutcome.FROM_CACHE)
		val snapshot = snapshot(downStreamProject.projectDir)

		upStreamProject.file("src/main/java/A.xtend").content = '''
			class A implements Cloneable {}
		'''
		build("build", "--build-cache")

		snapshot.assertChangedClasses("B")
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