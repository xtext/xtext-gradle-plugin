package org.xtext.gradle.test

import java.util.zip.ZipFile
import org.gradle.testkit.runner.TaskOutcome
import org.junit.Test

import static org.junit.Assert.*

class BuildingASimpleXtendProject extends AbstractXtendIntegrationTest {

	@Test
	def theGeneratorShouldRunOnValidInput() {
		file('src/main/java/HelloWorld.xtend').content = '''
			class HelloWorld {}
		'''

		build("build")

		file('build/xtend/main/HelloWorld.java').shouldExist
		file('build/xtend/main/.HelloWorld.java._trace').shouldExist
	}

	@Test
	def theGeneratorShouldNotRunWhenAllFilesAreUpToDate() {
		file('src/main/java/HelloWorld.xtend').content = '''
			class HelloWorld {}
		'''

		build("build")
		val secondResult = build("build")
		secondResult.xtextTask.shouldBeUpToDate
	}

	@Test
	def theGeneratorShouldOnlyRunForAffectedFiles() {
		val upStream = createFile('src/main/java/UpStream.xtend', '''
			class UpStream {}
		''')
		createFile('src/main/java/DownStream.xtend', '''
			class DownStream {
				UpStream upStream
			}
		''')
		createFile('src/main/java/Unrelated.xtend', '''
			class Unrelated {}
		''')

		build("build")
		val snapshot = snapshot(projectDir)

		upStream.content = '''
			class UpStream {
				def void foo() {}
			}
		'''
		build("build")

		snapshot.assertChangedClasses("UpStream", "DownStream")
	}
	
	@Test
	def void aChangeReachesTheSourcesThatInferTypesFromTheSourcesItAffects() {
		val base = createFile('src/main/java/Base.xtend', '''
			class Base {
				def String foo() { "" }
			}
		''')
		createFile('src/main/java/Caller.xtend', '''
			class Caller {
				def bar() { new Base().foo }
			}
		''')
		createFile('src/main/java/CallerOfCaller.xtend', '''
			class CallerOfCaller {
				def baz() { new Caller().bar }
			}
		''')
		createFile('src/main/java/Unrelated.xtend', '''
			class Unrelated {}
		''')
		build("build")
		val snapshot = snapshot(projectDir)

		base.content = '''
			class Base {
				def int foo() { 0 }
			}
		'''
		build("build")

		snapshot.assertChangedClasses("Base", "Caller", "CallerOfCaller")
		assertTrue(file('build/xtend/main/CallerOfCaller.java').contentAsString.contains("public int baz()"))
	}

	@Test
	def generatorHandlesDeletionOfClasspathFolders() {
		createFile('src/main/java/UpStream.xtend', '''
			class UpStream {}
		''')
		createFile('src/test/java/DownStream.xtend', '''
			class DownStream{
			}
		''')
		build("testClasses")
		val snapshot = snapshot(projectDir)

		//remove the main sources from the test classpath
		buildFile << "sourceSets.test.compileClasspath = configurations.testCompileClasspath"
		val result = build("testClasses")

		result.task(":generateTestXtext").shouldBe(TaskOutcome.SUCCESS)
		snapshot.assertChangedClasses()
	}
	

	@Test
	def void filesCanBeMovedToAnotherSourceFolder() {
		buildFile << '''
			sourceSets.main.xtend.sources.srcDir 'src/main/xtend'
		'''
		val upStream = createFile('src/main/java/UpStream.xtend', '''class UpStream {}''')
		val downStream = createFile('src/main/java/DownStream.xtend', '''class DownStream extends UpStream {}''')
		build("build")

		upStream.delete
		createFile('src/main/xtend/UpStream.xtend', '''class UpStream {}''')
		build("build").xtextTask.shouldBeUpToDate

		downStream.content = '''
			class DownStream extends UpStream {
				def void foo() {}
			}
		'''
		build("build")

		file('build/xtend/main/UpStream.java').shouldExist
	}

	@Test
	def affectedResourcesAreDetectedAcrossXtendAndJava() {
		val upStream = createFile('src/main/java/A.xtend', '''
			class A {}
		''')
		createFile('src/main/java/B.java', '''
			public class B extends A {
			}
		''')
		createFile('src/main/java/C.xtend', '''
			class C extends B {}
		''')

		build("build")
		val snapshot = snapshot(projectDir)

		upStream.content = '''
			class A {
				def void foo() {}
			}
		'''
		build("build")

		snapshot.assertChangedClasses("A", "C")
	}

