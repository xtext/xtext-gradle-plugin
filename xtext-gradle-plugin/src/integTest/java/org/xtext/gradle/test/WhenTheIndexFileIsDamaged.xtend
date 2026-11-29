package org.xtext.gradle.test

import java.nio.file.Files
import java.util.Arrays
import org.junit.Test

class WhenTheIndexFileIsDamaged extends AbstractXtendIntegrationTest {

	@Test
	def void everythingIsGeneratedAgain() {
		val changed = createFile('src/main/java/Changed.xtend', 'class Changed {}')
		createFile('src/main/java/Unchanged.xtend', 'class Unchanged {}')
		build('build')
		val index = file('build/tmp/generateXtext/xtext-index')
		Files.write(index.toPath, Arrays.copyOf(index.content, 10))
		val snapshot = snapshot(projectDir)

		changed.content = 'class Changed { int field }'
		build('build')

		snapshot.assertChangedClasses('Changed', 'Unchanged')
	}
}
