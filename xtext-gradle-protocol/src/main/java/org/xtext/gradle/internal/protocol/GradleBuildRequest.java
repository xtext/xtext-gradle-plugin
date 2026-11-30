package org.xtext.gradle.internal.protocol;

import java.io.File;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Set;

import org.gradle.api.logging.Logger;

import com.google.common.collect.Maps;
import com.google.common.collect.Sets;

public class GradleBuildRequest {
	private Logger logger;
	private File projectDir;
	private String projectName;
	private boolean incremental;
	private boolean classpathChanged;
	private File indexFile;
	private File temporaryDir;
	private final Set<File> allFiles = Sets.newHashSet();
	private final Set<File> dirtyFiles = Sets.newHashSet();
	private final List<File> allClasspathEntries = new ArrayList<>();
	private final List<File> annotationProcessorPath = new ArrayList<>();
	private final List<File> allModelpathEntries = new ArrayList<>();
	private final Set<String> modelpathFileExtensions = Sets.newHashSet();
	private final Set<File> sourceFolders = Sets.newHashSet();
	private final Map<String, GradleGeneratorConfig> generatorConfigsByLanguage = Maps.newHashMap();
	private final Map<String, Map<String, String>> preferencesByLanguage = Maps.newHashMap();
	private File javaHome;
	private Integer javaRelease;

	public boolean isIncremental() {
		return incremental;
	}

	public void setIncremental(boolean incremental) {
		this.incremental = incremental;
	}

	/**
	 * Whether a library on the classpath changed since the last successful build.
	 */
	public boolean isClasspathChanged() {
		return classpathChanged;
	}

	public void setClasspathChanged(boolean classpathChanged) {
		this.classpathChanged = classpathChanged;
	}

	/**
	 * Where the index of the files and of the code generated from them is kept between builds.
	 */
	public File getIndexFile() {
		return indexFile;
	}

	public void setIndexFile(File indexFile) {
		this.indexFile = indexFile;
	}

	/**
	 * Where the builder can keep files while it builds.
	 */
	public File getTemporaryDir() {
		return temporaryDir;
	}

	public void setTemporaryDir(File temporaryDir) {
		this.temporaryDir = temporaryDir;
	}

	public Set<File> getAllFiles() {
		return allFiles;
	}

	/**
	 * The libraries that provide the Java types that the files can refer to.
	 */
	public List<File> getAllClasspathEntries() {
		return allClasspathEntries;
	}

	/**
	 * The libraries with the active annotations that the files use, together with the libraries that these need to run.
	 */
	public List<File> getAnnotationProcessorPath() {
		return annotationProcessorPath;
	}

	/**
	 * The folders and archives with the models that the files can refer to. Xtext searches them in this order.
	 */
	public List<File> getAllModelpathEntries() {
		return allModelpathEntries;
	}

	/**
	 * The extensions of the files that are read from the model path.
	 */
	public Set<String> getModelpathFileExtensions() {
		return modelpathFileExtensions;
	}

	public Set<File> getDirtyFiles() {
		return dirtyFiles;
	}

	public Set<File> getSourceFolders() {
		return sourceFolders;
	}

	/**
	 * The JDK whose classes the files can refer to, like the Java compiler of the generated code. Without it, these are
	 * the classes of the JDK that runs the build.
	 */
	public File getJavaHome() {
		return javaHome;
	}

	public void setJavaHome(File javaHome) {
		this.javaHome = javaHome;
	}

	/**
	 * The older release of the Java platform whose classes the files can refer to instead of those of the JDK, like the
	 * release option of the Java compiler.
	 */
	public Integer getJavaRelease() {
		return javaRelease;
	}

	public void setJavaRelease(Integer javaRelease) {
		this.javaRelease = javaRelease;
	}

	public File getProjectDir() {
		return projectDir;
	}

	public void setProjectDir(File projectDir) {
		this.projectDir = projectDir;
	}

	public String getProjectName() {
		return projectName;
	}

	public void setProjectName(String projectName) {
		this.projectName = projectName;
	}

	public Logger getLogger() {
		return logger;
	}

	public void setLogger(Logger logger) {
		this.logger = logger;
	}

	public Map<String, GradleGeneratorConfig> getGeneratorConfigsByLanguage() {
		return generatorConfigsByLanguage;
	}

	public Map<String, Map<String, String>> getPreferencesByLanguage() {
		return preferencesByLanguage;
	}
}
