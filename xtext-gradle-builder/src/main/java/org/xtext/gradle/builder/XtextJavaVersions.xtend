package org.xtext.gradle.builder

import org.eclipse.xtext.util.JavaVersion

/**
 * Xtext only supports some of the Java versions. This uses the closest one that is not newer than the requested one.
 */
class XtextJavaVersions {

	static def JavaVersion closestTo(org.gradle.api.JavaVersion requested) {
		val requestedLevel = Integer.parseInt(requested.majorVersion)
		val known = JavaVersion.values.sortBy[level]
		known.findLast[level <= requestedLevel]
	}

	private static def getLevel(JavaVersion version) {
		Integer.parseInt(version.qualifier.replaceFirst("^1\\.", ""))
	}
}
