package org.xtext.gradle.internal

import org.junit.Test

import static org.junit.Assert.*

class MinimumVersionsTest {

	@Test
	def void theMinimumVersionAndNewerOnesAreSupported() {
		assertTrue(MinimumVersions.isSupportedXtextVersion(MinimumVersions.XTEXT))
		assertTrue(MinimumVersions.isSupportedXtextVersion("99.0.0"))
	}

	@Test
	def void olderVersionsAreNotSupported() {
		assertFalse(MinimumVersions.isSupportedXtextVersion("1.0.0"))
	}

	@Test
	def void numbersAreNotComparedAsText() {
		assertFalse(MinimumVersions.isSupportedXtextVersion("2.9.0"))
	}

	@Test
	def void qualifiersAreIgnored() {
		assertTrue(MinimumVersions.isSupportedXtextVersion(MinimumVersions.XTEXT + ".M1"))
		assertTrue(MinimumVersions.isSupportedXtextVersion(MinimumVersions.XTEXT + "-SNAPSHOT"))
		assertTrue(MinimumVersions.isSupportedXtextVersion("v" + MinimumVersions.XTEXT + "-1234"))
	}
}
