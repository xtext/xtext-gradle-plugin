package org.xtext.gradle.internal.builder

import java.io.File
import java.io.FileOutputStream
import java.nio.charset.StandardCharsets
import java.util.Map
import java.util.TreeSet
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

import static org.junit.Assert.*

class JdkClassesTest {

	@Rule public val temp = new TemporaryFolder

	@Test
	def void classesOfAModularJdkAreReadFromItsImage() {
		val classes = JdkClasses.of(new File(System.getProperty("java.home")), null)

		assertNotNull(classes.getResource("java/util/Map.class"))
		assertNotNull(classes.getResource("java/util/Map$Entry.class"))
		assertNull(classes.getResource("java/util/DoesNotExist.class"))
		assertNull(classes.getResource("Map.class"))
	}

	@Test
	def void classesOfAReleaseAreReadFromTheModulesInCtSym() {
		val javaHome = jdkWithCtSym(#{
			"L/java.base/java/util/Map.sig" -> "Map of 21",
			"L/java.base/java/util/Map$Entry.sig" -> "Map.Entry of 21",
			"H/java.base/java/util/Map.sig" -> "Map of 17"
		})

		val classes = JdkClasses.of(javaHome, 21)

		assertContent("Map of 21", classes, "java/util/Map.class")
		assertContent("Map.Entry of 21", classes, "java/util/Map$Entry.class")
		assertNull(classes.getResource("java/util/List.class"))
		assertNull(classes.getResourceAsStream("java/util/List.class"))
	}

	@Test
	def void classesOfAReleaseAreReadFromTheReleasesThatShareThem() {
		val javaHome = jdkWithCtSym(#{
			"HIJKL/java.base/java/util/Map.sig" -> "Map of 17 to 21",
			"G/java.base/java/util/Map.sig" -> "Map of 16"
		})

		assertContent("Map of 17 to 21", JdkClasses.of(javaHome, 17), "java/util/Map.class")
		assertContent("Map of 16", JdkClasses.of(javaHome, 16), "java/util/Map.class")
		assertNull(JdkClasses.of(javaHome, 11).getResource("java/util/Map.class"))
	}

	@Test
	def void classesOfAReleaseAreReadFromCtSymWithoutModules() {
		val javaHome = jdkWithCtSym(#{
			"89AB/java/util/Map.sig" -> "Map of 8 to 11",
			"9AB/java/lang/Module.sig" -> "Module of 9 to 11"
		})

		assertContent("Map of 8 to 11", JdkClasses.of(javaHome, 8), "java/util/Map.class")
		assertNull(JdkClasses.of(javaHome, 8).getResource("java/lang/Module.class"))
		assertContent("Module of 9 to 11", JdkClasses.of(javaHome, 11), "java/lang/Module.class")
	}

	@Test
	def void classesOfAnOldJdkAreReadFromItsRuntimeJar() {
		val javaHome = temp.newFolder("jdk8")
		zip(new File(javaHome, "jre/lib/rt.jar"), #{
			"java/util/Map.class" -> "Map of 8",
			"java/util/Map$Entry.class" -> "Map.Entry of 8"
		})

		val classes = JdkClasses.of(javaHome, null)

		assertContent("Map of 8", classes, "java/util/Map.class")
		assertContent("Map.Entry of 8", classes, "java/util/Map$Entry.class")
		assertNull(classes.getResource("java/util/List.class"))
	}

	@Test
	def void withoutAJdkTheClassesOfThePlatformAreUsed() {
		assertSame(ClassLoader.platformClassLoader, JdkClasses.of(null, null))
	}

	private def File jdkWithCtSym(Map<String, String> files) {
		val javaHome = temp.newFolder
		zip(new File(javaHome, "lib/ct.sym"), files)
		javaHome
	}

	private def void zip(File archive, Map<String, String> files) {
		archive.parentFile.mkdirs
		val folders = new TreeSet<String>
		for (name : files.keySet) {
			var slash = name.indexOf('/')
			while (slash >= 0) {
				folders += name.substring(0, slash + 1)
				slash = name.indexOf('/', slash + 1)
			}
		}
		val zip = new ZipOutputStream(new FileOutputStream(archive))
		try {
			for (folder : folders) {
				zip.putNextEntry(new ZipEntry(folder))
				zip.closeEntry
			}
			for (file : files.entrySet) {
				zip.putNextEntry(new ZipEntry(file.key))
				zip.write(file.value.getBytes(StandardCharsets.UTF_8))
				zip.closeEntry
			}
		} finally {
			zip.close
		}
	}

	private def void assertContent(String expected, ClassLoader classes, String name) {
		val resource = classes.getResource(name)
		assertNotNull(name, resource)
		val fromUrl = resource.openStream
		try {
			assertEquals(expected, new String(fromUrl.readAllBytes, StandardCharsets.UTF_8))
		} finally {
			fromUrl.close
		}
		val fromStream = classes.getResourceAsStream(name)
		try {
			assertEquals(expected, new String(fromStream.readAllBytes, StandardCharsets.UTF_8))
		} finally {
			fromStream.close
		}
	}
}
