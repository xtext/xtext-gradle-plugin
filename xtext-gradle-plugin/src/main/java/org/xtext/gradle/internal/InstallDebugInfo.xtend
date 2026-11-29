package org.xtext.gradle.internal

import com.google.common.io.Files
import java.io.File
import java.util.List
import java.util.Map
import java.util.Set
import java.util.regex.Pattern
import org.eclipse.xtend.lib.annotations.FinalFieldsConstructor
import org.gradle.api.Action
import org.gradle.api.Task
import org.gradle.api.file.FileCollection
import org.gradle.api.provider.Provider
import org.gradle.api.tasks.compile.AbstractCompile
import org.xtext.gradle.SourceInstaller
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest.GradleSourceInstallerConfig

/**
 * Installs the debug information of Xtext languages into the class files of a compile task.
 * A class file gets it when the generated Java file it was compiled from has a trace. It processes two kinds of class
 * files:
 * <ul>
 * <li>Those that the compiler wrote in this run.
 * <li>Those that are older than the trace of their Java file. Their debug information comes from an earlier version of
 * the source. Only a source map can be installed again, so this is limited to {@link SourceInstaller#SMAP}.
 * </ul>
 * The trace of a class changes without its Java code when lines of the source move. The compile task does not run for
 * that. The class keeps its old line numbers until the task runs for another reason. With a primary source, it keeps
 * them until the compiler writes the class again. The line numbers of a class file can only be replaced once.
 */
@FinalFieldsConstructor
class InstallDebugInfo implements Action<Task> {
	static val TRACE = Pattern.compile("\\.(.+)\\.java\\._trace")

	val Provider<List<DebugInfoSettings>> languages
	val Provider<Set<String>> languageSetups
	val Provider<String> encoding
	val FileCollection xtextClasspath
	val FileCollection mainSources

	override execute(Task compile) {
		val languages = languages.get
		if (languages.empty || mainSources.empty) {
			return
		}
		val classesDirectory = (compile as AbstractCompile).destinationDirectory.get.asFile
		val javaDirectories = languages.map[javaDirectories].flatten.toSet
		val javaFiles = <File, File>newLinkedHashMap
		for (classFile : classFilesWrittenSince(classesDirectory, CompilationStart.of(compile))) {
			val javaFile = generatedJavaFile(classFile, classesDirectory, javaDirectories)
			if (javaFile !== null) {
				javaFiles.put(classFile, javaFile)
			}
		}
		javaFiles.putAll(classFilesOlderThanTheirTrace(classesDirectory, languages.filter[sourceInstaller == SourceInstaller.SMAP]))
		if (javaFiles.empty) {
			return
		}
		val request = new GradleInstallDebugInfoRequest => [
			javaFileByClassFile = javaFiles
			for (language : languages) {
				val installer = new GradleSourceInstallerConfig => [
					primarySource = language.sourceInstaller == SourceInstaller.PRIMARY
					hideSyntheticVariables = language.hideSyntheticVariables
				]
				language.fileExtensions.forEach[fileExtension|sourceInstallerByFileExtension.put(fileExtension, installer)]
			}
		]
		val builder = IncrementalXtextBuilderProvider.getBuilder(
			languageSetups.get,
			encoding.get,
			xtextClasspath.files
		)
		builder.installDebugInfo(request)
	}

	private def Iterable<File> classFilesWrittenSince(File classesDirectory, long time) {
		classesDirectory.allFiles.filter[name.endsWith(".class") && lastModified >= time]
	}

	/**
	 * The generated Java file that a class was compiled from, when that file has a trace. A nested class comes from the
	 * Java file of its top-level class.
	 */
	private def File generatedJavaFile(File classFile, File classesDirectory, Iterable<File> javaDirectories) {
		val packagePath = classesDirectory.toPath.relativize(classFile.parentFile.toPath)
		val className = classFile.name.substring(0, classFile.name.length - ".class".length).split("\\$").head
		javaDirectories.map[toPath.resolve(packagePath).resolve(className + ".java").toFile].findFirst[
			new File(parentFile, "." + name + "._trace").exists
		]
	}

	/**
	 * The class files that are older than the trace of the Java file they were compiled from, with that Java file.
	 */
	private def Map<File, File> classFilesOlderThanTheirTrace(File classesDirectory, Iterable<DebugInfoSettings> languages) {
		val javaFiles = <File, File>newLinkedHashMap
		for (javaDirectory : languages.map[javaDirectories].flatten) {
			for (trace : javaDirectory.allFiles) {
				val packagePath = javaDirectory.toPath.relativize(trace.parentFile.toPath)
				javaFiles.putAll(classFilesOlderThan(trace, classesDirectory.toPath.resolve(packagePath).toFile))
			}
		}
		javaFiles
	}

	/**
	 * The trace of A.java is the file .A.java._trace. It describes A.class and the classes that are nested in A.
	 */
	private def Map<File, File> classFilesOlderThan(File trace, File packageDirectory) {
		val traceName = TRACE.matcher(trace.name)
		if (!traceName.matches) {
			return emptyMap
		}
		val className = traceName.group(1)
		val topLevelClass = new File(packageDirectory, className + ".class")
		if (!topLevelClass.exists || topLevelClass.lastModified >= trace.lastModified) {
			return emptyMap
		}
		val javaFile = new File(trace.parentFile, className + ".java")
		packageDirectory.listFiles.filter[name == topLevelClass.name || name.startsWith(className + "$") && name.endsWith(".class")].toMap([it], [javaFile])
	}

	private def Iterable<File> allFiles(File directory) {
		Files.fileTraverser.depthFirstPreOrder(directory)
	}
}
