package org.xtext.gradle.internal.builder

import org.eclipse.xtext.util.JavaVersion
import org.gradle.api.GradleException

/**
 * Xtext only supports some of the Java versions. This uses the closest one that is not newer than the requested one.
 */
class XtextJavaVersions {

	static def JavaVersion closestTo(org.gradle.api.JavaVersion requested) {
		val requestedLevel = Integer.parseInt(requested.majorVersion)
		val known = JavaVersion.values.sortBy[level]
		val closest = known.findLast[level <= requestedLevel]
		if (closest === null) {
			throw new GradleException('''Xtext cannot generate code for Java «requestedLevel». The oldest supported version is Java «known.head.level».''')
		}
		closest
	}

	private static def getLevel(JavaVersion version) {
		Integer.parseInt(version.qualifier.replaceFirst("^1\\.", ""))
	}
}
