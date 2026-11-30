package org.xtext.gradle.internal

import com.google.common.base.CharMatcher
import java.io.File
import java.util.Map
import org.eclipse.xtend.lib.annotations.FinalFieldsConstructor
import org.gradle.api.provider.Provider
import org.xtext.gradle.Language
import org.xtext.gradle.Outlet
import org.xtext.gradle.SourceInstaller
import org.xtext.gradle.XtextExtension

/**
 * Translates the Xtext configuration of a project into the preferences that the Xtext Eclipse plugins read.
 * Eclipse has one Java version for each language. A language without one uses the Java version of the project, if it
 * has one.
 */
@FinalFieldsConstructor
class EclipsePreferenceMapper {
	val File projectDir
	val XtextExtension xtext
	val Integer javaVersionOfTheProject

	def Map<String, Map<String, String>> getPreferencesByLanguage() {
		val preferencesByLanguage = <String, Map<String, String>>newLinkedHashMap
		xtext.languages.forEach [ language |
			preferencesByLanguage.put(language.qualifiedName.get, getPreferences(language))
		]
		preferencesByLanguage
	}

	private def getPreferences(Language language) {
		val prefs = <String, String>newLinkedHashMap
		prefs.put("BuilderConfiguration.is_project_specific", "true")
		prefs.put("ValidatorConfiguration.is_project_specific", "true")
		prefs += getGeneratorPreferences(language)
		language.generator.outlets.forEach [ outlet |
			prefs += getOutletPreferences(language, outlet)
		]
		prefs.putAll(preferencesWithSeverities(language).get)
		prefs
	}

	/**
	 * The preferences of a language together with the severities of its validator. A severity overrides a preference
	 * with the same key.
	 */
	static def Provider<Map<String, String>> preferencesWithSeverities(Language language) {
		language.preferences.zip(language.validator.severities) [ preferences, severities |
			val merged = <String, String>newLinkedHashMap
			merged.putAll(preferences)
			severities.forEach[code, severity|merged.put(code, severity.toString)]
			merged
		]
	}

	private def getGeneratorPreferences(Language language) {
		val prefs = <String, String>newLinkedHashMap
		val generator = language.generator
		prefs.put("generateSuppressWarnings", generator.suppressWarningsAnnotation.get.toString)
		prefs.put("generateGeneratedAnnotation", generator.generatedAnnotation.active.get.toString)
		prefs.put("includeDateInGenerated", generator.generatedAnnotation.includeDate.get.toString)
		if (generator.generatedAnnotation.comment.present) {
			prefs.put("generatedAnnotationComment", generator.generatedAnnotation.comment.get)
		}
		val javaVersion = generator.javaSourceLevel.orNull ?: javaVersionOfTheProject
		if (javaVersion !== null) {
			prefs.put("targetJavaVersion", "JAVA" + javaVersion)
		}
		prefs.put("useJavaCompilerCompliance", "false")
		prefs
	}

	private def getOutletPreferences(Language language, Outlet outlet) {
		val prefs = <String, String>newLinkedHashMap
		xtext.sourceSets.forEach [ sourceSet |
			sourceSet.sources.srcDirs.forEach [ dir |
				prefs.put(
					outlet.getKey("sourceFolder." + dir.projectRelativePath + ".directory"),
					sourceSet.output.dir(outlet).get.asFile.projectRelativePath
				)
			]
		]
		prefs.put(
			outlet.getKey("hideLocalSyntheticVariables"),
			language.debugger.hideSyntheticVariables.get.toString
		)
		prefs.put(
			outlet.getKey("installDslAsPrimarySource"),
			(language.debugger.sourceInstaller.get == SourceInstaller.PRIMARY).toString
		)
		prefs.put(outlet.getKey("userOutputPerSourceFolder"), "true")
		prefs
	}

	private def String getKey(Outlet outlet, String preferenceName) '''outlet.«outlet.name».«preferenceName»'''

	private def getProjectRelativePath(File file) {
		CharMatcher.anyOf("/").trimTrailingFrom(projectDir.toPath.relativize(file.toPath).toString.replace('\\', '/'))
	}
}
