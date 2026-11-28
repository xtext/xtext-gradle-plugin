package org.xtext.gradle.tasks.internal

import java.io.File
import java.util.Collection
import java.util.Set
import java.util.concurrent.ConcurrentHashMap
import org.gradle.api.services.BuildService
import org.gradle.api.services.BuildServiceParameters

/**
 * Records the files that were generated during the current build. Later tasks can then limit their work to them.
 */
abstract class GeneratedFilesService implements BuildService<BuildServiceParameters.None> {

	public static val NAME = "xtextGeneratedFiles"

	val Set<File> files = ConcurrentHashMap.newKeySet

	def void add(Collection<File> generatedFiles) {
		files += generatedFiles
	}

	def Set<File> getFiles() {
		files
	}
}
