package org.xtext.gradle.test

import org.eclipse.core.internal.preferences.EclipsePreferences
import org.junit.Test
import org.xtext.gradle.internal.XtextEclipsePreferences

import static org.junit.Assert.*

class WhenTheEclipsePluginIsApplied extends AbstractIntegrationTest {

	override setup() {
		super.setup
		buildFile << '''
			apply plugin: 'java'
			apply plugin: 'eclipse'
			apply plugin: 'org.xtext.builder'

			java.sourceCompatibility = '1.8'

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
						validator {
							error 'org.eclipse.xtend.some.some.issue'
						}
						preferences('org.eclipse.xtend.some.pref' : true)
					}
				}
			}
		'''
		file('src/main/java').mkdirs
		file('src/test/java').mkdirs
	}

	@Test
	def void properSettingsAreGenerated() {
		build('xtextEclipseSettings')

		file('.settings/org.eclipse.xtend.core.Xtend.prefs').shouldExist
		val prefs = new XtextEclipsePreferences(projectDir, 'org.eclipse.xtend.core.Xtend')
		prefs.load

		prefs.shouldContain('BuilderConfiguration.is_project_specific', true)
		prefs.shouldContain('ValidatorConfiguration.is_project_specific', true)
		prefs.shouldContain('generateSuppressWarnings', true)
		prefs.shouldContain('generateGeneratedAnnotation', false)
		prefs.shouldContain('includeDateInGenerated', false)
		prefs.shouldContain('useJavaCompilerCompliance', false)
		prefs.shouldContain('targetJavaVersion', 'JAVA8')
		prefs.shouldContain('outlet.DEFAULT_OUTPUT.userOutputPerSourceFolder', true)
		prefs.shouldContain('outlet.DEFAULT_OUTPUT.installDslAsPrimarySource', false)
		prefs.shouldContain('outlet.DEFAULT_OUTPUT.hideLocalSyntheticVariables', true)
		prefs.shouldContain('outlet.DEFAULT_OUTPUT.sourceFolder.src/main/java.directory', 'build/xtend/main')
		prefs.shouldContain('outlet.DEFAULT_OUTPUT.sourceFolder.src/test/java.directory', 'build/xtend/test')

		prefs.shouldContain('org.eclipse.xtend.some.some.issue', 'error')
		prefs.shouldContain('org.eclipse.xtend.some.pref', 'true')
	}

	@Test
	def void settingsDontContainComments() {
		build('xtextEclipseSettings')

		val prefs = file('.settings/org.eclipse.xtend.core.Xtend.prefs')
		assertFalse(prefs.contentAsString.contains("#"))
	}

	@Test
	def void settingsAreCleanedProperly() {
		build('xtextEclipseSettings')

		build('cleanXtextEclipseSettings')

		file('.settings/org.eclipse.xtend.core.Xtend.prefs').shouldNotExist
	}

	@Test
	def void settingsAreGeneratedWhenBuildshipSynchronizesTheProject() {
		buildFile << '''
			tasks.register('synchronize') {
				dependsOn(eclipse.synchronizationTasks)
			}
		'''

		build('synchronize')

		file('.settings/org.eclipse.xtend.core.Xtend.prefs').shouldExist
	}

	@Test
	def void settingsAreOnlyWrittenWhenTheyChange() {
		build('xtextEclipseSettings')

		val unchanged = build('xtextEclipseSettings')
		buildFile.content = buildFile.contentAsString.replace(
			"'org.eclipse.xtend.some.pref' : true",
			"'org.eclipse.xtend.some.pref' : false"
		)
		val changed = build('xtextEclipseSettings')

		unchanged.task(':xtextEclipseSettings').shouldBeUpToDate
		changed.task(':xtextEclipseSettings').shouldNotBeUpToDate
		val prefs = new XtextEclipsePreferences(projectDir, 'org.eclipse.xtend.core.Xtend')
		prefs.load
		prefs.shouldContain('org.eclipse.xtend.some.pref', 'false')
	}

	@Test
	def void settingsThatAreRemovedFromTheBuildAreRemovedFromTheFile() {
		val extraSourceFolder = "xtext.sourceSets.main.sources.srcDir 'src/model'"
		buildFile << extraSourceFolder
		build('xtextEclipseSettings')
		val before = new XtextEclipsePreferences(projectDir, 'org.eclipse.xtend.core.Xtend')
		before.load
		before.shouldContain('outlet.DEFAULT_OUTPUT.sourceFolder.src/model.directory', 'build/xtend/main')

		buildFile.content = buildFile.contentAsString
			.replace("error 'org.eclipse.xtend.some.some.issue'", "")
			.replace("preferences('org.eclipse.xtend.some.pref' : true)", "")
			.replace(extraSourceFolder, "")
		build('xtextEclipseSettings')

		val prefs = new XtextEclipsePreferences(projectDir, 'org.eclipse.xtend.core.Xtend')
		prefs.load
		assertNull(prefs.get('org.eclipse.xtend.some.some.issue', null))
		assertNull(prefs.get('org.eclipse.xtend.some.pref', null))
		assertNull(prefs.get('outlet.DEFAULT_OUTPUT.sourceFolder.src/model.directory', null))
		prefs.shouldContain('outlet.DEFAULT_OUTPUT.sourceFolder.src/main/java.directory', 'build/xtend/main')
		prefs.shouldContain('generateSuppressWarnings', true)
	}