	@Test
	def void builtInActiveAnnotationsWork() {
		file('src/main/java/HelloWorld.xtend').content = '''
			import org.eclipse.xtend.lib.annotations.Data

			@Data
			class HelloWorld {
				String greeting
				def test() {
					getGreeting
				}
			}
		'''

		build("generateXtext")
	}

	@Test
	def void shouldCompileAfterErrorIsFixed() {
		val file = createFile('src/main/java/HelloWorld.xtend', '''
			class HelloWorld {

				def void helloWorld() {
					println "This is Groovy syntax"
				}

			}
		''')
		buildAndFail('build')

		file.content = '''
			class HelloWorld {

				def void helloWorld() {
					println("This is Xtend syntax")
				}

			}
		'''
		build('build')
	}

	@Test
	def void classFilesAreGenerated() {
		file('src/main/java/HelloWorld.xtend').content = '''
			class HelloWorld {}
		'''

		build('build')

		file('build/classes/java/main/HelloWorld.class').shouldExist
	}

	@Test
	def void classFilesAdhereToPackageStructure() {
		file('src/main/java/com/example/HelloWorld.xtend').content = '''
			package com.example
			class HelloWorld {}
		'''

		build('build')

		file('build/classes/java/main/com/example/HelloWorld.class').shouldExist
	}

	@Test
	def void theOutputFolderCanBeConfigured() {
		buildFile << '''
			sourceSets.main.xtend.outputDir = file("build/xtend-gen")
		'''
		file('src/main/java/com/example/HelloWorld.xtend').content = '''
			package com.example
			class HelloWorld {}
		'''

		build('build')

		file('build/xtend-gen/com/example/HelloWorld.java').shouldExist
		file('build/classes/java/main/com/example/HelloWorld.class').shouldExist
	}

	@Test
	def void theOutputIsCleanedOnAFullBuild() {
		file('src/main/java/com/example/HelloWorld.xtend').content = '''
			package com.example
			class HelloWorld {}
		'''
		val staleFile = file('build/xtend/main/com/example/Foo.java')
		staleFile.content = '''
			package com.example;
			public class Foo {}
		'''

		build('build')

		staleFile.shouldNotExist
	}

	@Test
	def void theOutputIsCleanedWhenCallingGradleClean() {
		val staleFile = file('build/xtend/main/com/example/Foo.java')
		staleFile.content = '''
			package com.example;
			public class Foo {}
		'''

		build('cleanGenerateXtext')

		staleFile.shouldNotExist
	}

	@Test
	def void theOutputIsCleanedWhenTheLastXtendFileIsRemoved() {
		val source = createHelloWorld
		val generatedFile = file('build/xtend/main/HelloWorld.java')
		build('build')
		generatedFile.shouldExist

		source.delete
		build('build')

		generatedFile.shouldNotExist
	}

	@Test
	def void theIndexerCanHandleNonExistentClasspathEntries() {
		file('src/test/java/com/example/HelloWorld.xtend').content = '''
			package com.example
			class HelloWorld {}
		'''

		build("testClasses")
	}

	@Test
	def void theIndexerCanHandleDirectoryClasspathEntries() {
		file('src/main/java/com/example/Foo.xtend').content = '''
			package com.example
			class Foo {}
		'''
		file('src/test/java/com/example/HelloWorld.xtend').content = '''
			package com.example
			class HelloWorld {}
		'''

		build("testClasses")
	}

	@Test
	def void xtendFilesOnTheModelpathAreNotRead() {
		createFile('src/main/java/A.xtend', 'class A {}')
		createFile('unused/A.xtend', 'class A { def void onlyInTheUnusedFile() {} }')
		createFile('src/test/java/B.xtend', '''
			class B {
				def void test() {
					new A().onlyInTheUnusedFile
				}
			}
		''')
		buildFile << '''
			generateTestXtext.modelpath.from('unused')
		'''

		val result = buildAndFail('generateTestXtext')

		assertTrue(result.output.contains("The method or field onlyInTheUnusedFile is undefined for the type A"))
	}

