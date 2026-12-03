package org.xtext.gradle.internal.builder

import com.google.common.io.Files
import com.google.common.io.MoreFiles
import com.google.common.io.RecursiveDeleteOption
import java.io.File
import java.io.FileOutputStream
import java.nio.charset.StandardCharsets
import java.util.jar.Attributes
import java.util.jar.JarOutputStream
import java.util.jar.Manifest
import java.util.zip.ZipEntry
import javax.tools.ToolProvider
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

import static org.junit.Assert.*

class ClasspathSnapshotTest {

	@Rule public val temporaryFolder = new TemporaryFolder

	@Test
	def void theClassesAreFoundByTheirNamesInLowerCase() {
		val library = folder("library", #{"com/example/Foo.class" -> "Foo", "com/example/Other.class" -> "Other"})

		val snapshot = ClasspathSnapshot.take(#[library], #{"com.example.foo"})

		assertEquals(#{"com.example.Foo"}, snapshot.classes.keySet)
	}

	@Test
	def void aNestedClassIsFoundWithADollarOrADotBeforeItsName() {
		val library = folder("library", #{"com/example/Outer$Inner.class" -> "Inner"})

		assertEquals(#{"com.example.Outer$Inner"}, ClasspathSnapshot.take(#[library], #{"com.example.outer$inner"}).classes.keySet)
		assertEquals(#{"com.example.Outer$Inner"}, ClasspathSnapshot.take(#[library], #{"com.example.outer.inner"}).classes.keySet)
	}

	@Test
	def void theClassesInArchivesAreFound() {
		val library = archive("library.jar", #{"com/example/Foo.class" -> "Foo"})

		val snapshot = ClasspathSnapshot.take(#[library], #{"com.example.foo"})

		assertEquals(#{"com.example.Foo"}, snapshot.classes.keySet)
	}

	@Test
	def void aFileThatIsNoArchiveIsSkipped() {
		val notAnArchive = new File(temporaryFolder.root, "README.md")
		Files.asCharSink(notAnArchive, StandardCharsets.UTF_8).write("no archive")
		val library = archive("library.jar", #{"com/example/Foo.class" -> "Foo"})

		val snapshot = ClasspathSnapshot.take(#[notAnArchive, library], #{"com.example.foo"})

		assertEquals(#{"com.example.Foo"}, snapshot.classes.keySet)
	}

	@Test
	def void aClassIsReadFromTheFirstLibraryThatHasIt() {
		val first = folder("first", #{"com/example/Foo.class" -> "first"})
		val second = archive("second.jar", #{"com/example/Foo.class" -> "second"})
		val before = ClasspathSnapshot.take(#[first, second], #{"com.example.foo"})

		archive("second.jar", #{"com/example/Foo.class" -> "changed"})
		assertEquals(#{}, before.findChanges(ClasspathSnapshot.take(#[first, second], #{"com.example.foo"})))

		folder("first", #{"com/example/Foo.class" -> "changed"})
		assertEquals(#{"com.example.Foo"}, before.findChanges(ClasspathSnapshot.take(#[first, second], #{"com.example.foo"})))
	}

	@Test
	def void classesThatWereAddedRemovedOrChangedAreFound() {
		val names = #{"com.example.changed", "com.example.removed", "com.example.added", "com.example.same"}
		val library = folder("library", #{
			"com/example/Changed.class" -> "before",
			"com/example/Removed.class" -> "removed",
			"com/example/Same.class" -> "same"
		})
		val before = ClasspathSnapshot.take(#[library], names)

		new File(library, "com/example/Removed.class").delete
		folder("library", #{"com/example/Changed.class" -> "after", "com/example/Added.class" -> "added"})
		val after = ClasspathSnapshot.take(#[library], names)

		assertEquals(#{"com.example.Changed", "com.example.Removed", "com.example.Added"}, before.findChanges(after))
	}

	@Test
	def void theClassesOfAnEntryThatNoLongerExistsAreRemoved() {
		val names = #{"com.example.foo", "com.example.bar"}
		val folder = folder("classes", #{"com/example/Foo.class" -> "Foo"})
		val archive = archive("library.jar", #{"com/example/Bar.class" -> "Bar"})
		val before = ClasspathSnapshot.take(#[folder, archive], names)

		MoreFiles.deleteRecursively(folder.toPath, RecursiveDeleteOption.ALLOW_INSECURE)
		archive.delete

		assertEquals(#{"com.example.Foo", "com.example.Bar"}, before.findChanges(ClasspathSnapshot.take(#[folder, archive], names)))
	}

	@Test
	def void aMultiReleaseArchiveIsReadAsTheRuntimeSeesIt() {
		val names = #{"com.example.foo"}
		val library = multiReleaseArchive("library.jar", #{
			"com/example/Foo.class" -> "base",
			"META-INF/versions/9/com/example/Foo.class" -> "versioned"
		})
		val before = ClasspathSnapshot.take(#[library], names)
		assertEquals(#{"com.example.Foo"}, before.classes.keySet)

		multiReleaseArchive("library.jar", #{
			"com/example/Foo.class" -> "base changed",
			"META-INF/versions/9/com/example/Foo.class" -> "versioned"
		})
		assertEquals(#{}, before.findChanges(ClasspathSnapshot.take(#[library], names)))

		multiReleaseArchive("library.jar", #{
			"com/example/Foo.class" -> "base changed",
			"META-INF/versions/9/com/example/Foo.class" -> "versioned changed"
		})
		assertEquals(#{"com.example.Foo"}, before.findChanges(ClasspathSnapshot.take(#[library], names)))
	}

	@Test
	def void anotherSnapshotForTheSameClasspathOnlyReadsTheClassesOfNewNames() {
		val library = folder("library", #{"com/example/Foo.class" -> "Foo", "com/example/Bar.class" -> "Bar", "com/example/Baz.class" -> "Baz"})
		val snapshot = ClasspathSnapshot.take(#[library], #{"com.example.foo", "com.example.bar"})
		folder("library", #{"com/example/Foo.class" -> "not read again"})

		val other = snapshot.withNames(#[library], #{"com.example.foo", "com.example.bar"}, #{"com.example.foo", "com.example.baz"})

		assertEquals(#{"com.example.Foo", "com.example.Baz"}, other.classes.keySet)
		assertEquals(snapshot.classes.get("com.example.Foo"), other.classes.get("com.example.Foo"))
	}

	@Test
	def void anotherSnapshotFindsTheClassesOfNewNamesInLaterEntries() {
		val first = folder("first", #{"com/example/Foo.class" -> "Foo"})
		val second = archive("second.jar", #{"com/example/Foo.class" -> "hidden", "com/example/Bar.class" -> "Bar"})
		val snapshot = ClasspathSnapshot.take(#[first, second], #{"com.example.foo"})

		val other = snapshot.withNames(#[first, second], #{"com.example.foo"}, #{"com.example.foo", "com.example.bar"})

		assertEquals(#{"com.example.Foo", "com.example.Bar"}, other.classes.keySet)
		assertEquals(ClasspathSnapshot.take(#[first, second], #{"com.example.foo", "com.example.bar"}).classes, other.classes)
	}

	@Test
	def void aChangeToTheCodeOfAMethodIsNoChange() {
		val before = ClasspathSnapshot.take(#[compiled("before", '''
			package com.example;

			public class Foo {
				public int value() {
					return 1;
				}
			}
		''')], #{"com.example.foo"})

		val after = ClasspathSnapshot.take(#[compiled("after", '''
			package com.example;

			public class Foo {

				public int value() {
					int result = 2;
					return result;
				}
			}
		''')], #{"com.example.foo"})

		assertEquals(#{}, before.findChanges(after))
	}

	@Test
	def void aChangeToTheOrderOfTheMembersIsAChange() {
		val before = ClasspathSnapshot.take(#[compiled("before", '''
			package com.example;

			public class Foo {
				public Foo(String name) {
				}

				public Foo(int id) {
				}
			}
		''')], #{"com.example.foo"})

		val after = ClasspathSnapshot.take(#[compiled("after", '''
			package com.example;

			public class Foo {
				public Foo(int id) {
				}

				public Foo(String name) {
				}
			}
		''')], #{"com.example.foo"})

		assertEquals(#{"com.example.Foo"}, before.findChanges(after))
	}

	@Test
	def void aNewPrivateMemberIsAChange() {
		val before = ClasspathSnapshot.take(#[compiled("before", '''
			package com.example;

			public class Foo {
			}
		''')], #{"com.example.foo"})

		val after = ClasspathSnapshot.take(#[compiled("after", '''
			package com.example;

			public class Foo {
				private void helper() {
				}
			}
		''')], #{"com.example.foo"})

		assertEquals(#{"com.example.Foo"}, before.findChanges(after))
	}

	/**
	 * Compiles the class com.example.Foo with debug information into a folder of its own.
	 */
	private def File compiled(String name, String source) {
		val sourceFile = new File(temporaryFolder.root, name + "-sources/com/example/Foo.java")
		sourceFile.parentFile.mkdirs
		Files.asCharSink(sourceFile, StandardCharsets.UTF_8).write(source)
		val classes = new File(temporaryFolder.root, name)
		classes.mkdirs
		assertEquals(0, ToolProvider.systemJavaCompiler.run(null, null, null, "--release", "17", "-g", "-d", classes.path, sourceFile.path))
		classes
	}

	private def File folder(String name, Iterable<Pair<String, String>> classes) {
		val folder = new File(temporaryFolder.root, name)
		for (it : classes) {
			val file = new File(folder, key)
			file.parentFile.mkdirs
			Files.asCharSink(file, StandardCharsets.UTF_8).write(value)
		}
		folder
	}

	private def File archive(String name, Iterable<Pair<String, String>> classes) {
		archive(name, new Manifest, classes)
	}

	private def File multiReleaseArchive(String name, Iterable<Pair<String, String>> classes) {
		val manifest = new Manifest
		manifest.mainAttributes.put(Attributes.Name.MANIFEST_VERSION, "1.0")
		manifest.mainAttributes.put(Attributes.Name.MULTI_RELEASE, "true")
		archive(name, manifest, classes)
	}

	private def File archive(String name, Manifest manifest, Iterable<Pair<String, String>> classes) {
		val archive = new File(temporaryFolder.root, name)
		val out = new JarOutputStream(new FileOutputStream(archive), manifest)
		try {
			for (it : classes) {
				out.putNextEntry(new ZipEntry(key))
				out.write(value.getBytes(StandardCharsets.UTF_8))
				out.closeEntry
			}
		} finally {
			out.close
		}
		archive
	}
}
