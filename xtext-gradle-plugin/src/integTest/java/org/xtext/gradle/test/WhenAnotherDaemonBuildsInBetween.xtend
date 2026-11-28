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

	private def void inAnotherDaemon(()=>void work) {
		val properties = file('gradle.properties')
		val original = properties.contentAsString
		properties.content = original + ' -Xmx600m'
		try {
			work.apply
		} finally {
			properties.content = original
		}
	}
}
