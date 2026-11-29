package org.xtext.gradle

import org.gradle.api.Action
import org.gradle.api.Named
import org.gradle.api.file.SourceDirectorySet

/**
 * A group of source directories that the Xtext languages of a project are applied to,
 * together with the directories that their code is generated into.
 */
interface XtextSourceSet extends Named {

	/**
	 * The directories with the files of the languages and with everything those files refer to, for example Java sources.
	 */
	def SourceDirectorySet getSources()

	def void sources(Action<? super SourceDirectorySet> action)

	def XtextSourceSetOutputs getOutput()

	def void output(Action<? super XtextSourceSetOutputs> action)

	/**
	 * The name of the task that generates the code of this source set.
	 */
	def String getGeneratorTaskName()

	/**
	 * The name of the configuration that holds Xtext and the languages for this source set.
	 * It is xtextTooling for the main source set. For the other source sets, the name of the source set comes first,
	 * as in testXtextTooling.
	 */
	def String getToolingConfigurationName()

	/**
	 * The name of the configuration with the projects and libraries whose models this source set can refer to.
	 * It is xtextModels for the main source set. For the other source sets, the name of the source set comes first,
	 * as in testXtextModels.
	 */
	def String getModelsConfigurationName()
}
