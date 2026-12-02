package org.xtext.gradle.internal.builder;

import org.eclipse.xtext.build.IndexState;

/**
 * What a build leaves for the next one. It has the index of the sources and of the files generated from them. It
 * also has the classes on the classpath that the sources refer to and what the models on the model path exported.
 */
record BuildState(IndexState index, ClasspathSnapshot classpath, ModelpathSnapshot modelpath) {
}
