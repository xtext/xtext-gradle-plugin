package org.xtext.gradle.internal

import org.gradle.api.file.FileTree

class FilesWithExtensions {

	/**
	 * The files of the tree that have one of the extensions. No files when there are no extensions.
	 */
	static def FileTree withExtensions(FileTree files, Iterable<String> extensions) {
		val patterns = extensions.map["**/*." + it].toSet
		files.matching [
			if (patterns.empty) {
				exclude("**")
			} else {
				include(patterns)
			}
		]
	}
}
