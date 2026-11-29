package org.xtext.gradle.test

import java.io.File
import java.util.List
import org.junit.Test
import org.objectweb.asm.ClassReader
import org.objectweb.asm.ClassVisitor
import org.objectweb.asm.Label
import org.objectweb.asm.MethodVisitor
import org.objectweb.asm.Opcodes
import org.xtext.gradle.internal.XtextEclipsePreferences

import static org.junit.Assert.*

/**
 * Builds with the build scripts that the documentation shows, in both DSLs, adapted to a language that exists.
 */
class WhenEveryOptionIsSet extends AbstractIntegrationTest {

	@Test
	def void theOptionsOfTheBuilderPluginWork() {
		buildFile.content = '''
			import org.xtext.gradle.SourceInstaller

			plugins {
				id 'org.xtext.builder'
				id 'java'
				id 'eclipse'
			}

			dependencies {
				implementation 'org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»'
				implementation 'javax.annotation:javax.annotation-api:1.3.2'
				xtextLanguages 'org.eclipse.xtext:org.eclipse.xtend.core:«xtextVersion»'
			}

			xtext {
				version = '«xtextVersion»'
				languages {
					xtend {
						setup = 'org.eclipse.xtend.core.XtendStandaloneSetup'
						qualifiedName = 'org.eclipse.xtend.core.Xtend'
						fileExtensions = ['xtend']
						usesModelpath = false
						generator {
							suppressWarningsAnnotation = false
							javaSourceLevel = 17
							generatedAnnotation {
								active = true
								comment = "Copyright My Cool Company"
								includeDate = true
							}
							outlet {
								producesJava = true
							}
							outlets {
								RESOURCES {
									producesResources = true
								}
								ONCE {
									cleanAutomatically = false
								}
							}
						}
						debugger {
							sourceInstaller = SourceInstaller.SMAP
							hideSyntheticVariables = true
						}
						validator {
							error 'something.you.consider.really.Bad'
							warning 'something.Phishy'
							ignore 'some.warning.you.dont.care.About'
						}
						preferences my_special_preference_key: true
					}
				}
				sourceSets {
					main {
						sources.srcDir 'src/main/xtend'
						output {
							dir(xtext.languages.xtend.generator.outlet).set(layout.projectDirectory.dir('xtend-gen'))
							dir(xtext.languages.xtend.generator.outlets.ONCE).set(layout.projectDirectory.dir('src/main/once'))
						}
					}
				}
			}

			tasks.register('copyGeneratedSources', Copy) {
				from xtext.sourceSets.main.output.generatedSources(xtext.languages.xtend.generator.outlet)
				into layout.buildDirectory.dir('copy')
			}
		'''
		assertTheOptionsOfTheBuilderPluginWork
	}

	@Test
	def void theOptionsOfTheBuilderPluginWorkInKotlin() {
		buildFile.delete
		file('build.gradle.kts').content = '''
			import org.xtext.gradle.SourceInstaller

			plugins {
				id("org.xtext.builder")
				java
				eclipse
			}

			dependencies {
				implementation("org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»")
				implementation("javax.annotation:javax.annotation-api:1.3.2")
				xtextLanguages("org.eclipse.xtext:org.eclipse.xtend.core:«xtextVersion»")
			}

			xtext {
				version = "«xtextVersion»"
				languages {
					create("xtend") {
						setup = "org.eclipse.xtend.core.XtendStandaloneSetup"
						qualifiedName = "org.eclipse.xtend.core.Xtend"
						fileExtensions = setOf("xtend")
						usesModelpath = false
						generator {
							suppressWarningsAnnotation = false
							javaSourceLevel = 17
							generatedAnnotation {
								active = true
								comment = "Copyright My Cool Company"
								includeDate = true
							}
							outlet {
								producesJava = true
							}
							outlets {
								create("RESOURCES") {
									producesResources = true
								}
								create("ONCE") {
									cleanAutomatically = false
								}
							}
						}
						debugger {
							sourceInstaller = SourceInstaller.SMAP
							hideSyntheticVariables = true
						}
						validator {
							error("something.you.consider.really.Bad")
							warning("something.Phishy")
							ignore("some.warning.you.dont.care.About")
						}
						preferences(mapOf("my_special_preference_key" to true))
					}
				}
				sourceSets {
					named("main") {
						sources.srcDir("src/main/xtend")
						output {
							dir(xtext.languages["xtend"].generator.outlet).set(layout.projectDirectory.dir("xtend-gen"))
							dir(xtext.languages["xtend"].generator.outlets["ONCE"]).set(layout.projectDirectory.dir("src/main/once"))
						}
					}
				}
			}

			tasks.register<Copy>("copyGeneratedSources") {
				from(xtext.sourceSets["main"].output.generatedSources(xtext.languages["xtend"].generator.outlet))
				into(layout.buildDirectory.dir("copy"))
			}
		'''
		assertTheOptionsOfTheBuilderPluginWork
	}

