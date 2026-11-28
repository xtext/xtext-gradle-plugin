package org.xtext.gradle.internal.protocol;

public interface IncrementalXtextBuilder {
	GradleBuildResponse build(GradleBuildRequest request);
	void installDebugInfo(GradleInstallDebugInfoRequest request);
}
