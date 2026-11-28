package org.xtext.gradle.test

import org.eclipse.core.internal.preferences.EclipsePreferences
import org.junit.Test
import org.xtext.gradle.tasks.internal.XtextEclipsePreferences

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

