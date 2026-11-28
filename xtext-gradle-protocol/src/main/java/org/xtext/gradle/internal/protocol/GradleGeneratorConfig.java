package org.xtext.gradle.internal.protocol;

import java.util.Set;

import com.google.common.collect.Sets;

public class GradleGeneratorConfig {
	private boolean generateSyntheticSuppressWarnings = true;
	private boolean generateGeneratedAnnotation = false;
	private boolean includeDateInGeneratedAnnotation = false;
	private String generatedAnnotationComment;
	private int javaSourceLevel;
	private Set<GradleOutputConfig> outputConfigs = Sets.newHashSet();

	public boolean isGenerateSyntheticSuppressWarnings() {
		return generateSyntheticSuppressWarnings;
	}

	public void setGenerateSyntheticSuppressWarnings(boolean generateSyntheticSuppressWarnings) {
		this.generateSyntheticSuppressWarnings = generateSyntheticSuppressWarnings;
	}

	public boolean isGenerateGeneratedAnnotation() {
		return generateGeneratedAnnotation;
	}

	public void setGenerateGeneratedAnnotation(boolean generateGeneratedAnnotation) {
		this.generateGeneratedAnnotation = generateGeneratedAnnotation;
	}

	public boolean isIncludeDateInGeneratedAnnotation() {
		return includeDateInGeneratedAnnotation;
	}

	public void setIncludeDateInGeneratedAnnotation(boolean includeDateInGeneratedAnnotation) {
		this.includeDateInGeneratedAnnotation = includeDateInGeneratedAnnotation;
	}

	public String getGeneratedAnnotationComment() {
		return generatedAnnotationComment;
	}

	public void setGeneratedAnnotationComment(String generatedAnnotationComment) {
		this.generatedAnnotationComment = generatedAnnotationComment;
	}

	/**
	 * The major version of Java that the generated code is for, like 17.
	 */
	public int getJavaSourceLevel() {
		return javaSourceLevel;
	}

	public void setJavaSourceLevel(int javaSourceLevel) {
		this.javaSourceLevel = javaSourceLevel;
	}

	public Set<GradleOutputConfig> getOutputConfigs() {
		return outputConfigs;
	}

	public void setOutputConfigs(Set<GradleOutputConfig> outputConfigs) {
		this.outputConfigs = outputConfigs;
	}
}
