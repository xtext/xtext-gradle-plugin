package org.xtext.gradle.internal.builder;

import java.io.File;
import java.io.IOException;
import java.io.OutputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.Collection;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Stream;

import org.eclipse.emf.common.util.URI;
import org.eclipse.emf.ecore.resource.URIHandler;
import org.eclipse.emf.ecore.resource.impl.FileURIHandlerImpl;

/**
 * Lets a build undo its changes to the generated files when it fails. It moves a generated file to a stash before the
 * build overwrites or deletes it, and records the files that the build creates. After a failure, the generated files
 * are those of the last successful build again. They match the index. Gradle finds no change to the outputs of the
 * task. So the next build continues incrementally from the last successful one.
 * <p>
 * It never deletes the files of an outlet that generates files only once, because people edit them. Xtext skips writing
 * such a file when it exists, and then deletes it as a file that is no longer generated.
 */
class GeneratedFilesTransaction {
	private final Path stash;
	private final List<Path> outlets;
	private final List<Path> outletsGeneratedOnce;
	private final Map<Path, Path> stashed = new LinkedHashMap<>();
	private final Set<Path> created = new LinkedHashSet<>();

	/**
	 * @param outlets the folders of all outlets
	 * @param outletsGeneratedOnce the folders of the outlets that generate files only once
	 */
	GeneratedFilesTransaction(File stash, Collection<File> outlets, Collection<File> outletsGeneratedOnce)
			throws IOException {
		this.stash = stash.toPath().toAbsolutePath().normalize();
		this.outlets = outlets.stream().map(outlet -> outlet.toPath().toAbsolutePath().normalize()).toList();
		this.outletsGeneratedOnce = outletsGeneratedOnce.stream()
				.map(outlet -> outlet.toPath().toAbsolutePath().normalize()).toList();
		deleteRecursively(this.stash);
	}

	/**
	 * Adds the files that are written or deleted through a resource set to this transaction.
	 */
	URIHandler getURIHandler() {
		return new FileURIHandlerImpl() {
			@Override
			public boolean canHandle(URI uri) {
				return uri.isFile() && findOutlet(toPath(uri)) != null;
			}

			@Override
			public OutputStream createOutputStream(URI uri, Map<?, ?> options) throws IOException {
				beforeChange(toPath(uri));
				return super.createOutputStream(uri, options);
			}

			@Override
			public void delete(URI uri, Map<?, ?> options) throws IOException {
				Path file = toPath(uri);
				if (!outletsGeneratedOnce.contains(findOutlet(file))) {
					beforeChange(file);
				}
			}
		};
	}

	/**
	 * Removes all files from the given outlets, so that everything can be generated from scratch.
	 */
	void clean(Collection<File> outlets) throws IOException {
		for (File outlet : outlets) {
			Path root = outlet.toPath().toAbsolutePath().normalize();
			if (!Files.isDirectory(root)) {
				continue;
			}
			List<Path> files;
			try (Stream<Path> walk = Files.walk(root)) {
				files = walk.filter(Files::isRegularFile).toList();
			}
			for (Path file : files) {
				beforeChange(file);
			}
			try (Stream<Path> walk = Files.walk(root)) {
				for (Path directory : walk.filter(it -> !it.equals(root)).sorted(Comparator.reverseOrder()).toList()) {
					Files.deleteIfExists(directory);
				}
			}
		}
	}

	void commit() throws IOException {
		deleteRecursively(stash);
	}

	void rollback() throws IOException {
		for (Path file : created) {
			Files.deleteIfExists(file);
			deleteEmptyParents(file);
		}
		for (Map.Entry<Path, Path> entry : stashed.entrySet()) {
			Files.createDirectories(entry.getKey().getParent());
			Files.move(entry.getValue(), entry.getKey(), StandardCopyOption.REPLACE_EXISTING);
		}
		deleteRecursively(stash);
	}

	private void beforeChange(Path file) throws IOException {
		if (stashed.containsKey(file) || created.contains(file)) {
			return;
		}
		if (Files.exists(file)) {
			Files.createDirectories(stash);
			Path copy = stash.resolve(Integer.toString(stashed.size()));
			Files.move(file, copy);
			stashed.put(file, copy);
		} else {
			created.add(file);
		}
	}

	private void deleteEmptyParents(Path file) throws IOException {
		Path outlet = findOutlet(file);
		if (outlet == null) {
			return;
		}
		for (Path directory = file.getParent(); directory != null && !directory.equals(outlet) && directory.startsWith(outlet); directory = directory.getParent()) {
			try (Stream<Path> children = Files.list(directory)) {
				if (children.findAny().isPresent()) {
					return;
				}
			}
			Files.delete(directory);
		}
	}

	private Path findOutlet(Path file) {
		for (Path outlet : outlets) {
			if (file.startsWith(outlet) && !file.equals(outlet)) {
				return outlet;
			}
		}
		return null;
	}

	private static Path toPath(URI uri) {
		return new File(uri.toFileString()).toPath().toAbsolutePath().normalize();
	}

	private static void deleteRecursively(Path path) throws IOException {
		if (!Files.exists(path)) {
			return;
		}
		try (Stream<Path> walk = Files.walk(path)) {
			for (Path each : walk.sorted(Comparator.reverseOrder()).toList()) {
				Files.delete(each);
			}
		}
	}
}
