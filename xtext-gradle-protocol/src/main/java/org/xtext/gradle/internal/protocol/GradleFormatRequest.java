package org.xtext.gradle.internal.protocol;

import java.io.File;
import java.util.HashSet;
import java.util.Set;

/**
 * Asks the builder to organize the imports of some files and to format them. The builder reads all files of the
 * request the way it does for a build, so that it can resolve what the formatted files refer to.
 */
public class GradleFormatRequest extends GradleBuildRequest {
	private final Set<File> filesToFormat = new HashSet<>();
	private File outputDirectory;

	public Set<File> getFilesToFormat() {
		return filesToFormat;
	}

	/**
	 * Where the builder writes the formatted version of each file that formatting changes, at the path of the file
	 * relative to the project.
	 */
	public File getOutputDirectory() {
		return outputDirectory;
	}

	public void setOutputDirectory(File outputDirectory) {
		this.outputDirectory = outputDirectory;
	}
}
