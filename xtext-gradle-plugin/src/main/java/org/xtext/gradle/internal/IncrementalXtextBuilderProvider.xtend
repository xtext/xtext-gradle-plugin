package org.xtext.gradle.internal

import com.google.common.io.Files
import com.google.common.io.Resources
import java.io.Closeable
import java.io.File
import java.net.URLClassLoader
import java.util.List
import java.util.Map
import java.util.ServiceLoader
import java.util.Set
import org.eclipse.xtend.lib.annotations.Data
import org.gradle.api.logging.Logging
import org.xtext.gradle.internal.protocol.IncrementalXtextBuilder
import org.xtext.gradle.internal.protocol.IncrementalXtextBuilderFactory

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

	static val builderJar = {
		val jar = File.createTempFile("xtext-gradle-builder", "jar")
		jar.deleteOnExit
		Resources.asByteSource(IncrementalXtextBuilderProvider.classLoader.getResource("xtext-gradle-builder.jar")).copyTo(
			Files.asByteSink(jar))
		jar
	}

	public static val INSTANCE = new IncrementalXtextBuilderProvider[languageSetups, encoding, xtextClasspath|
		createBuilder(languageSetups, encoding, (xtextClasspath + #[builderJar]).toSet)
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

	private static def createBuilder(Set<String> languageSetups, String encoding, Set<File> builderClasspath) {
		val loader = ServiceLoader.load(IncrementalXtextBuilderFactory, getBuilderClassLoader(builderClasspath))
		val providers = loader.iterator
		if (!providers.hasNext) {
			throw new IllegalStateException('''No «IncrementalXtextBuilderFactory.name» found on the classpath''')
		}
		providers.next.get(languageSetups, encoding)
	}

	private static def getBuilderClassLoader(Set<File> builderClasspath) {
		val parent = IncrementalXtextBuilderProvider.classLoader
		val filtered = new FilteringClassLoader(parent,
			#["org.gradle", "org.apache.log4j", "org.slf4j", "org.xtext.gradle"])
		new URLClassLoader(builderClasspath.map[toURI.toURL], filtered)
	}
}
