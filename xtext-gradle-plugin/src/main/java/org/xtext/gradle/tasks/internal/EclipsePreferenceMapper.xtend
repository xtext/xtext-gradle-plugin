package org.xtext.gradle.tasks.internal

import com.google.common.base.CharMatcher
import java.io.File
import java.util.Map
import org.eclipse.xtend.lib.annotations.FinalFieldsConstructor
import org.gradle.api.JavaVersion
import org.xtext.gradle.protocol.GradleInstallDebugInfoRequest.SourceInstaller
import org.xtext.gradle.tasks.Language
import org.xtext.gradle.tasks.Outlet
import org.xtext.gradle.tasks.XtextExtension

/**
 * Translates the Xtext configuration of a project into the preferences understood by the Xtext Eclipse plugins.
 */
@FinalFieldsConstructor
class EclipsePreferenceMapper {
	val File projectDir
	val XtextExtension xtext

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
		language.validator.severities.get.forEach[code, severity|prefs.put(code, severity.toString)]
		language.preferences.get.forEach[key, value|prefs.put(key, value.toString)]
		prefs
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
		if (generator.javaSourceLevel.present) {
			prefs.put("targetJavaVersion", "JAVA" + JavaVersion.toVersion(generator.javaSourceLevel.get).majorVersion)
		}
		prefs.put("useJavaCompilerCompliance", "false")
		prefs
	}

	private def getOutletPreferences(Language language, Outlet outlet) {
		val prefs = <String, String>newLinkedHashMap
		xtext.sourceSets.forEach [ sourceSet |
			sourceSet.srcDirs.forEach [ dir |
				prefs.put(
					outlet.getKey("sourceFolder." + dir.projectRelativePath + ".directory"),
					sourceSet.output.getDir(outlet).projectRelativePath
				)
			]
		]
		prefs.put(
			outlet.getKey("hideLocalSyntheticVariables"),
			language.debugger.hideSyntheticVariables.get.toString
		)
		prefs.put(
			outlet.getKey("installDslAsPrimarySource"),
			(language.debugger.sourceInstaller.get == SourceInstaller.PRIMARY.name).toString
		)
		prefs.put(outlet.getKey("userOutputPerSourceFolder"), "true")
		prefs
	}

	private def String getKey(Outlet outlet, String preferenceName) '''outlet.«outlet.name».«preferenceName»'''

	private def getProjectRelativePath(File file) {
		CharMatcher.anyOf("/").trimTrailingFrom(projectDir.toPath.relativize(file.toPath).toString.replace('\\', '/'))
	}
}
