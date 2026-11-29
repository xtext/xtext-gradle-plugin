package org.xtext.gradle.internal.protocol;

import java.io.File;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * A request to the builder to install the debug information of Xtext languages into class files.
 */
public class GradleInstallDebugInfoRequest {

	private Map<File, File> javaFileByClassFile = new LinkedHashMap<>();
	private Map<String, GradleSourceInstallerConfig> sourceInstallerByFileExtension = new HashMap<>();

	/**
	 * The class files to install into, each with the generated Java file that it was compiled from.
	 */
	public Map<File, File> getJavaFileByClassFile() {
		return javaFileByClassFile;
	}

	public void setJavaFileByClassFile(Map<File, File> javaFileByClassFile) {
		this.javaFileByClassFile = javaFileByClassFile;
	}

	public Map<String, GradleSourceInstallerConfig> getSourceInstallerByFileExtension() {
		return sourceInstallerByFileExtension;
	}

	public void setSourceInstallerByFileExtension(Map<String, GradleSourceInstallerConfig> sourceInstallerByFileExtension) {
		this.sourceInstallerByFileExtension = sourceInstallerByFileExtension;
	}

	public static class GradleSourceInstallerConfig {
		private boolean primarySource;
		private boolean hideSyntheticVariables;

		/**
		 * Whether the language becomes the primary source of the class, instead of a source map next to the Java source.
		 */
		public boolean isPrimarySource() {
			return primarySource;
		}

		public void setPrimarySource(boolean primarySource) {
			this.primarySource = primarySource;
		}

		public boolean isHideSyntheticVariables() {
			return hideSyntheticVariables;
		}

		public void setHideSyntheticVariables(boolean hideSyntheticVariables) {
			this.hideSyntheticVariables = hideSyntheticVariables;
		}
	}
}
