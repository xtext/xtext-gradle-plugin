package org.xtext.gradle.internal.protocol;

public interface IncrementalXtextBuilder {
	void build(GradleBuildRequest request);
	void installDebugInfo(GradleInstallDebugInfoRequest request);
	void format(GradleFormatRequest request);
}
