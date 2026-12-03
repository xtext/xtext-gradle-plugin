package org.xtext.gradle.internal

import java.io.File
import java.util.List
import java.util.Set
import java.util.concurrent.CountDownLatch
import org.junit.Test
import org.xtext.gradle.internal.protocol.GradleBuildRequest
import org.xtext.gradle.internal.protocol.GradleFormatRequest
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest
import org.xtext.gradle.internal.protocol.IncrementalXtextBuilder

import static org.junit.Assert.*

class IncrementalXtextBuilderProviderTest {

	val List<String> created = newArrayList
	val provider = new IncrementalXtextBuilderProvider[Set<String> languageSetups, String encoding, Set<File> xtextClasspath|
		synchronized (created) {
			created += languageSetups.head
		}
		new FakeBuilder
	]

	@Test
	def void theBuildersOfABuildAreKeptForTheNextBuild() {
		build("a", "b")
		build("a", "b")

		assertEquals(#["a", "b"], created)
	}

	@Test
	def void aBuilderThatABuildDidNotUseIsClosedWhenTheBuildEnds() {
		build("a", "b")
		build("a")
		build("a", "b")

		assertEquals(#["a", "b", "b"], created)
	}

	@Test
	def void buildersAreClosedOnlyWhenAllIncludedBuildsHaveEnded() {
		build("c")

		provider.buildStarted
		provider.buildStarted
		run("a")[]
		provider.buildEnded
		run("b")[]
		provider.buildEnded

		build("a", "b", "c")
		assertEquals(#["c", "a", "b", "c"], created)
	}

	@Test(timeout = 10000)
	def void workForTheSameBuilderRunsAtTheSameTime() {
		val bothRunning = new CountDownLatch(2)
		val first = inThread[run("a")[bothRunning.countDown; bothRunning.await]]
		val second = inThread[run("a")[bothRunning.countDown; bothRunning.await]]

		first.join
		second.join

		assertEquals(#["a"], created)
	}

	@Test(timeout = 10000)
	def void workForAnotherBuilderDoesNotWait() {
		val firstRunning = new CountDownLatch(1)
		val release = new CountDownLatch(1)
		val first = inThread[run("a")[firstRunning.countDown; release.await]]
		firstRunning.await

		run("b")[]

		release.countDown
		first.join
		assertEquals(#["a", "b"], created)
	}

	private def void build(String... languages) {
		provider.buildStarted
		for (language : languages) {
			run(language)[]
		}
		provider.buildEnded
	}

	private def void run(String language, (IncrementalXtextBuilder)=>void work) {
		provider.withBuilder(#{language}, "UTF-8", emptySet, work)
	}

	private def Thread inThread(()=>void work) {
		val thread = new Thread[work.apply]
		thread.start
		thread
	}

	private static class FakeBuilder implements IncrementalXtextBuilder {
		override build(GradleBuildRequest request) {
		}

		override installDebugInfo(GradleInstallDebugInfoRequest request) {
		}

		override format(GradleFormatRequest request) {
		}
	}
}
