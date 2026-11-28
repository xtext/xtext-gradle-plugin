package org.xtext.gradle.test

import org.junit.Test
import org.objectweb.asm.ClassReader
import org.objectweb.asm.ClassVisitor
import org.objectweb.asm.Opcodes
import org.xtext.gradle.SourceInstaller

import static org.junit.Assert.*

class WhenConfiguringTheDebuggerSupport extends AbstractIntegrationTest {

	@Test
	def void sourcesCanBeInstalledAsSmap() {
		testSourceInstallation(SourceInstaller.SMAP)[name, info|
			assertEquals("HelloWorld.java", name)
			assertTrue(info, info !== null && info.contains("SMAP"))
			assertTrue(info, info !== null && info.contains("HelloWorld.xtend"))
		]
	}

	@Test
	def void sourcesCanBeInstalledAsPrimary() {
		testSourceInstallation(SourceInstaller.PRIMARY)[name, info|
			assertEquals("HelloWorld.xtend", name)
		]
	}
	@Test
	def void sourcesAreInstalledAsSmapByDefault() {
		testSourceInstallation(null)[name, info|
			assertEquals("HelloWorld.java", name)
			assertTrue(info, info !== null && info.contains("SMAP"))
		]
	}

	private def testSourceInstallation(SourceInstaller sourceInstaller, (String, String) => void sourceVisitor) {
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
		createFile("src/main/java/HelloWorld.xtend", '''
			class HelloWorld {
				static def void main(String... args) {
					println("Hello")
				}
			}
		''')

		build("build")
		val classFile = file("build/classes/java/main/HelloWorld.class")

		classFile.shouldExist
		new ClassReader(classFile.content).accept(new ClassVisitor(Opcodes.ASM9) {
			override visitSource(String name, String info) {
				sourceVisitor.apply(name, info)
			}
		},0)
	}
}
