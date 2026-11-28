package org.xtext.gradle.internal.protocol;

import java.io.File;
import java.util.Map;
import java.util.Set;

import org.gradle.api.logging.Logger;

import com.google.common.collect.Maps;
import com.google.common.collect.Sets;

public class GradleBuildRequest {
	private Logger logger;
	private String containerHandle;
	private File projectDir;
	private String projectName;
	private boolean incremental;
	private String indexVersionOfGeneratedCode;
	private String nextIndexVersion;
	private final Set<File> allFiles = Sets.newHashSet();
	private final Set<File> dirtyFiles = Sets.newHashSet();
	private final Set<File> deletedFiles = Sets.newHashSet();
	private final Set<File> allClasspathEntries = Sets.newHashSet();
	private final Set<File> dirtyClasspathEntries = Sets.newHashSet();
	private final Set<File> sourceFolders = Sets.newHashSet();
	private final Map<String, GradleGeneratorConfig> generatorConfigsByLanguage = Maps.newHashMap();
	private final Map<String, Map<String, String>> preferencesByLanguage = Maps.newHashMap();
	private File classesDir;
	private File javaHome;
	private Integer javaRelease;

	public boolean isIncremental() {
		return incremental;
	}

	public void setIncremental(boolean incremental) {
		this.incremental = incremental;
	}

	/**
	 * Names the state of the index that the code on disk was generated from. It is null when that is not known.
	 */
	public String getIndexVersionOfGeneratedCode() {
		return indexVersionOfGeneratedCode;
	}

	public void setIndexVersionOfGeneratedCode(String indexVersionOfGeneratedCode) {
		this.indexVersionOfGeneratedCode = indexVersionOfGeneratedCode;
	}

	/**
	 * The name that the state of the index gets when this build succeeds.
	 */
	public String getNextIndexVersion() {
		return nextIndexVersion;
	}

	public void setNextIndexVersion(String nextIndexVersion) {
		this.nextIndexVersion = nextIndexVersion;
	}

	public Set<File> getAllFiles() {
		return allFiles;
	}

	public Set<File> getAllClasspathEntries() {
		return allClasspathEntries;
	}

	public Set<File> getDirtyClasspathEntries() {
		return dirtyClasspathEntries;
	}

	public Set<File> getDirtyFiles() {
		return dirtyFiles;
	}

	public Set<File> getDeletedFiles() {
		return deletedFiles;
	}

	public Set<File> getSourceFolders() {
		return sourceFolders;
	}

	public File getClassesDir() {
		return classesDir;
	}

	public void setClassesDir(File classesDir) {
		this.classesDir = classesDir;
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

	public String getContainerHandle() {
		return containerHandle;
	}

	public void setContainerHandle(String containerHandle) {
		this.containerHandle = containerHandle;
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
