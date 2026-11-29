package org.xtext.gradle.test

import org.junit.Test

import static org.junit.Assert.*

class WhenABuildFails extends AbstractXtendIntegrationTest {

	@Test
	def void theGeneratedFilesOfTheLastSuccessfulBuildAreRestored() {
		val upStream = createFile('src/main/java/UpStream.xtend', 'class UpStream {}')
		val broken = createFile('src/main/java/Broken.xtend', 'class Broken {}')
		build('build')
		val generated = file('build/xtend/main/UpStream.java')
		val original = generated.contentAsString

		upStream.content = 'class UpStream { def void foo() {} }'
		createFile('src/main/java/Added.xtend', 'class Added {}')
		broken.content = 'class Broken extends Missing {}'
		buildAndFail('build')

		generated.shouldContain(original)
		file('build/xtend/main/Added.java').shouldNotExist
	}

	@Test
	def void theNextBuildOnlyGeneratesWhatChangedSinceTheLastSuccessfulOne() {
		val upStream = createFile('src/main/java/UpStream.xtend', 'class UpStream {}')
		createFile('src/main/java/DownStream.xtend', 'class DownStream extends UpStream {}')
		createFile('src/main/java/Unrelated.xtend', 'class Unrelated {}')
		val removed = createFile('src/main/java/Removed.xtend', 'class Removed {}')
		val broken = createFile('src/main/java/Broken.xtend', 'class Broken {}')
		build('build')
		val snapshot = snapshot(projectDir)

		upStream.content = 'class UpStream { def void foo() {} }'
		removed.delete
		broken.content = 'class Broken extends Missing {}'
		buildAndFail('build')
		broken.content = 'class Broken {}'
		build('build')

		snapshot.assertChangedClasses('UpStream', 'DownStream')
		file('build/xtend/main/Removed.java').shouldNotExist
	}

	@Test
	def void theFoldersThatAFailedBuildCreatedAreRemoved() {
		createFile('src/main/java/pkg/UpStream.xtend', '''
			package pkg
			class UpStream {}
		''')
		val broken = createFile('src/main/java/Broken.xtend', 'class Broken {}')
		build('build')
		val snapshot = snapshot(projectDir)

		createFile('src/main/java/other/Added.xtend', '''
			package other
			class Added {}
		''')
		broken.content = 'class Broken extends Missing {}'
		buildAndFail('build')

		file('build/xtend/main/other').shouldNotExist
		file('build/xtend/main/pkg/UpStream.java').shouldExist
		broken.content = 'class Broken {}'
		build('build')
		snapshot.assertChangedClasses('Added')
	}

	@Test
	def void theGeneratedFilesAreRestoredWhenABuildThatGeneratesEverythingFails() {
		buildFile << '''
			tasks.named('generateXtext') {
				options.incremental = false
			}
		'''
		createFile('src/main/java/pkg/UpStream.xtend', '''
			package pkg
			class UpStream {}
		''')
		val broken = createFile('src/main/java/Broken.xtend', 'class Broken {}')
		build('build')
		val generated = file('build/xtend/main/pkg/UpStream.java')
		val original = generated.contentAsString

		file('src/main/java/pkg/UpStream.xtend').content = '''
			package pkg
			class UpStream {
				def void foo() {}
			}
		'''
		broken.content = 'class Broken extends Missing {}'
		buildAndFail('build')

		generated.shouldContain(original)
		file('build/xtend/main/Broken.java').shouldExist
	}

	@Test
	def void theNextBuildHandlesWhatTheFailedOneChanged() {
		createFile('src/main/java/UpStream.xtend', 'class UpStream {}')
		val downStream = createFile('src/main/java/DownStream.xtend', 'class DownStream extends UpStream {}')
		build('build')

		file('src/main/java/UpStream.xtend').delete
		createFile('src/main/java/Renamed.xtend', 'class Renamed {}')
		buildAndFail('build')
		downStream.content = 'class DownStream extends Renamed {}'
		build('build')

		file('build/xtend/main/UpStream.java').shouldNotExist
		file('build/xtend/main/Renamed.java').shouldExist
		assertTrue(file('build/xtend/main/DownStream.java').contentAsString.contains('extends Renamed'))
	}
}
