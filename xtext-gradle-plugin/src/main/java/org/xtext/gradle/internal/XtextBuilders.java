package org.xtext.gradle.internal;

import java.io.File;
import java.util.Set;

import org.eclipse.xtext.xbase.lib.Procedures.Procedure1;
import org.gradle.api.services.BuildService;
import org.gradle.api.services.BuildServiceParameters;
import org.xtext.gradle.internal.protocol.IncrementalXtextBuilder;

/**
 * The build service through which the tasks of a build use the Xtext builders of the daemon. Gradle closes the service
 * when the build ends, and the service then closes the builders that the build did not use. The other builders stay
 * open, so that the next build can use them too.
 */
public abstract class XtextBuilders implements BuildService<BuildServiceParameters.None>, AutoCloseable {
	public static final String NAME = "xtextBuilders";

	public XtextBuilders() {
		IncrementalXtextBuilderProvider.INSTANCE.buildStarted();
	}

	public void withBuilder(Set<String> languageSetups, String encoding, Set<File> xtextClasspath,
			Procedure1<? super IncrementalXtextBuilder> work) {
		IncrementalXtextBuilderProvider.INSTANCE.withBuilder(languageSetups, encoding, xtextClasspath, work);
	}

	@Override
	public void close() {
		IncrementalXtextBuilderProvider.INSTANCE.buildEnded();
	}
}
