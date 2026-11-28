package org.xtext.gradle.internal

/**
 * Identifies the libraries that are released together with Xtext and that every user of an Xtext language depends on.
 */
class XtextLibraries {

	/**
	 * The version of Xtext that the given module belongs to, or null if the module is not one of these libraries.
	 */
	static def String xtextVersionOf(String group, String module, String version) {
		if (group == "org.eclipse.xtext" && (module == "org.eclipse.xtext" || module.startsWith("org.eclipse.xtext.xbase.lib"))) {
			version
		}
	}
}
