package org.xtext.gradle.test

import com.google.common.io.Files
import java.nio.charset.StandardCharsets
import org.gradle.testkit.runner.TaskOutcome
import org.junit.Test

import static org.junit.Assert.*

class WhenTheBuildCacheIsUsed extends AbstractXtendIntegrationTest {

	override setup() {
		super.setup
		useLocalBuildCache
		createFile('src/main/java/UpStream.xtend', 'class UpStream {}')
		createFile('src/main/java/DownStream.xtend', 'class DownStream extends UpStream {}')
		createFile('src/main/java/Unrelated.xtend', 'class Unrelated {}')
	}

	@Test
	def void theGeneratedCodeIsTakenFromTheCacheInAnotherLocation() {
		build('build', '--build-cache')

		relocate
		val result = build('build', '--build-cache')

		result.xtextTask.shouldBe(TaskOutcome.FROM_CACHE)
		result.task(':compileJava').shouldBe(TaskOutcome.FROM_CACHE)
		file('build/xtend/main/DownStream.java').shouldExist
	}

	@Test
	def void codeForAnOutletInAnotherFolderIsNotTakenFromTheCache() {
		build('generateXtext', '--build-cache')

		buildFile << '''
			sourceSets.main.xtend.outputDir = file('xtend-gen')
		'''
		build('generateXtext', '--build-cache').xtextTask.shouldNotBe(TaskOutcome.FROM_CACHE)
		file('src/main/java/Unrelated.xtend').delete
		build('generateXtext', '--build-cache')

		assertFalse(file('xtend-gen/Unrelated.java').exists)
	}

	@Test
	def void codeThatIsGeneratedOnlyOnceIsNotTakenFromTheCache() {
		buildFile << '''
			xtend.generator.outlet.cleanAutomatically = false
		'''
		build('build', '--build-cache')

		build('clean')
		val result = build('build', '--build-cache')

		result.xtextTask.shouldNotBe(TaskOutcome.FROM_CACHE)
		file('build/xtend/main/DownStream.java').shouldExist
		file('build/classes/java/main/DownStream.class').shouldExist
	}

	@Test
	def void aChangeAfterTheCodeWasTakenFromTheCacheOnlyGeneratesWhatIsAffected() {
		build('build', '--build-cache')
		relocate
		build('build', '--build-cache')
		val snapshot = snapshot(projectDir)

		file('src/main/java/UpStream.xtend').content = 'class UpStream { def void foo() {} }'
		build('build', '--build-cache')

		snapshot.assertChangedClasses('UpStream', 'DownStream')
	}

	@Test
	def void aFileThatIsDeletedAfterTheCodeWasTakenFromTheCacheLosesItsGeneratedCode() {
		build('build', '--build-cache')
		relocate
		build('build', '--build-cache')

		file('src/main/java/Unrelated.xtend').delete
		build('build', '--build-cache')

		file('build/xtend/main/Unrelated.java').shouldNotExist
		file('build/xtend/main/UpStream.java').shouldExist
	}

	@Test
	def void codeOfAnEarlierBuildIsTakenFromTheCacheAndBuiltOnIncrementally() {
		val upStream = file('src/main/java/UpStream.xtend')
		build('build', '--build-cache')
		upStream.content = 'class UpStream { def void foo() {} }'
		build('build', '--build-cache')
		upStream.content = 'class UpStream {}'
		build('build', '--build-cache').xtextTask.shouldBe(TaskOutcome.FROM_CACHE)
		val snapshot = snapshot(projectDir)

		file('src/main/java/Unrelated.xtend').content = 'class Unrelated { def void bar() {} }'
		build('build', '--build-cache')

		snapshot.assertChangedClasses('Unrelated')
	}

	@Test
	def void theOutputsHaveNoAbsolutePaths() {
		build('build', '--build-cache')

		val outputs = Files.fileTraverser.depthFirstPreOrder(file('build/xtend/main')) + #[file('build/tmp/generateXtext/xtext-index')]
		for (output : outputs.filter[isFile]) {
			val content = new String(output.content, StandardCharsets.UTF_8)
			assertFalse(output.name, content.contains(projectDir.parentFile.name))
		}
	}
}
