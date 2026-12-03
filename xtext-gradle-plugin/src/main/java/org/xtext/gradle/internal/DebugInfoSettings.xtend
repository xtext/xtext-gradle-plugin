package org.xtext.gradle.internal

import java.io.File
import java.util.Set
import org.eclipse.xtend.lib.annotations.Data
import org.xtext.gradle.SourceInstaller

/**
 * How the debug information of one language is installed, and where the Java code of that language is generated.
 */
@Data
class DebugInfoSettings {
	Set<String> fileExtensions
	SourceInstaller sourceInstaller
	boolean hideSyntheticVariables
	Set<File> javaDirectories
}
