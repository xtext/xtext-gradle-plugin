package org.xtext.gradle.tasks;

import java.util.Map
import org.gradle.api.DefaultTask
import org.gradle.api.provider.MapProperty
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.OutputFiles
import org.gradle.api.tasks.TaskAction
import org.gradle.work.DisableCachingByDefault
import org.xtext.gradle.tasks.internal.XtextEclipsePreferences

/**
 * Writes the Eclipse preferences of Xtext languages into the settings folder of the project.
 */
@DisableCachingByDefault(because = "Not worth caching")
abstract class XtextEclipseSettings extends DefaultTask {

	val projectDir = project.projectDir

	new() {
		outputs.upToDateWhen[false]
	}

	/**
	 * The preferences to write for each language, identified by its qualified name.
	 */
	@Input
	abstract def MapProperty<String, Map<String, String>> getPreferences()

	@OutputFiles
	def getOutputFiles() {
		preferences.get.keySet.map [ language |
			new XtextEclipsePreferences(projectDir, language).location.toFile
		]
	}

	@TaskAction
	def writeSettings() {
		preferences.get.forEach [ language, values |
			val prefs = new XtextEclipsePreferences(projectDir, language)
			prefs.load
			values.forEach[key, value|prefs.put(key, value)]
			prefs.save
		]
	}
}
