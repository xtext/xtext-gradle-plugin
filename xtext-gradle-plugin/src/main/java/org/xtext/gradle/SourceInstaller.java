package org.xtext.gradle;

/**
 * The ways in which a debugger finds the source files of a language from its compiled classes.
 */
public enum SourceInstaller {

	/**
	 * The class files name the source file of the language instead of the generated Java file.
	 */
	PRIMARY,

	/**
	 * The class files name the generated Java file and contain a source map (JSR-45) to the source file of the
	 * language.
	 */
	SMAP

}
