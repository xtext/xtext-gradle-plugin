package org.xtext.gradle.internal.builder;

import org.eclipse.xtext.build.IndexState;

/**
 * What a build leaves for the next one: the index of the sources and of the files generated from them, and the classes
 * on the classpath that the sources refer to.
 */
record BuildState(IndexState index, ClasspathSnapshot classpath) {
}
