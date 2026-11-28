package org.xtext.gradle.internal.builder

import org.eclipse.xtext.util.JavaVersion
import org.gradle.api.GradleException
import org.junit.Test

import static org.junit.Assert.*

class XtextJavaVersionsTest {

	@Test
	def void aVersionThatXtextKnowsIsUsedAsItIs() {
		assertEquals(JavaVersion.JAVA8, closestTo(8))
		assertEquals(JavaVersion.JAVA11, closestTo(11))
		assertEquals(JavaVersion.JAVA17, closestTo(17))
	}

	@Test
	def void theClosestOlderVersionIsUsedForAVersionThatXtextDoesNotKnow() {
		assertEquals(JavaVersion.JAVA11, closestTo(16))
		assertEquals(JavaVersion.JAVA17, closestTo(20))
	}

	@Test
	def void aVersionOlderThanAllThatXtextKnowsFails() {
		try {
			closestTo(7)
			fail
		} catch (GradleException e) {
			assertEquals("Xtext cannot generate code for Java 7. The oldest supported version is Java 8.", e.message)
		}
	}

	private def closestTo(int level) {
		XtextJavaVersions.closestTo(org.gradle.api.JavaVersion.toVersion(level))
	}
}
