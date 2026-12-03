package org.xtext.gradle.internal

import java.io.Closeable
import java.io.File
import java.net.URLClassLoader
import java.util.Collection
import java.util.List
import java.util.Map
import java.util.Set
import org.eclipse.xtend.lib.annotations.Data
import org.gradle.api.logging.Logging
import org.xtext.gradle.internal.protocol.IncrementalXtextBuilder

/**
 * Holds the builders of this JVM. Each builder is for a set of languages, an encoding and an Xtext classpath.
 * It keeps its state between builds. That makes incremental builds possible. Work that needs the same builder runs on
 * it at the same time.
 * <p>
 * When a build ends, this closes the builders that it did not use. A build that includes other builds ends when all of
 * them have ended.
 */
class IncrementalXtextBuilderProvider {
	static val LOGGER = Logging.getLogger(IncrementalXtextBuilderProvider)

	public static val INSTANCE = new IncrementalXtextBuilderProvider[languageSetups, encoding, xtextClasspath|
		createBuilder(languageSetups, encoding, xtextClasspath)
	]

	val (Set<String>, String, Set<File>)=>IncrementalXtextBuilder factory
	val Map<Key, IncrementalXtextBuilder> builders = newHashMap
	val Set<Key> usedBuilders = newHashSet
	int runningBuilds

	package new((Set<String>, String, Set<File>)=>IncrementalXtextBuilder factory) {
		this.factory = factory
	}

	/**
	 * Runs the work on the builder for the given languages, encoding and Xtext classpath. Makes the builder when there
	 * is none yet.
	 */
	def void withBuilder(Set<String> languageSetups, String encoding, Set<File> xtextClasspath,
		(IncrementalXtextBuilder)=>void work) {
		work.apply(getBuilder(languageSetups, encoding, xtextClasspath))
	}

	private synchronized def getBuilder(Set<String> languageSetups, String encoding, Set<File> xtextClasspath) {
		val key = new Key(languageSetups, encoding, xtextClasspath.map[path -> lastModified].toList)
		usedBuilders += key
		builders.computeIfAbsent(key) [
			LOGGER.info('''Creating an Xtext builder for «languageSetups» and the encoding «encoding»''')
			factory.apply(languageSetups, encoding, xtextClasspath)
		]
	}

	/**
	 * Records that a build started to use the builders.
	 */
	synchronized def void buildStarted() {
		runningBuilds++
	}

	/**
	 * Records that a build ended. Once no build is running, closes the builders that none of them used.
	 */
	synchronized def void buildEnded() {
		runningBuilds--
		if (runningBuilds == 0) {
			for (key : builders.keySet.filter[!usedBuilders.contains(it)].toList) {
				LOGGER.info('''Closing the Xtext builder for «key.languageSetups» and the encoding «key.encoding», because the last build did not use it''')
				val loader = builders.remove(key).class.classLoader
				if (loader instanceof Closeable) {
					loader.close
				}
			}
			usedBuilders.clear
		}
	}

	@Data
	private static class Key {
		Set<String> languageSetups
		String encoding
		List<Pair<String, Long>> xtextClasspath
	}

	private static def createBuilder(Set<String> languageSetups, String encoding, Set<File> xtextClasspath) {
		val loader = new BuilderClassLoader(xtextClasspath)
		val builderClass = loader.loadClass("org.xtext.gradle.internal.builder.XtextGradleBuilder")
		builderClass.getConstructor(Set, String).newInstance(languageSetups, encoding) as IncrementalXtextBuilder
	}

	/**
	 * Loads the builder together with the Xtext version of the build. The classes of the builder are part of the plugin
	 * jar. They are in a folder of their own, so that the plugin cannot load them itself. The builder shares some
	 * classes with the plugin: the protocol between both, logging and the Gradle API. It loads these from the class
	 * loader of the plugin.
	 */
	private static class BuilderClassLoader extends URLClassLoader {
		static val BUILDER_CLASSES = "xtext-gradle-builder/"

		new(Collection<File> xtextClasspath) {
			super(xtextClasspath.map[toURI.toURL], new FilteringClassLoader(IncrementalXtextBuilderProvider.classLoader,
				#["org.gradle", "org.apache.log4j", "org.slf4j", "org.xtext.gradle.internal.protocol"]))
		}

		override protected findClass(String name) throws ClassNotFoundException {
			val classFile = IncrementalXtextBuilderProvider.classLoader.getResource(BUILDER_CLASSES + name.replace('.', '/') + ".class")
			if (classFile === null) {
				return super.findClass(name)
			}
			val bytes = classFile.openStream.readAllBytes
			defineClass(name, bytes, 0, bytes.length)
		}
	}
}
