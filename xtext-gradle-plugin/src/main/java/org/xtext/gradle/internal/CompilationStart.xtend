package org.xtext.gradle.internal

import java.io.File
import org.gradle.api.Action
import org.gradle.api.Task

/**
 * Records when a compile task started, so that a later action can tell which class files the compiler wrote.
 * The time is the modification time of a file. The class files get their time from the file system as well.
 */
class CompilationStart implements Action<Task> {

	override execute(Task compile) {
		val marker = markerOf(compile)
		marker.delete
		marker.createNewFile
	}

	static def long of(Task compile) {
		markerOf(compile).lastModified
	}

	private static def markerOf(Task compile) {
		new File(compile.temporaryDir, "xtext-compilation-start")
	}
}