	@Test
	def void theSettingsOfALanguageThatWasRemovedAreRemoved() {
		val otherLanguage = '''
			xtext.languages {
				other {
					setup = 'org.example.OtherStandaloneSetup'
				}
			}
		'''
		buildFile << otherLanguage
		build('xtextEclipseSettings')
		file('.settings/org.example.Other.prefs').shouldExist

		buildFile.content = buildFile.contentAsString.replace(otherLanguage, "")
		build('xtextEclipseSettings')

		file('.settings/org.example.Other.prefs').shouldNotExist
		file('.settings/org.eclipse.xtend.core.Xtend.prefs').shouldExist
	}

	@Test
	def void settingsFromSomeoneElseAreKeptWhenTheirLanguageWasRemoved() {
		val otherLanguage = '''
			xtext.languages {
				other {
					setup = 'org.example.OtherStandaloneSetup'
				}
			}
		'''
		buildFile << otherLanguage
		build('xtextEclipseSettings')
		val editedInEclipse = new XtextEclipsePreferences(projectDir, 'org.example.Other')
		editedInEclipse.load
		editedInEclipse.put('set.in.eclipse', 'true')
		editedInEclipse.save

		buildFile.content = buildFile.contentAsString.replace(otherLanguage, "")
		build('xtextEclipseSettings')

		val prefs = new XtextEclipsePreferences(projectDir, 'org.example.Other')
		prefs.load
		assertEquals(#['set.in.eclipse'], prefs.keys.toList)
	}

	@Test
	def void aSeverityWinsOverAPreferenceWithTheSameKey() {
		buildFile.content = buildFile.contentAsString.replace(
			"preferences('org.eclipse.xtend.some.pref' : true)",
			"preferences('org.eclipse.xtend.some.some.issue' : 'ignore')"
		)

		build('xtextEclipseSettings')

		val prefs = new XtextEclipsePreferences(projectDir, 'org.eclipse.xtend.core.Xtend')
		prefs.load
		prefs.shouldContain('org.eclipse.xtend.some.some.issue', 'error')
	}

	@Test
	def void theJavaVersionIsTakenFromTheToolchain() {
		buildFile.content = buildFile.contentAsString.replace(
			"java.sourceCompatibility = '1.8'",
			"java.toolchain.languageVersion = JavaLanguageVersion.of(17)"
		)

		build('xtextEclipseSettings')

		val prefs = new XtextEclipsePreferences(projectDir, 'org.eclipse.xtend.core.Xtend')
		prefs.load
		prefs.shouldContain('targetJavaVersion', 'JAVA17')
	}

	@Test
	def void settingsFromSomeoneElseAreKept() {
		build('xtextEclipseSettings')
		val editedInEclipse = new XtextEclipsePreferences(projectDir, 'org.eclipse.xtend.core.Xtend')
		editedInEclipse.load
		editedInEclipse.put('set.in.eclipse', 'true')
		editedInEclipse.save

		buildFile.content = buildFile.contentAsString.replace("preferences('org.eclipse.xtend.some.pref' : true)", "")
		build('xtextEclipseSettings')

		val prefs = new XtextEclipsePreferences(projectDir, 'org.eclipse.xtend.core.Xtend')
		prefs.load
		prefs.shouldContain('set.in.eclipse', true)
		assertNull(prefs.get('org.eclipse.xtend.some.pref', null))
	}

	@Test
	def void eachLanguageHasItsOwnSettings() {
		buildFile.content = '''
			plugins {
				id 'java'
				id 'eclipse'
				id 'org.xtext.builder'
			}

			«testLanguages»

			xtext.languages.dmodel.generator.outlets {
				RESOURCES {
					producesResources = true
				}
			}
			xtext.sourceSets.main.output.dir(xtext.languages.statemachine.generator.outlet).set(layout.projectDirectory.dir('src-gen/statemachine'))
		'''

		build('xtextEclipseSettings')

		val domainmodel = new XtextEclipsePreferences(projectDir, 'org.example.domainmodel.Domainmodel')
		domainmodel.load
		domainmodel.shouldContain('outlet.DEFAULT_OUTPUT.sourceFolder.src/main/java.directory', 'build/dmodel/main')
		domainmodel.shouldContain('outlet.RESOURCES.sourceFolder.src/main/java.directory', 'build/dmodelResources/main')
		domainmodel.shouldContain('outlet.RESOURCES.sourceFolder.src/test/java.directory', 'build/dmodelResources/test')
		val statemachine = new XtextEclipsePreferences(projectDir, 'org.example.statemachine.Statemachine')
		statemachine.load
		statemachine.shouldContain('outlet.DEFAULT_OUTPUT.sourceFolder.src/main/java.directory', 'src-gen/statemachine')
		statemachine.shouldContain('outlet.DEFAULT_OUTPUT.sourceFolder.src/test/java.directory', 'build/statemachine/test')
		assertNull(statemachine.get('outlet.RESOURCES.sourceFolder.src/main/java.directory', null))
	}

	@Test
	def void settingsAreGeneratedWithoutTheJavaPlugin() {
		buildFile.content = '''
			plugins {
				id 'eclipse'
				id 'org.xtext.builder'
			}

			xtext {
				languages {
					xtend {
						setup = 'org.eclipse.xtend.core.XtendStandaloneSetup'
					}
				}
			}
		'''

		build('xtextEclipseSettings')

		file('.settings/org.eclipse.xtend.core.Xtend.prefs').shouldExist
	}

	def shouldContain(EclipsePreferences prefs, String key, Object value) {
		assertEquals(value.toString, prefs.get(key, null))
	}
}

