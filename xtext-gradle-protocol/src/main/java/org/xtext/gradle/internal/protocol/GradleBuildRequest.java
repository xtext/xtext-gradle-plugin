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
	private final List<File> allModelpathEntries = new ArrayList<>();
	private final Set<File> dirtyModelpathEntries = Sets.newHashSet();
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

	/**
	 * The libraries that provide the Java types that the files can refer to.
	 */
	public Set<File> getAllClasspathEntries() {
		return allClasspathEntries;
	}

	/**
	 * The folders and archives with the models that the files can refer to. Xtext searches them in this order.
	 */
	public List<File> getAllModelpathEntries() {
		return allModelpathEntries;
	}

	public Set<File> getDirtyModelpathEntries() {
		return dirtyModelpathEntries;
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

	public Set<File> getDeletedFiles() {
		return deletedFiles;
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