	@Test
	def void aChangeToAnXtendFileOnTheModelpathRunsNothingAgain() {
		createFile('src/main/java/A.xtend', 'class A {}')
		val unused = createFile('unused/A.xtend', 'class A {}')
		createFile('src/test/java/B.xtend', 'class B extends A {}')
		buildFile << '''
			generateTestXtext.modelpath.from('unused')
		'''
		build('generateTestXtext')

		unused.content = 'class A { def void changed() {} }'
		val result = build('generateTestXtext')

		result.task(':generateTestXtext').shouldBeUpToDate
	}

	@Test
	def void defaultMethodsAreInherited() {
		file('src/main/java/I.java').content = '''
			interface I {
				default void foo() {
				}
			}
		'''
		file('src/main/java/A.xtend').content = '''
			class A implements I {
			}
		'''

		build("generateXtext")
	}

	@Test
	def void aTaskThatReadsTheOutputOfASourceSetRunsTheGeneratorFirst() {
		createHelloWorld
		buildFile << '''
			tasks.register('listGeneratedFiles') {
				def generatedFiles = xtext.sourceSets.main.output.dirs.asFileTree
				inputs.files(generatedFiles)
				doLast {
					generatedFiles.each { println "generated: ${it.name}" }
				}
			}
		'''

		val result = build('listGeneratedFiles')

		assertTrue(result.output.contains('generated: HelloWorld.java'))
	}

	@Test
	def void theFilesOfAnOutletThatProducesResourcesAreResources() {
		createHelloWorld
		buildFile << '''
			xtend.generator.outlet.producesJava = false
			xtend.generator.outlet.producesResources = true
		'''

		build('processResources')
		val secondResult = build('processResources')

		file('build/resources/main/HelloWorld.java').shouldExist
		secondResult.xtextTask.shouldBeUpToDate
	}

	@Test
	def void aTaskThatReadsTheGeneratedSourcesOfAnOutletRunsTheGeneratorFirst() {
		createHelloWorld
		buildFile << '''
			tasks.register('copyGeneratedSources', Copy) {
				from xtext.sourceSets.main.output.generatedSources(xtext.languages.xtend.generator.outlet)
				into layout.buildDirectory.dir('copy')
			}
		'''

		build('copyGeneratedSources')

		file('build/copy/HelloWorld.java').shouldExist
	}

	@Test
	def void aTaskThatReadsTheGeneratedSourcesOfXtendRunsTheGeneratorFirst() {
		createHelloWorld
		buildFile << '''
			tasks.register('copyGeneratedSources', Copy) {
				from sourceSets.main.xtend.generatedSources
				into layout.buildDirectory.dir('copy')
			}
		'''

		build('copyGeneratedSources')

		file('build/copy/HelloWorld.java').shouldExist
	}

	@Test
	def void sourcesAreIncludedInTheSourceJar() {
		file('src/main/java/HelloWorld.xtend') << '''
			class HelloWorld {}
		'''
		buildFile << '''
			task sourceJar(type: Jar) {
				archiveClassifier = 'sources'
				from(sourceSets.main.allSource)
			}
		'''
		build("sourceJar")
		val sourceJar = new ZipFile(file('build/libs/root-sources.jar'))
		try {
			assertNotNull(sourceJar.getEntry('HelloWorld.xtend'))
			assertNotNull(sourceJar.getEntry('HelloWorld.java'))
			assertNull(sourceJar.getEntry('.HelloWorld.java._trace'))
		} finally {
			sourceJar.close
		}
	}

	@Test
	def void theGeneratorRunsBeforeCompilingJava() {
		file('src/main/java/A.java').content = '''
			interface A extends B {
			}
		'''
		file('src/main/java/B.xtend').content = '''
			interface B {
			}
		'''

		build("compileJava")
	}

	@Test
	def void theTasksAreOnlyCreatedWhenTheyAreNeeded() {
		buildFile << '''
			tasks.configureEach {
				println "Created task ${name}"
			}
		'''

		val result = build("help")

		assertTrue(result.output.contains("Created task help"))
		assertFalse(result.output, result.output.contains("Created task generate"))
		assertFalse(result.output, result.output.contains("Created task xtext"))
		assertFalse(result.output, result.output.contains("Created task compile"))
	}

}