	private def void assertTheOptionsOfTheBuilderPluginWork() {
		createFile('src/main/xtend/HelloWorld.xtend', '''
			class HelloWorld {
				def greet() {
					"Hello"
				}
			}
		''')

		build('build', 'copyGeneratedSources', 'xtextEclipseSettings')

		val generated = file('xtend-gen/HelloWorld.java').contentAsString
		assertTrue(generated, generated.contains('Copyright My Cool Company'))
		assertTrue(generated, generated.contains('date = '))
		assertFalse(generated, generated.contains('@SuppressWarnings'))
		assertTrue(new String(file('build/classes/java/main/HelloWorld.class').content, "ISO-8859-1").contains('SMAP'))
		file('build/copy/HelloWorld.java').shouldExist
		val prefs = new XtextEclipsePreferences(projectDir, 'org.eclipse.xtend.core.Xtend')
		prefs.load
		#{
			'something.you.consider.really.Bad' -> 'error',
			'something.Phishy' -> 'warning',
			'some.warning.you.dont.care.About' -> 'ignore',
			'my_special_preference_key' -> 'true',
			'targetJavaVersion' -> 'JAVA17',
			'generateSuppressWarnings' -> 'false',
			'generateGeneratedAnnotation' -> 'true',
			'includeDateInGenerated' -> 'true',
			'generatedAnnotationComment' -> 'Copyright My Cool Company',
			'outlet.DEFAULT_OUTPUT.hideLocalSyntheticVariables' -> 'true',
			'outlet.DEFAULT_OUTPUT.installDslAsPrimarySource' -> 'false',
			'outlet.DEFAULT_OUTPUT.sourceFolder.src/main/xtend.directory' -> 'xtend-gen',
			'outlet.RESOURCES.sourceFolder.src/main/xtend.directory' -> 'build/xtendResources/main',
			'outlet.ONCE.sourceFolder.src/main/xtend.directory' -> 'src/main/once'
		}.forEach[key, value|assertEquals(key, value, prefs.get(key, null))]
	}

	@Test
	def void theOptionsOfTheXtendPluginWork() {
		buildFile.content = '''
			import org.xtext.gradle.SourceInstaller

			plugins {
				id 'org.xtext.xtend'
			}

			dependencies {
				implementation 'org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»'
				implementation 'javax.annotation:javax.annotation-api:1.3.2'
			}

			xtend {
				generator {
					suppressWarningsAnnotation = false
					javaSourceLevel = 17
					generatedAnnotation {
						active = true
						comment = "Copyright My Cool Company"
						includeDate = true
					}
				}
				debugger {
					sourceInstaller = SourceInstaller.PRIMARY
					hideSyntheticVariables = true
				}
				validator {
					error 'org.eclipse.xtend.core.validation.IssueCodes.unused_private_member'
				}
			}

			sourceSets {
				main.xtend.sources.srcDir 'src/main/xtend'
				main.xtend.outputDir = file('xtend-gen')
				test.xtend.outputDir = file('test/xtend-gen')
			}
		'''
		assertTheOptionsOfTheXtendPluginWork
	}

	@Test
	def void theOptionsOfTheXtendPluginWorkInKotlin() {
		buildFile.delete
		file('build.gradle.kts').content = '''
			import org.xtext.gradle.SourceInstaller

			plugins {
				id("org.xtext.xtend")
			}

			dependencies {
				implementation("org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»")
				implementation("javax.annotation:javax.annotation-api:1.3.2")
			}

			xtend {
				generator {
					suppressWarningsAnnotation = false
					javaSourceLevel = 17
					generatedAnnotation {
						active = true
						comment = "Copyright My Cool Company"
						includeDate = true
					}
				}
				debugger {
					sourceInstaller = SourceInstaller.PRIMARY
					hideSyntheticVariables = true
				}
				validator {
					error("org.eclipse.xtend.core.validation.IssueCodes.unused_private_member")
				}
			}

			sourceSets {
				main {
					xtend.sources.srcDir("src/main/xtend")
					xtend.outputDir = file("xtend-gen")
				}
				test {
					xtend.outputDir = file("test/xtend-gen")
				}
			}
		'''
		assertTheOptionsOfTheXtendPluginWork
	}

	private def void assertTheOptionsOfTheXtendPluginWork() {
		createFile('src/main/xtend/HelloWorld.xtend', '''
			class HelloWorld {
				def choose(boolean first) {
					if (first) "first" else "second"
				}
			}
		''')
		createFile('src/test/java/HelloWorldTest.xtend', 'class HelloWorldTest extends HelloWorld {}')

		build('testClasses')

		val generated = file('xtend-gen/HelloWorld.java').contentAsString
		assertTrue(generated, generated.contains('Copyright My Cool Company'))
		assertTrue(generated, generated.contains('date = '))
		assertFalse(generated, generated.contains('@SuppressWarnings'))
		assertTrue(generated, generated.contains('_xifexpression'))
		val helloWorld = file('build/classes/java/main/HelloWorld.class')
		assertEquals('HelloWorld.xtend', helloWorld.sourceFile)
		assertFalse(helloWorld.localVariables.toString, helloWorld.localVariables.contains('_xifexpression'))
		file('test/xtend-gen/HelloWorldTest.java').shouldExist
		file('build/classes/java/test/HelloWorldTest.class').shouldExist
	}

	@Test
	def void everythingIsGeneratedAgainWhenTheGeneratorIsNotIncremental() {
		buildFile << '''
			apply plugin: 'org.xtext.xtend'

			dependencies {
				implementation 'org.eclipse.xtext:org.eclipse.xtend.lib:«xtextVersion»'
			}

			tasks.named('generateXtext') {
				options.incremental = false
			}
		'''
		val changed = createFile('src/main/java/Changed.xtend', 'class Changed {}')
		createFile('src/main/java/Unchanged.xtend', 'class Unchanged {}')
		build('generateXtext')
		val snapshot = snapshot(projectDir)

		changed.content = 'class Changed { int field }'
		build('generateXtext')

		snapshot.assertChangedClasses('Changed', 'Unchanged')
	}

	private def String getSourceFile(File classFile) {
		val sourceFiles = <String>newArrayList
		new ClassReader(classFile.content).accept(new ClassVisitor(Opcodes.ASM9) {
			override visitSource(String source, String debug) {
				sourceFiles += source
			}
		}, 0)
		sourceFiles.head
	}

	private def List<String> getLocalVariables(File classFile) {
		val names = <String>newArrayList
		new ClassReader(classFile.content).accept(new ClassVisitor(Opcodes.ASM9) {
			override visitMethod(int access, String name, String descriptor, String signature, String[] exceptions) {
				new MethodVisitor(Opcodes.ASM9) {
					override visitLocalVariable(String name, String descriptor, String signature, Label start, Label end, int index) {
						names += name
					}
				}
			}
		}, 0)
		names
	}
}
