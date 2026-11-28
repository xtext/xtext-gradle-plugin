package org.xtext.gradle.tasks;

import java.io.File
import java.util.Map
import org.gradle.api.DefaultTask
import org.gradle.api.provider.MapProperty
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.OutputFiles
import org.gradle.api.tasks.TaskAction
import org.gradle.work.DisableCachingByDefault
import org.xtext.gradle.internal.XtextEclipsePreferences

/**
 * Writes the Eclipse preferences of Xtext languages into the settings folder of the project.
 * Keeps the preferences that someone else put into a file.
 * To tell them apart, each file lists the keys that this task wrote.
 * Also removes the keys of a language that the build no longer has.
 */
@DisableCachingByDefault(because = "Not worth caching")
abstract class XtextEclipseSettings extends DefaultTask {

	static val MANAGED_KEYS = "org.xtext.gradle.managedKeys"
	static val KEY_SEPARATOR = "\n"

	val projectDir = project.projectDir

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
		val preferences = preferences.get
		val removedLanguages = languagesOfThePreviousRun.filter[!preferences.containsKey(it)].toList
		for (language : preferences.keySet + removedLanguages) {
			val values = preferences.getOrDefault(language, emptyMap)
			val prefs = new XtextEclipsePreferences(projectDir, language)
			prefs.load
			val keysOfThePreviousRun = prefs.get(MANAGED_KEYS, "").split(KEY_SEPARATOR).filter[!empty]
			keysOfThePreviousRun.filter[!values.containsKey(it)].forEach[prefs.remove(it)]
			values.forEach[key, value|prefs.put(key, value)]
			if (values.empty) {
				prefs.remove(MANAGED_KEYS)
			} else {
				prefs.put(MANAGED_KEYS, values.keySet.sort.join(KEY_SEPARATOR))
			}
			prefs.save
		}
	}

	/**
	 * The languages whose settings files list keys that this task wrote.
	 */
	private def getLanguagesOfThePreviousRun() {
		val settings = new File(projectDir, ".settings")
		val files = if (settings.directory) settings.listFiles[name.endsWith(".prefs")].toList else emptyList
		files.map[name.substring(0, name.length - ".prefs".length)].filter [ language |
			val prefs = new XtextEclipsePreferences(projectDir, language)
			prefs.load
			prefs.get(MANAGED_KEYS, null) !== null
		]
	}
}
