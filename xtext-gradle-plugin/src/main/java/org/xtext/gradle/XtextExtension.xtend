package org.xtext.gradle;

import java.io.File
import java.util.Map
import java.util.regex.Pattern
import javax.inject.Inject
import org.eclipse.xtend.lib.annotations.Accessors
import org.gradle.api.Action
import org.gradle.api.Named
import org.gradle.api.NamedDomainObjectContainer
import org.gradle.api.file.FileCollection
import org.gradle.api.model.ObjectFactory
import org.gradle.api.provider.MapProperty
import org.gradle.api.provider.Property
import org.gradle.api.provider.SetProperty
import org.gradle.api.tasks.Nested
import org.xtext.gradle.internal.DefaultXtextSourceSet

abstract class XtextExtension {
	static val LIB_PATTERN = Pattern.compile("org\\.eclipse\\.xtext(\\.xbase\\.lib.*?)?-(.*)\\.jar")

	abstract def Property<String> getVersion()

	@Accessors val NamedDomainObjectContainer<XtextSourceSet> sourceSets

	abstract def NamedDomainObjectContainer<Language> getLanguages();

	@Inject
	new(ObjectFactory factory) {
		sourceSets = factory.domainObjectContainer(XtextSourceSet) [ name |
			factory.newInstance(DefaultXtextSourceSet, name, this)
		]
	}

	def sourceSets(Action<? super NamedDomainObjectContainer<XtextSourceSet>> configureAction) {
		configureAction.execute(sourceSets)
	}

	def languages(Action<? super NamedDomainObjectContainer<Language>> configureAction) {
		configureAction.execute(languages)
	}

	def String getXtextVersion(FileCollection classpath) {
		val version = version.orNull
		if (version !== null)
			return version
		for (file : classpath) {
			val match = getXtextVersion(file)
			if (match !== null) {
				return match
			}
		}
		return null
	}

	package static def String getXtextVersion(File library) {
		val matcher = LIB_PATTERN.matcher(library.name)
		if (matcher.matches) {
			return matcher.group(2)
		}
	}
}

abstract class Language implements Named {

	abstract def Property<String> getQualifiedName()

	abstract def SetProperty<String> getFileExtensions()

	abstract def Property<String> getSetup()

	@Nested abstract def GeneratorConfig getGenerator()

	@Nested abstract def DebuggerConfig getDebugger()

	@Nested abstract def ValidatorConfig getValidator()

	abstract def MapProperty<String, String> getPreferences()

	def generator(Action<? super GeneratorConfig> action) {
		action.execute(generator)
	}

	def debugger(Action<? super DebuggerConfig> action) {
		action.execute(debugger)
	}

	def validator(Action<? super ValidatorConfig> action) {
		action.execute(validator)
	}

	/**
	 * Adds the given preferences and converts values that are not strings with toString().
	 */
	def preferences(Map<String, ?> preferences) {
		preferences.forEach[key, value|this.preferences.put(key, String.valueOf(value))]
	}
}

abstract class GeneratorConfig {
	abstract def Property<Boolean> getSuppressWarningsAnnotation()

	/**
	 * The Java version of the generated code, for example 17.
	 * By default each source set uses the version that its Java compiler is set to.
	 */
	abstract def Property<Integer> getJavaSourceLevel()

	@Nested abstract def GeneratedAnnotationOptions getGeneratedAnnotation()
	abstract def NamedDomainObjectContainer<Outlet> getOutlets()

	def outlets(Action<? super NamedDomainObjectContainer<Outlet>> action) {
		action.execute(outlets)
	}

	def getOutlet() {
		outlets.maybeCreate(Outlet.DEFAULT_OUTLET)
	}

	def outlet(Action<? super Outlet> action) {
		action.execute(outlet)
	}

	def generatedAnnotation(Action<? super GeneratedAnnotationOptions> action) {
		action.execute(generatedAnnotation)
	}

}

abstract class GeneratedAnnotationOptions {
	abstract def Property<Boolean> getActive()
	abstract def Property<Boolean> getIncludeDate()
	abstract def Property<String> getComment()
}

abstract class DebuggerConfig {
	abstract def Property<SourceInstaller> getSourceInstaller()
	abstract def Property<Boolean> getHideSyntheticVariables()
}

abstract class ValidatorConfig {
	abstract def MapProperty<String, IssueSeverity> getSeverities()

	def void error(String code) {
		severities.put(code, IssueSeverity.ERROR)
	}

	def void warning(String code) {
		severities.put(code, IssueSeverity.WARNING)
	}

	def void info(String code) {
		severities.put(code, IssueSeverity.INFO)
	}

	def void ignore(String code) {
		severities.put(code, IssueSeverity.IGNORE)
	}
}

abstract class Outlet implements Named {
	public static val DEFAULT_OUTLET = "DEFAULT_OUTPUT"

	/**
	 * Whether the outlet generates Java code. The Java compiler of the source set then compiles it.
	 */
	abstract def Property<Boolean>  getProducesJava()

	/**
	 * Whether the outlet generates resources. Gradle then processes them with the resources of the source set.
	 */
	abstract def Property<Boolean>  getProducesResources()

	abstract def Property<Boolean>  getCleanAutomatically()
}
