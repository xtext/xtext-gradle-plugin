package org.xtext.gradle

import java.util.Properties

/**
 * The oldest versions of Gradle and Xtext that the plugins work with.
 */
class MinimumVersions {
	static val versions = loadVersions

	public static val GRADLE = versions.getProperty("gradle")
	public static val XTEXT = versions.getProperty("xtext")

	private static def loadVersions() {
		val versions = new Properties
		val resource = MinimumVersions.getResourceAsStream("minimum-versions.properties")
		try {
			versions.load(resource)
		} finally {
			resource.close
		}
		versions
	}
}
