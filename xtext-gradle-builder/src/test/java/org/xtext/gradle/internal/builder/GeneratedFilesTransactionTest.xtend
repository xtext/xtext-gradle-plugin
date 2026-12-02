package org.xtext.gradle.internal.builder

import java.io.File
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import org.eclipse.emf.common.util.URI
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

import static org.junit.Assert.*

class GeneratedFilesTransactionTest {

	@Rule public val temp = new TemporaryFolder

	File outlet
	File stash
	GeneratedFilesTransaction transaction

	@Before
	def void setup() {
		outlet = temp.newFolder("outlet")
		stash = new File(temp.root, "stash")
		transaction = new GeneratedFilesTransaction(stash, #[outlet], #[])
	}

	@Test
	def void anOverwrittenFileIsRestored() {
		val file = existing("pkg/A.java", "original")

		write(file, "changed")
		transaction.rollback

		assertEquals("original", read(file))
		assertFalse(stash.exists)
	}

	@Test
	def void aFileThatWasWrittenTwiceIsRestoredToItsOriginal() {
		val file = existing("pkg/A.java", "original")

		write(file, "first change")
		write(file, "second change")
		transaction.rollback

		assertEquals("original", read(file))
	}

	@Test
	def void aDeletedFileIsRestored() {
		val file = existing("pkg/A.java", "original")

		transaction.URIHandler.delete(uri(file), emptyMap)
		assertFalse(file.exists)
		transaction.rollback

		assertEquals("original", read(file))
	}

	@Test
	def void aCreatedFileIsRemovedWithTheFoldersThatWereCreatedForIt() {
		existing("kept/Other.java", "other")
		val file = new File(outlet, "kept/new/deeper/A.java")

		write(file, "created")
		transaction.rollback

		assertFalse(new File(outlet, "kept/new").exists)
		assertTrue(new File(outlet, "kept/Other.java").exists)
		assertTrue(outlet.exists)
	}

	@Test
	def void aCreatedFileDirectlyInTheOutletKeepsTheOutlet() {
		val file = new File(outlet, "A.java")

		write(file, "created")
		transaction.rollback

		assertFalse(file.exists)
		assertTrue(outlet.exists)
	}

	@Test
	def void aCleanedOutletIsRestored() {
		val first = existing("pkg/A.java", "a")
		val second = existing("pkg/sub/B.java", "b")

		transaction.clean(#[outlet])
		assertFalse(new File(outlet, "pkg").exists)
		transaction.rollback

		assertEquals("a", read(first))
		assertEquals("b", read(second))
	}

	@Test
	def void theChangesAreKeptOnCommit() {
		val changed = existing("pkg/A.java", "original")
		val deleted = existing("pkg/B.java", "original")
		val created = new File(outlet, "pkg/C.java")

		write(changed, "changed")
		transaction.URIHandler.delete(uri(deleted), emptyMap)
		write(created, "created")
		transaction.commit

		assertEquals("changed", read(changed))
		assertFalse(deleted.exists)
		assertEquals("created", read(created))
		assertFalse(stash.exists)
	}

	@Test
	def void theStashOfABuildThatDidNotEndIsRemoved() {
		new File(stash, "0").parentFile.mkdirs
		Files.writeString(new File(stash, "0").toPath, "left over")

		new GeneratedFilesTransaction(stash, #[outlet], #[])

		assertFalse(stash.exists)
	}

	@Test
	def void aFileOfAnOutletThatGeneratesFilesOnlyOnceIsNotDeleted() {
		val generatedOnce = temp.newFolder("generatedOnce")
		val transaction = new GeneratedFilesTransaction(stash, #[outlet, generatedOnce], #[generatedOnce])
		val file = new File(generatedOnce, "A.java")
		Files.writeString(file.toPath, "edited")

		transaction.URIHandler.delete(uri(file), emptyMap)
		transaction.commit

		assertEquals("edited", read(file))
	}

	@Test
	def void filesOutsideOfTheOutletsAreNotHandled() {
		val elsewhere = new File(temp.root, "elsewhere/A.java")

		assertFalse(transaction.URIHandler.canHandle(uri(elsewhere)))
		assertFalse(transaction.URIHandler.canHandle(uri(outlet)))
		assertTrue(transaction.URIHandler.canHandle(uri(new File(outlet, "A.java"))))
	}

	private def File existing(String path, String content) {
		val file = new File(outlet, path)
		file.parentFile.mkdirs
		Files.writeString(file.toPath, content)
		file
	}

	private def void write(File file, String content) {
		val out = transaction.URIHandler.createOutputStream(uri(file), emptyMap)
		try {
			out.write(content.getBytes(StandardCharsets.UTF_8))
		} finally {
			out.close
		}
	}

	private def String read(File file) {
		Files.readString(file.toPath)
	}

	private def URI uri(File file) {
		URI.createFileURI(file.absolutePath)
	}
}
