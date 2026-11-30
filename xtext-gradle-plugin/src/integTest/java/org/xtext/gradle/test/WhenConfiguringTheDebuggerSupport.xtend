package org.xtext.gradle.test

import java.io.File
import java.util.List
import org.junit.Test
import org.objectweb.asm.ClassReader
import org.objectweb.asm.ClassVisitor
import org.objectweb.asm.Label
import org.objectweb.asm.MethodVisitor
import org.objectweb.asm.Opcodes
import org.xtext.gradle.SourceInstaller

import static org.junit.Assert.*

class WhenConfiguringTheDebuggerSupport extends AbstractIntegrationTest {

	@Test
	def void sourcesCanBeInstalledAsSmap() {
		use(SourceInstaller.SMAP)

		build("build")

		assertEquals("HelloWorld.java", debugInfo.sourceFile)
		assertTrue(debugInfo.sourceMap.contains("SMAP"))
		assertTrue(debugInfo.sourceMap.contains("HelloWorld.xtend"))
	}

	@Test
	def void sourcesCanBeInstalledAsPrimary() {
		use(SourceInstaller.PRIMARY)

		build("build")

		assertEquals("HelloWorld.xtend", debugInfo.sourceFile)
	}

	@Test
	def void sourcesAreInstalledAsSmapByDefault() {
		use(null)

		build("build")

		assertEquals("HelloWorld.java", debugInfo.sourceFile)
		assertTrue(debugInfo.sourceMap.contains("SMAP"))
	}

	@Test
	def void theSourceInstallerCanBeChanged() {
		use(SourceInstaller.SMAP)
		build("build")

		buildFile.content = buildFile.contentAsString.replace("SourceInstaller.SMAP", "SourceInstaller.PRIMARY")
		build("build")
		assertEquals("HelloWorld.xtend", debugInfo.sourceFile)

		buildFile.content = buildFile.contentAsString.replace("SourceInstaller.PRIMARY", "SourceInstaller.SMAP")
		build("build")
		assertEquals("HelloWorld.java", debugInfo.sourceFile)
		assertTrue(debugInfo.sourceMap.contains("SMAP"))
	}

	@Test
	def void aSourceMapFollowsLinesThatMovedWhenTheCompilerRunsAgain() {
		use(SourceInstaller.SMAP)
		build("build")
		val sourceMap = debugInfo.sourceMap

		moveAllLinesDown
		createFile("src/main/java/Other.java", "public class Other {}")
		build("build")

		assertNotEquals(sourceMap, debugInfo.sourceMap)
		assertTrue(debugInfo.sourceMap.contains("HelloWorld.xtend"))
	}

	@Test
	def void theCompilerDoesNotRunWhenOnlyLinesMove() {
		use(SourceInstaller.SMAP)
		build("build")

		moveAllLinesDown
		val result = build("build")

		result.xtextTask.shouldNotBeUpToDate
		result.task(":compileJava").shouldBeUpToDate
	}

	@Test
	def void aSourceMapIsKeptWhenOtherClassesAreCompiled() {
		use(SourceInstaller.SMAP)
		build("build")
		val sourceMap = debugInfo.sourceMap

		createFile("src/main/java/Other.java", "public class Other {}")
		build("build")

		assertEquals(sourceMap, debugInfo.sourceMap)
	}

	@Test
	def void aPrimarySourceIsKeptWhenOtherClassesAreCompiled() {
		use(SourceInstaller.PRIMARY)
		build("build")
		val lineNumbers = debugInfo.lineNumbers

		createFile("src/main/java/Other.java", "public class Other {}")
		build("build")

		assertEquals("HelloWorld.xtend", debugInfo.sourceFile)
		assertFalse(lineNumbers.empty)
		assertEquals(lineNumbers, debugInfo.lineNumbers)
	}

	@Test
	def void onlyChangedClassesAreCompiledAgainWhenASourceMapIsUsed() {
		use(SourceInstaller.SMAP)

		assertOnlyChangedClassesAreCompiledAgain

		assertTrue(debugInfo.sourceMap.contains("HelloWorld.xtend"))
	}

	@Test
	def void onlyChangedClassesAreCompiledAgainWhenAPrimarySourceIsUsed() {
		use(SourceInstaller.PRIMARY)

		assertOnlyChangedClassesAreCompiledAgain

		assertEquals("HelloWorld.xtend", debugInfo.sourceFile)
	}

