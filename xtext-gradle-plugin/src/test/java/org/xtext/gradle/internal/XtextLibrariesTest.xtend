package org.xtext.gradle.internal

import org.junit.Test

import static org.junit.Assert.*

class XtextLibrariesTest {

	@Test
	def void theXtextRuntimeTellsTheVersion() {
		assertEquals("2.40.0", XtextLibraries.xtextVersionOf("org.eclipse.xtext", "org.eclipse.xtext", "2.40.0"))
	}

	@Test
	def void theXbaseLibrariesTellTheVersion() {
		assertEquals("2.40.0", XtextLibraries.xtextVersionOf("org.eclipse.xtext", "org.eclipse.xtext.xbase.lib", "2.40.0"))
		assertEquals("2.41.0.M1", XtextLibraries.xtextVersionOf("org.eclipse.xtext", "org.eclipse.xtext.xbase.lib.slim", "2.41.0.M1"))
		assertEquals("2.41.0-SNAPSHOT", XtextLibraries.xtextVersionOf("org.eclipse.xtext", "org.eclipse.xtext.xbase.lib.gwt", "2.41.0-SNAPSHOT"))
	}

	@Test
	def void otherModulesDoNotTellTheVersion() {
		assertNull(XtextLibraries.xtextVersionOf("com.google.guava", "guava", "33.5.0-jre"))
		assertNull(XtextLibraries.xtextVersionOf("org.eclipse.xtext", "org.eclipse.xtext.testlang", "1.0"))
		assertNull(XtextLibraries.xtextVersionOf("com.example", "org.eclipse.xtext", "1.0"))
	}
}
