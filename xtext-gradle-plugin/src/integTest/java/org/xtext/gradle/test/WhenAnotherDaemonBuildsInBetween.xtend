package org.xtext.gradle.test

import org.junit.Test

class WhenAnotherDaemonBuildsInBetween extends AbstractXtendIntegrationTest {

	@Test
	def void theFirstDaemonSeesWhatTheOtherOneBuilt() {
		val dependent = createFile('src/main/java/Dependent.xtend', 'class Dependent {}')
		build('build')

		inAnotherDaemon [
			createFile('src/main/java/Added.xtend', 'class Added {}')
			build('build')
		]

		dependent.content = 'class Dependent extends Added {}'
		build('build')
	}

	@Test
	def void eachDaemonOnlyGeneratesWhatIsAffected() {
		val upStream = createFile('src/main/java/UpStream.xtend', 'class UpStream {}')
		val downStream = createFile('src/main/java/DownStream.xtend', 'class DownStream extends UpStream {}')
		createFile('src/main/java/Unrelated.xtend', 'class Unrelated {}')
		build('build')

		inAnotherDaemon [
			val snapshot = snapshot(projectDir)
			upStream.content = 'class UpStream { def void foo() {} }'
			build('build')
			snapshot.assertChangedClasses('UpStream', 'DownStream')
		]

		val snapshot = snapshot(projectDir)
		downStream.content = 'class DownStream extends UpStream { def void bar() { foo } }'
		build('build')
		snapshot.assertChangedClasses('DownStream')
	}

	@Test
	def void aFileThatTheOtherDaemonDeletedLosesItsGeneratedCode() {
		val removed = createFile('src/main/java/Removed.xtend', 'class Removed {}')
		createFile('src/main/java/Kept.xtend', 'class Kept {}')
		build('build')

		inAnotherDaemon [
			removed.delete
			build('build')
		]

		file('build/xtend/main/Removed.java').shouldNotExist
		file('build/xtend/main/Kept.java').shouldExist
	}
}