	private def void assertOnlyChangedClassesAreCompiledAgain() {
		createFile("src/main/java/Unchanged.xtend", "class Unchanged {}")
		build("build")

		helloWorld.content = helloWorld.contentAsString.replace('"Hello"', '"Hello again"')
		val result = build("build", "--info")

		assertFalse(result.output.contains("Full recompilation is required"))
		assertTrue(result.output.contains("Incremental compilation of"))
	}

	@Test
	def void debugInformationIsInstalledAgainWhenAllClassesAreCompiledAgain() {
		use(SourceInstaller.SMAP)
		build("build")

		buildFile << '''
			compileJava.options.compilerArgs << '-parameters'
		'''
		val result = build("build")

		result.xtextTask.shouldBeUpToDate
		assertTrue(debugInfo.sourceMap.contains("HelloWorld.xtend"))
	}

	@Test
	def void sourceMapsAreInstalledIntoClassesInPackagesAndIntoNestedClasses() {
		use(SourceInstaller.SMAP)
		createClassesInAPackage

		build("testClasses")

		assertTrue(debugInfo("main/org/example/Outer.class").sourceMap.contains("Outer.xtend"))
		assertTrue(debugInfo("main/org/example/Outer$Inner.class").sourceMap.contains("Outer.xtend"))
		assertTrue(debugInfo("test/org/example/OuterTest.class").sourceMap.contains("OuterTest.xtend"))
	}

	@Test
	def void primarySourcesAreInstalledIntoClassesInPackagesAndIntoNestedClasses() {
		use(SourceInstaller.PRIMARY)
		createClassesInAPackage

		build("testClasses")

		assertEquals("Outer.xtend", debugInfo("main/org/example/Outer.class").sourceFile)
		assertEquals("Outer.xtend", debugInfo("main/org/example/Outer$Inner.class").sourceFile)
		assertEquals("OuterTest.xtend", debugInfo("test/org/example/OuterTest.class").sourceFile)
	}

	@Test
	def void debugInformationIsInstalledWhenTheCompilerRunsInAnotherGradleInvocation() {
		use(SourceInstaller.SMAP)
		createClassesInAPackage

		build("generateXtext")
		build("compileJava")

		assertTrue(debugInfo("main/org/example/Outer.class").sourceMap.contains("Outer.xtend"))
	}

	private def void createClassesInAPackage() {
		createFile("src/main/java/org/example/Outer.xtend", '''
			package org.example

			class Outer {
				static class Inner {
					def String greet() {
						"Hello"
					}
				}
			}
		''')
		createFile("src/test/java/org/example/OuterTest.xtend", '''
			package org.example

			class OuterTest {
				def String greet() {
					new Outer.Inner().greet
				}
			}
		''')
	}

	private def void use(SourceInstaller sourceInstaller) {
		buildFile << '''
			apply plugin: 'java'
			apply plugin: 'org.xtext.builder'

			dependencies {
				«implementationScope» 'org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»'
				xtextLanguages 'org.eclipse.xtext:org.eclipse.xtend.core:«xtextVersion»'
			}

			xtext {
				version = '«xtextVersion»'
				languages {
					xtend {
						setup = 'org.eclipse.xtend.core.XtendStandaloneSetup'
						generator {
							outlet {
								producesJava = true
							}
						}
						«IF sourceInstaller !== null»
						debugger {
							sourceInstaller = org.xtext.gradle.SourceInstaller.«sourceInstaller.name»
						}
						«ENDIF»
					}
				}
			}
		'''
		helloWorld.content = '''
			class HelloWorld {
				static def void main(String... args) {
					println("Hello")
				}
			}
		'''
	}

	private def void moveAllLinesDown() {
		helloWorld.content = "\n\n" + helloWorld.contentAsString
	}

	private def File getHelloWorld() {
		file("src/main/java/HelloWorld.xtend")
	}

	private def getDebugInfo() {
		debugInfo("main/HelloWorld.class")
	}

	private def debugInfo(String path) {
		val classFile = file("build/classes/java/" + path)
		classFile.shouldExist
		val debugInfo = new DebugInfo
		new ClassReader(classFile.content).accept(debugInfo, 0)
		debugInfo
	}

	private static class DebugInfo extends ClassVisitor {
		public String sourceFile
		public String sourceMap
		public val List<Integer> lineNumbers = newArrayList

		new() {
			super(Opcodes.ASM9)
		}

		override visitSource(String sourceFile, String sourceMap) {
			this.sourceFile = sourceFile
			this.sourceMap = sourceMap
		}

		override visitMethod(int access, String name, String descriptor, String signature, String[] exceptions) {
			new MethodVisitor(Opcodes.ASM9) {
				override visitLineNumber(int line, Label start) {
					lineNumbers += line
				}
			}
		}
	}
}
