package org.xtext.gradle.internal.builder;

import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import java.util.stream.Stream;
import java.util.zip.ZipException;
import java.util.zip.ZipFile;

import org.eclipse.xtext.common.types.descriptions.TypeResourceDescription;
import org.eclipse.xtext.naming.QualifiedName;
import org.eclipse.xtext.resource.IResourceDescription;
import org.objectweb.asm.ClassReader;
import org.objectweb.asm.ClassWriter;

import com.google.common.hash.HashCode;
import com.google.common.hash.HashFunction;
import com.google.common.hash.Hashing;

/**
 * The hashes of the classes on the classpath that the sources refer to. It leaves out other classes, since a change to
 * them cannot affect the sources. A class only counts as changed when Xtext would read it differently.
 * <p>
 * The sources refer to classes by name. The index keeps these names in lower case, the way Xtext writes them. A nested
 * class matches its name with a "$" and with a "." before its own name. When a class is in more than one library, the
 * snapshot reads it from the first one, as a class loader does.
 */
final class ClasspathSnapshot {
	private static final HashFunction HASH = Hashing.murmur3_128();

	private final Map<String, HashCode> classes;

	ClasspathSnapshot(Map<String, HashCode> classes) {
		this.classes = Map.copyOf(classes);
	}

	/**
	 * The classes by their names, as Java writes them, for example {@code com.example.Outer$Inner}.
	 */
	Map<String, HashCode> getClasses() {
		return classes;
	}

	/**
	 * Reads the classes with the given names from the classpath.
	 */
	static ClasspathSnapshot take(List<File> classpath, Set<String> names) {
		Map<String, HashCode> classes = new HashMap<>();
		for (File entry : classpath) {
			if (entry.isDirectory()) {
				readFolder(entry.toPath(), names, classes);
			} else if (entry.isFile()) {
				readArchive(entry, names, classes);
			}
		}
		return new ClasspathSnapshot(classes);
	}

	/**
	 * Takes a snapshot for other names, while the classpath is still the same as for this snapshot. It only reads the
	 * classes of the new names.
	 */
	ClasspathSnapshot withNames(List<File> classpath, Set<String> oldNames, Set<String> newNames) {
		Map<String, HashCode> result = new HashMap<>();
		classes.forEach((name, hash) -> {
			if (matches(name, newNames)) {
				result.put(name, hash);
			}
		});
		Set<String> addedNames = new HashSet<>(newNames);
		addedNames.removeAll(oldNames);
		if (!addedNames.isEmpty()) {
			result.putAll(take(classpath, addedNames).classes);
		}
		return new ClasspathSnapshot(result);
	}

	/**
	 * The classes that were added, removed or changed since this snapshot.
	 */
	Set<String> findChanges(ClasspathSnapshot current) {
		Set<String> changed = new HashSet<>();
		classes.forEach((name, hash) -> {
			if (!hash.equals(current.classes.get(name))) {
				changed.add(name);
			}
		});
		current.classes.keySet().forEach(name -> {
			if (!classes.containsKey(name)) {
				changed.add(name);
			}
		});
		return changed;
	}

	/**
	 * The classes that changed since this snapshot, as changes that Xtext checks against the names that the sources
	 * refer to. A source refers to a nested class with a "$" or with a "." before its own name.
	 */
	List<IResourceDescription.Delta> findDeltas(ClasspathSnapshot current) {
		List<IResourceDescription.Delta> deltas = new ArrayList<>();
		for (String className : findChanges(current)) {
			deltas.add(changed(className));
			if (className.indexOf('$') >= 0) {
				deltas.add(changed(className.replace('$', '.')));
			}
		}
		return deltas;
	}

	private static IResourceDescription.Delta changed(String name) {
		return new TypeResourceDescription.ChangedDelta(QualifiedName.create(name.split("\\.")));
	}

	private static boolean matches(String className, Set<String> names) {
		String lowerCase = className.toLowerCase();
		return names.contains(lowerCase) || lowerCase.indexOf('$') >= 0 && names.contains(lowerCase.replace('$', '.'));
	}

	/**
	 * Hashes what Xtext reads from a class: its members in their order, private ones too, with their types, annotations
	 * and constant values. It leaves out the code of the methods and the debug information, as Xtext skips them. It
	 * hashes a file as a whole when ASM cannot read it as a class file. Keeps 64 bits of the hash, which is enough to
	 * tell whether a class changed.
	 */
	private static HashCode hash(byte[] content) {
		byte[] readByXtext;
		try {
			ClassWriter writer = new ClassWriter(0);
			new ClassReader(content).accept(writer, ClassReader.SKIP_CODE | ClassReader.SKIP_DEBUG | ClassReader.SKIP_FRAMES);
			readByXtext = writer.toByteArray();
		} catch (RuntimeException notAClass) {
			readByXtext = content;
		}
		return HashCode.fromLong(HASH.hashBytes(readByXtext).asLong());
	}

	private static String toClassName(String path) {
		return path.substring(0, path.length() - ".class".length()).replace('/', '.');
	}

	private static void readFolder(Path folder, Set<String> names, Map<String, HashCode> classes) {
		try (Stream<Path> files = Files.walk(folder)) {
			Iterator<Path> iterator = files.iterator();
			while (iterator.hasNext()) {
				Path file = iterator.next();
				String path = folder.relativize(file).toString().replace(File.separatorChar, '/');
				if (path.endsWith(".class")) {
					String className = toClassName(path);
					if (!classes.containsKey(className) && matches(className, names)) {
						classes.put(className, hash(Files.readAllBytes(file)));
					}
				}
			}
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
	}

	private static void readArchive(File archive, Set<String> names, Map<String, HashCode> classes) {
		try (JarFile jar = open(archive)) {
			if (jar == null) {
				return;
			}
			Iterator<JarEntry> iterator = jar.versionedStream().iterator();
			while (iterator.hasNext()) {
				JarEntry entry = iterator.next();
				String path = entry.getName();
				if (path.endsWith(".class")) {
					String className = toClassName(path);
					if (!classes.containsKey(className) && matches(className, names)) {
						try (InputStream content = jar.getInputStream(entry)) {
							classes.put(className, hash(content.readAllBytes()));
						}
					}
				}
			}
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
	}

	/**
	 * Opens the archive, or returns null if the file is not an archive. Xtext reads the classes with a class loader
	 * that skips such files as well.
	 */
	private static JarFile open(File archive) throws IOException {
		try {
			return new JarFile(archive, false, ZipFile.OPEN_READ, Runtime.version());
		} catch (ZipException e) {
			return null;
		}
	}
}
