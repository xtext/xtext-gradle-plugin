package org.xtext.gradle.tasks

import java.io.File
import java.util.List
import java.util.Map
import java.util.Set
import org.eclipse.xtend.lib.annotations.Accessors
import org.gradle.api.Named
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.Internal
import org.gradle.api.tasks.Nested
import org.gradle.api.tasks.Optional
import org.xtext.gradle.SourceInstaller

/**
 * The configuration of a language for a single source set, as consumed by the tasks.
 */
@Accessors
class LanguageSettings implements Named {
	@Input String name
	@Input String qualifiedName
	@Input String setup
	@Input Set<String> fileExtensions
	@Input boolean suppressWarningsAnnotation
	@Input @Optional String javaSourceLevel
	@Input boolean generatedAnnotationActive
	@Input boolean dateIncludedInGeneratedAnnotation
	@Input @Optional String generatedAnnotationComment
	@Input SourceInstaller sourceInstaller
	@Input boolean hideSyntheticVariables
	@Input Map<String, String> preferences
	@Nested List<OutletSettings> outlets
}

/**
 * An outlet of a language together with the directory it is generated into.
 */
@Accessors
class OutletSettings implements Named {
	@Input String name
	@Input boolean cleanAutomatically
	@Internal File directory
}
