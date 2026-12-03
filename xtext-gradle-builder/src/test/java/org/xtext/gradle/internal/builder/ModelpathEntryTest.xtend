package org.xtext.gradle.internal.builder

import java.io.File
import java.io.FileOutputStream
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.util.Map
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

import static org.junit.Assert.*

class ModelpathEntryTest {

	@Rule public val temp = new TemporaryFolder

	@Test
	def void otherFilesInAFolderDoNotChangeTheHash() {
		val folder = folder("models", #{"pkg/A.mydsl" -> "a"})
		val before = entry(folder).hash

		folder("models", #{"pkg/readme.txt" -> "other", "readme.txt" -> "other"})

		assertEquals(before, entry(folder).hash)
	}

	@Test
	def void otherFilesInAnArchiveDoNotChangeTheHash() {
		val archive = archive("models.jar", #{"pkg/A.mydsl" -> "a"})
		val before = entry(archive).hash

		archive("models.jar", #{"pkg/A.mydsl" -> "a", "pkg/readme.txt" -> "other", "META-INF/MANIFEST.MF" -> "other"})

		assertEquals(before, entry(archive).hash)
	}

	@Test
	def void theContentOfAModelChangesTheHash() {
		val folder = folder("models", #{"pkg/A.mydsl" -> "a"})
		val archive = archive("models.jar", #{"pkg/A.mydsl" -> "a"})
		val folderHash = entry(folder).hash
		val archiveHash = entry(archive).hash

		folder("models", #{"pkg/A.mydsl" -> "changed"})
		archive("models.jar", #{"pkg/A.mydsl" -> "changed"})

		assertNotEquals(folderHash, entry(folder).hash)
		assertNotEquals(archiveHash, entry(archive).hash)
	}

	@Test
	def void thePathOfAModelChangesTheHash() {
		val folder = folder("models", #{"pkg/A.mydsl" -> "a"})
		val archive = archive("models.jar", #{"pkg/A.mydsl" -> "a"})
		val folderHash = entry(folder).hash
		val archiveHash = entry(archive).hash

		Files.move(new File(folder, "pkg/A.mydsl").toPath, new File(folder, "pkg/B.mydsl").toPath)
		archive("models.jar", #{"pkg/B.mydsl" -> "a"})

		assertNotEquals(folderHash, entry(folder).hash)
		assertNotEquals(archiveHash, entry(archive).hash)
	}

	@Test
	def void theChangedModelsAreTheOnesWithOtherContentsOrNewPaths() {
		val folder = folder("models", #{"pkg/A.mydsl" -> "a", "pkg/B.mydsl" -> "b"})
		val archive = archive("models.jar", #{"pkg/A.mydsl" -> "a", "pkg/B.mydsl" -> "b"})
		val folderBefore = entry(folder)
		val archiveBefore = entry(archive)

		folder("models", #{"pkg/B.mydsl" -> "changed", "pkg/C.mydsl" -> "c"})
		archive("models.jar", #{"pkg/A.mydsl" -> "a", "pkg/B.mydsl" -> "changed", "pkg/C.mydsl" -> "c"})

		assertEquals(#["pkg/B.mydsl", "pkg/C.mydsl"], entry(folder).modelsChangedSince(folderBefore).map[folderBefore.relativePath(it)])
		assertEquals(#["pkg/B.mydsl", "pkg/C.mydsl"], entry(archive).modelsChangedSince(archiveBefore).map[archiveBefore.relativePath(it)])
	}

	@Test
	def void theRemovedModelsAreTheOnesThatAreGone() {
		val folder = folder("models", #{"pkg/A.mydsl" -> "a", "pkg/B.mydsl" -> "b"})
		val archive = archive("models.jar", #{"pkg/A.mydsl" -> "a", "pkg/B.mydsl" -> "b"})
		val folderBefore = entry(folder)
		val archiveBefore = entry(archive)

		new File(folder, "pkg/A.mydsl").delete
		archive("models.jar", #{"pkg/B.mydsl" -> "changed"})

		assertEquals(#[folderBefore.modelAt("pkg/A.mydsl")], entry(folder).modelsRemovedSince(folderBefore))
		assertEquals(#[archiveBefore.modelAt("pkg/A.mydsl")], entry(archive).modelsRemovedSince(archiveBefore))
	}

	@Test
	def void aLocationThatDoesNotExistHasNoModels() {
		assertEquals(#[], entry(new File(temp.root, "missing")).models)
		assertEquals(#[], entry(new File(temp.root, "missing.jar")).models)
	}

	@Test
	def void byModelPathListsTheEntriesOfEachModelInTheOrderOfTheModelPath() {
		val first = entry(folder("first", #{"common/Shared.mydsl" -> "first", "first/Only.mydsl" -> "first"}))
		val second = entry(archive("second.jar", #{"second/Only.mydsl" -> "second"}))
		val third = entry(archive("third.jar", #{"common/Shared.mydsl" -> "third"}))

		assertEquals(#{
			"common/Shared.mydsl" -> #[first, third],
			"first/Only.mydsl" -> #[first],
			"second/Only.mydsl" -> #[second]
		}, ModelpathEntry.byModelPath(#[first, second, third]))
		assertEquals(#[third, first], ModelpathEntry.byModelPath(#[third, second, first]).get("common/Shared.mydsl"))
	}

	private def ModelpathEntry entry(File location) {
		new ModelpathEntry(location)[fileExtension == "mydsl"]
	}

	private def File folder(String name, Map<String, String> files) {
		val folder = new File(temp.root, name)
		for (file : files.entrySet) {
			val target = new File(folder, file.key)
			target.parentFile.mkdirs
			Files.writeString(target.toPath, file.value)
		}
		folder
	}

	private def File archive(String name, Map<String, String> files) {
		val archive = new File(temp.root, name)
		val zip = new ZipOutputStream(new FileOutputStream(archive))
		try {
			for (file : files.entrySet) {
				zip.putNextEntry(new ZipEntry(file.key))
				zip.write(file.value.getBytes(StandardCharsets.UTF_8))
				zip.closeEntry
			}
		} finally {
			zip.close
		}
		archive
	}
}
