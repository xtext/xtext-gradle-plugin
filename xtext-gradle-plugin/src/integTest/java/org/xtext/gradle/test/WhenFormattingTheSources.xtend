package org.xtext.gradle.test

import java.nio.charset.StandardCharsets
import java.nio.file.Files
import org.gradle.testkit.runner.TaskOutcome
import org.junit.Test

import static org.junit.Assert.*

class WhenFormattingTheSources extends AbstractXtendIntegrationTest {

	@Test
	def void theCheckNamesTheFilesThatNeedFormatting() {
		createFile('src/main/java/Formatted.xtend', '''
			class Formatted {
			}
		''')
		createFile('src/main/java/Unformatted.xtend', '''
			class   Unformatted   {
			}
		''')

		val result = buildAndFail('xtextFormatCheck')

		assertTrue(result.output.contains("These files need formatting. Run the task xtextFormat to format them:"))
		assertTrue(result.output.contains("  src/main/java/Unformatted.xtend"))
		assertFalse(result.output.contains('src/main/java/Formatted.xtend'))
	}

	@Test
	def void formattingRewritesTheFilesThatNeedIt() {
		val file = createFile('src/main/java/HelloWorld.xtend', '''
			class   HelloWorld   {
			def   void hello( )  {  println( "hello" ) }
			}
		''')

		build('xtextFormat')

		assertEquals('''
			class HelloWorld {
				def void hello() { println("hello") }
			}
		'''.toString, file.contentAsString)
		build('xtextFormatCheck')
	}

	@Test
	def void formattingOrganizesTheImports() {
		createFile('src/main/java/com/example/Other.xtend', '''
			package com.example

			class Other {
			}
		''')
		val file = createFile('src/main/java/HelloWorld.xtend', '''
			import java.util.List
			import com.example.Other

			class HelloWorld {
				Other other
				java.util.Set<String> names
			}
		''')

		build('xtextFormat')

		assertEquals('''
			import com.example.Other
			import java.util.Set

			class HelloWorld {
				Other other
				Set<String> names
			}
		'''.toString, file.contentAsString)
	}

	@Test
	def void theImportsAreKeptWhenATypeCannotBeResolved() {
		val file = createFile('src/test/java/HelloWorld.xtend', '''
			import java.util.List
			import com.example.Missing

			class   HelloWorld   {
				Missing missing
			}
		''')

		val result = build('xtextFormat')

		assertEquals('''
			import java.util.List
			import com.example.Missing

			class HelloWorld {
				Missing missing
			}
		'''.toString, file.contentAsString)
		assertTrue(result.output.contains("Did not organize the imports of"))
	}

	@Test
	def void aFileWithSyntaxErrorsIsLeftAsItIs() {
		val content = '''
			class   Broken   {
		'''
		val file = createFile('src/test/java/Broken.xtend', content)

		val result = build('xtextFormat')

		assertEquals(content.toString, file.contentAsString)
		assertTrue(result.output.contains("because it has syntax errors"))
	}

	@Test
	def void theFormatterReadsThePreferencesOfTheLanguage() {
		buildFile << '''
			xtend.preferences(indentation: '  ')
		'''
		val file = createFile('src/main/java/HelloWorld.xtend', '''
			class HelloWorld {
			String name
			}
		''')

		build('xtextFormat')

		assertEquals('''
			class HelloWorld {
			  String name
			}
		'''.toString, file.contentAsString)
	}

	@Test
	def void aFileKeepsItsLineSeparator() {
		val file = createFile('src/main/java/HelloWorld.xtend', "class   HelloWorld {\r\nString name\r\n}\r\n")

		build('xtextFormat')

		assertEquals("class HelloWorld {\r\n\tString name\r\n}\r\n", file.contentAsString)
	}

	@Test
	def void theTestSourcesAreFormattedWithTheMainSourcesOnTheirClasspath() {
		createFile('src/main/java/com/example/Greeter.xtend', '''
			package com.example

			class Greeter {
			}
		''')
		val test = createFile('src/test/java/GreeterTest.xtend', '''
			import com.example.Greeter
			import java.util.List

			class   GreeterTest {
				Greeter greeter
			}
		''')

		build('xtextFormat')

		assertEquals('''
			import com.example.Greeter

			class GreeterTest {
				Greeter greeter
			}
		'''.toString, test.contentAsString)
	}

	@Test
	def void theImportsAreOrganizedWhenAMethodCannotBeResolved() {
		val file = createFile('src/test/java/HelloWorld.xtend', '''
			import java.util.List

			class HelloWorld {
				def void hello() {
					"hello".fooBarBaz
				}
			}
		''')

		build('xtextFormat')

		assertEquals('''
			class HelloWorld {
				def void hello() {
					"hello".fooBarBaz
				}
			}
		'''.toString, file.contentAsString)
	}

