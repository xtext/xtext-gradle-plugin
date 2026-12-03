package org.xtext.gradle.tasks;

import java.util.List
import org.gradle.api.file.RegularFileProperty
import org.gradle.api.tasks.CacheableTask
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.OutputDirectories
import org.gradle.api.tasks.OutputFile
import org.gradle.api.tasks.TaskAction
import org.gradle.work.ChangeType
import org.gradle.work.InputChanges
import org.xtext.gradle.internal.protocol.GradleBuildRequest

/**
 * Validates the files of Xtext languages and generates code from them.
 */
@CacheableTask
abstract class XtextGenerate extends XtextSourceTask {

	new() {
		indexFile.convention(project.layout.buildDirectory.file('''tmp/«name»/xtext-index'''))
		outputs.cacheIf("an outlet that generates files only once is not an output of the task") [
			!languages.exists[outlets.exists[!cleanAutomatically.get]]
		]
	}

	/**
	 * The Xtext index of the sources and of the code generated from them. Each run of the task reads it, so that it
	 * does not have to generate everything again. This includes runs after the outputs of this task came from the
	 * build cache.
	 */
	@OutputFile
	abstract def RegularFileProperty getIndexFile()

	/**
	 * The folders of the outlets, relative to the project. The index stores the generated files relative to the
	 * project. So Gradle only uses code from the build cache when the outlets are in the same folders.
	 */
	@Input
	def List<String> getOutletFolders() {
		languages.map[outlets].flatten.map[directory.get.asFile.relativeToProject].toList
	}

	@OutputDirectories
	def getOutputDirectories() {
		languages.map[outlets].flatten.filter[cleanAutomatically.get].map[directory].toList
	}

	@TaskAction
	def generate(InputChanges inputs) {
		withBuilder[build(createBuildRequest(inputs))]
	}

	private def createBuildRequest(InputChanges inputs) {
		val request = new GradleBuildRequest
		describeSources(request)
		request.indexFile = indexFile.get.asFile
		request.temporaryDir = temporaryDir
		request.incremental = options.incremental.get && inputs.incremental
		request.classpathChanged = !inputs.getFileChanges(classpath).empty
		inputs.getFileChanges(sources).filter[changeType != ChangeType.REMOVED].forEach[request.dirtyFiles += file]
		request
	}
}
