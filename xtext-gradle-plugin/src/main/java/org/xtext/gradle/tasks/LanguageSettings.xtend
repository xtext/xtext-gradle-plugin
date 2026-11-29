package org.xtext.gradle.tasks

import org.gradle.api.Action
import org.gradle.api.Named
import org.gradle.api.NamedDomainObjectContainer
import org.gradle.api.provider.MapProperty
import org.gradle.api.provider.Property
import org.gradle.api.provider.SetProperty
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.Nested
import org.gradle.api.tasks.Optional

/**
 * The settings of one language for a generator task.
 */
abstract class LanguageSettings implements Named {

	@Input
	override String getName()

	/**
	 * The name of the class that sets up the language, for example org.eclipse.xtend.core.XtendStandaloneSetup.
	 */
	@Input
	abstract def Property<String> getSetup()

	/**
	 * The name that Xtext uses for the language. By default it is derived from the name of the setup class.
	 */
	@Input
	abstract def Property<String> getQualifiedName()

	/**
	 * The extensions of the files that are written in the language. By default this is the name of the language.
	 */
	@Input
	abstract def SetProperty<String> getFileExtensions()

	/**
	 * Whether the builder reads the files of this language from the model path. By default it does.
	 */
	@Input
	abstract def Property<Boolean> getUsesModelpath()

	@Input
	abstract def Property<Boolean> getSuppressWarningsAnnotation()

	/**
	 * The Java version of the generated code, for example 17. By default this is the version of the JVM that runs the build.
	 */
	@Input
	abstract def Property<Integer> getJavaSourceLevel()

	@Input
	abstract def Property<Boolean> getGeneratedAnnotationActive()

	@Input
	abstract def Property<Boolean> getDateIncludedInGeneratedAnnotation()

	@Input
	@Optional
	abstract def Property<String> getGeneratedAnnotationComment()

	/**
	 * The preferences of the language, which include the severities of its validation issues.
	 */
	@Input
	abstract def MapProperty<String, String> getPreferences()

	/**
	 * The outlets that the language generates into. Files of a language without outlets are only read.
	 */
	@Nested
	abstract def NamedDomainObjectContainer<OutletSettings> getOutlets()

	def void outlets(Action<? super NamedDomainObjectContainer<OutletSettings>> action) {
		action.execute(outlets)
	}
}
