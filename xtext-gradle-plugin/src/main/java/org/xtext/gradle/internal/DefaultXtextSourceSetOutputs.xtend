package org.xtext.gradle.internal

import java.util.List
import java.util.Map
import java.util.concurrent.Callable
import javax.inject.Inject
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.model.ObjectFactory
import org.gradle.api.tasks.TaskProvider
import org.xtext.gradle.Outlet
import org.xtext.gradle.XtextExtension
import org.xtext.gradle.XtextSourceSetOutputs

class DefaultXtextSourceSetOutputs implements XtextSourceSetOutputs {
	val ObjectFactory objects
	val Map<Outlet, DirectoryProperty> dirsByOutlet = newLinkedHashMap
	val ConfigurableFileCollection dirs
	TaskProvider<?> generatorTask

	@Inject
	new(XtextExtension xtext, ObjectFactory objects) {
		this.objects = objects
		dirs = objects.fileCollection.from([
			xtext.languages.map[generator.outlets].flatten.map[dir(it)].toList
		] as Callable<List<DirectoryProperty>>)
	}

	override getDirs() {
		dirs
	}

	override dir(Outlet outlet) {
		dirsByOutlet.computeIfAbsent(outlet)[objects.directoryProperty]
	}

	override generatedSources(Outlet outlet) {
		val directory = dir(outlet)
		generatorTask.map[directory.get]
	}

	def void builtBy(TaskProvider<?> generatorTask) {
		this.generatorTask = generatorTask
		dirs.builtBy(generatorTask)
	}
}