	@Test
	def void unusedStaticImportsAreRemovedAndUsedOnesAreKept() {
		val file = createFile('src/main/java/HelloWorld.xtend', '''
			import static java.util.Collections.*
			import static java.lang.Math.max
			import static extension java.util.Objects.requireNonNull

			class HelloWorld {
				def int hello() {
					max(1, "hello".requireNonNull.length)
				}
			}
		''')

		build('xtextFormat')

		assertEquals('''
			import static java.lang.Math.max

			import static extension java.util.Objects.requireNonNull

			class HelloWorld {
				def int hello() {
					max(1, "hello".requireNonNull.length)
				}
			}
		'''.toString, file.contentAsString)
	}

	@Test
	def void theCheckNamesAFileWhoseImportsNeedOrganizing() {
		createFile('src/main/java/HelloWorld.xtend', '''
			import java.util.List

			class HelloWorld {
			}
		''')

		val result = buildAndFail('xtextFormatCheck')

		assertTrue(result.output.contains('  src/main/java/HelloWorld.xtend'))
	}

	@Test
	def void theCheckPassesAfterTheFormattingWasAppliedInTheSameBuild() {
		val file = createFile('src/main/java/HelloWorld.xtend', '''
			class   HelloWorld   {
			}
		''')

		build('xtextFormatCheck', 'xtextFormat')

		assertEquals('''
			class HelloWorld {
			}
		'''.toString, file.contentAsString)
	}

	@Test
	def void aFileThatIsNotValidInItsEncodingIsLeftAsItIs() {
		val file = file('src/main/java/HelloWorld.xtend')
		file.parentFile.mkdirs
		val content = "class   HelloWorld {\n\t// caf\u00e9\n}\n".getBytes(StandardCharsets.ISO_8859_1)
		Files.write(file.toPath, content)

		val result = build('xtextFormat')

		assertArrayEquals(content, file.content)
		assertTrue(result.output.contains("because it is not valid UTF-8"))
	}

	@Test
	def void theFormattedFilesHaveTheEncodingOfTheSources() {
		buildFile << '''
			tasks.withType(JavaCompile).configureEach {
				options.encoding = 'ISO-8859-1'
			}
		'''
		val file = file('src/main/java/HelloWorld.xtend')
		file.parentFile.mkdirs
		Files.write(file.toPath, "class   HelloWorld {\n\t// caf\u00e9\n}\n".getBytes(StandardCharsets.ISO_8859_1))

		build('xtextFormat')

		assertArrayEquals("class HelloWorld {\n\t// caf\u00e9\n}\n".getBytes(StandardCharsets.ISO_8859_1), file.content)
	}

	@Test
	def void aFileThatItsLanguageFailsToFormatIsLeftAsItIs() {
		buildFile << '''
			xtend.preferences('line.width.max': 'wide')
		'''
		val content = '''
			class   HelloWorld   {
			}
		'''
		val file = createFile('src/main/java/HelloWorld.xtend', content)

		val result = build('xtextFormat')

		assertEquals(content.toString, file.contentAsString)
		assertTrue(result.output.contains("because its language failed to format it"))
	}

	@Test
	def void aFileOutsideTheProjectDirectoryIsLeftAsItIs() {
		buildFile << '''
			sourceSets.main.java.srcDir('../shared')
		'''
		val content = '''
			class   Shared   {
			}
		'''
		val file = createFile('../shared/Shared.xtend', content)

		val result = build('xtextFormat')

		assertEquals(content.toString, file.contentAsString)
		assertTrue(result.output.contains("because it is outside the project directory"))
	}

	@Test
	def void theFilesOfALanguageWithoutAFormatterAreLeftAsTheyAre() {
		buildFile << testLanguages
		val content = '''
			entity   Customer   {
			}
		'''
		val file = createFile('src/main/java/Customer.dmodel', content)

		val result = build('xtextFormatCheck', 'xtextFormat')

		assertEquals(content.toString, file.contentAsString)
		assertFalse(result.output.contains("Did not"))
	}

	@Test
	def void theFormattedFilesCanComeFromTheBuildCacheAfterTheProjectMoved() {
		useLocalBuildCache
		createFile('src/main/java/HelloWorld.xtend', '''
			class   HelloWorld   {
			}
		''')
		buildAndFail('xtextFormatCheck', '--build-cache')

		relocate
		val result = build('xtextFormat', '--build-cache')

		result.task(':generateXtextFormat').shouldBe(TaskOutcome.FROM_CACHE)
		assertEquals('''
			class HelloWorld {
			}
		'''.toString, file('src/main/java/HelloWorld.xtend').contentAsString)
	}

	@Test
	def void theFormattedFilesAreUpToDateWhenTheSourcesStayTheSame() {
		createFile('src/main/java/HelloWorld.xtend', '''
			class HelloWorld {
			}
		''')

		build('xtextFormatCheck')
		val result = build('xtextFormatCheck')

		result.task(':generateXtextFormat').shouldBe(TaskOutcome.UP_TO_DATE)
	}
}
