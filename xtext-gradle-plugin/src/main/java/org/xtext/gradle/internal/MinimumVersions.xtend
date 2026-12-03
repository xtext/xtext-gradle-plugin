package org.xtext.gradle.internal

import java.util.List
import java.util.Properties
import java.util.regex.Pattern

/**
 * The oldest versions of Gradle and Xtext that the plugins work with.
 */
class MinimumVersions {
	static val versions = loadVersions

	public static val GRADLE = versions.getProperty("gradle")
	public static val XTEXT = versions.getProperty("xtext")

	static val NUMBERS = Pattern.compile("(\\d+)\\.(\\d+)(?:\\.(\\d+))?")

	/**
	 * Compares only the leading numbers of the version and ignores qualifiers like "M1" or "-SNAPSHOT".
	 */
	static def boolean isSupportedXtextVersion(String version) {
		val numbers = numbersOf(version)
		val minimum = numbersOf(XTEXT)
		for (i : 0 ..< numbers.size) {
			if (numbers.get(i) != minimum.get(i)) {
				return numbers.get(i) > minimum.get(i)
			}
		}
		true
	}

	private static def List<Integer> numbersOf(String version) {
		val matcher = NUMBERS.matcher(version)
		if (!matcher.find) {
			return emptyList
		}
		(1 .. 3).map[Integer.parseInt(matcher.group(it) ?: "0")].toList
	}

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
