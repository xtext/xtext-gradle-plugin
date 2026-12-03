package org.xtext.gradle.internal.builder;

import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.net.URI;
import java.net.URISyntaxException;
import java.net.URL;
import java.net.URLConnection;
import java.net.URLStreamHandler;
import java.nio.file.DirectoryStream;
import java.nio.file.FileSystem;
import java.nio.file.FileSystems;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.Enumeration;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.Function;
import java.util.stream.Stream;

/**
 * Gives Xtext the classes of the JDK that the Java compiler uses for the generated code. These are the classes of the
 * JDK of the compiler. When the compiler is set to an older release of the Java platform, they are the classes of that
 * release. Xtext reads classes as resources, so this class loader serves the class files of that JDK as resources. It
 * still loads classes from the platform class loader. It loads nothing from the classpath of the JVM that runs the
 * build.
 * <p>
 * The classes of an older release come from the file lib/ct.sym of the JDK. The Java compiler and Eclipse read that
 * file for the same purpose.
 */
final class JdkClasses extends ClassLoader {
	private static final Map<List<Object>, JdkClasses> INSTANCES = new ConcurrentHashMap<>();

	private final Function<String, Path> classFiles;
	private final URLStreamHandler handler = new URLStreamHandler() {
		@Override
		protected URLConnection openConnection(URL url) {
			return new URLConnection(url) {
				@Override
				public void connect() {
				}

				@Override
				public InputStream getInputStream() throws IOException {
					return Files.newInputStream(classFiles.apply(url.getPath().substring(1)));
				}
			};
		}
	};

	private JdkClasses(Function<String, Path> classFiles) {
		super(ClassLoader.getPlatformClassLoader());
		this.classFiles = classFiles;
	}

	/**
	 * The classes of the JDK in the given directory, or of the given release when it is not null. Without a JDK, these
	 * are the classes of the JDK that runs the build.
	 */
	static ClassLoader of(File javaHome, Integer release) {
		if (javaHome == null) {
			return ClassLoader.getPlatformClassLoader();
		}
		return INSTANCES.computeIfAbsent(Arrays.asList(javaHome, release), key -> new JdkClasses(
				release == null ? classesOf(javaHome.toPath()) : classesOf(javaHome.toPath(), release)));
	}

	@Override
	public URL getResource(String name) {
		if (classFiles.apply(name) == null) {
			return null;
		}
		try {
			return URL.of(new URI("xtext-jdk", null, "/" + name, null), handler);
		} catch (URISyntaxException | IOException e) {
			throw new IllegalArgumentException(name, e);
		}
	}

	@Override
	public Enumeration<URL> getResources(String name) {
		URL resource = getResource(name);
		return resource == null ? Collections.emptyEnumeration() : Collections.enumeration(List.of(resource));
	}

	@Override
	public InputStream getResourceAsStream(String name) {
		Path classFile = classFiles.apply(name);
		if (classFile == null) {
			return null;
		}
		try {
			return Files.newInputStream(classFile);
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
	}

	/**
	 * Finds class files in the runtime image of a JDK, which lists the modules of each package. A JDK before Java 9 has
	 * its classes in jre/lib/rt.jar instead.
	 */
	private static Function<String, Path> classesOf(Path javaHome) {
		if (!Files.exists(javaHome.resolve("lib/modules"))) {
			Path runtimeJar = newFileSystem(javaHome.resolve("jre/lib/rt.jar")).getPath("/");
			return name -> existing(runtimeJar.resolve(name));
		}
		FileSystem image = newFileSystem(URI.create("jrt:/"), Map.of("java.home", javaHome.toString()));
		Path modules = image.getPath("/modules");
		Path packages = image.getPath("/packages");
		Map<String, List<Path>> modulesByPackage = new ConcurrentHashMap<>();
		return name -> {
			String packageName = packageOf(name).replace('/', '.');
			if (packageName.isEmpty()) {
				return null;
			}
			List<Path> modulesOfPackage = modulesByPackage.computeIfAbsent(packageName,
					key -> children(packages.resolve(key)).stream().map(link -> modules.resolve(link.getFileName().toString())).toList());
			return modulesOfPackage.stream().map(module -> module.resolve(name)).filter(Files::exists).findFirst().orElse(null);
		};
	}

	/**
	 * Finds the class files of a release in the file lib/ct.sym of a JDK. It has a folder for each group of releases
	 * that share a version of a class. The folder is named after these releases, one character each: 8, 9, A for 10, B
	 * for 11 and so on. Below are the modules and their packages, with class files that end in .sig. Older JDKs, like
	 * Java 11, have the packages right below the releases, without modules.
	 */
	private static Function<String, Path> classesOf(Path javaHome, int release) {
		Path ctSym = newFileSystem(javaHome.resolve("lib/ct.sym")).getPath("/");
		String releaseName = Integer.toString(release, Character.MAX_RADIX).toUpperCase();
		Map<String, List<Path>> rootsByPackage = new HashMap<>();
		for (Path releases : children(ctSym)) {
			String releasesName = nameOf(releases);
			if (Files.isDirectory(releases) && releasesName.matches("[0-9A-Z]+") && releasesName.contains(releaseName)) {
				for (Path child : children(releases)) {
					if (Files.isDirectory(child)) {
						Path root = isModule(child) ? child : releases;
						for (Path packageFolder : folders(child)) {
							rootsByPackage.computeIfAbsent(root.relativize(packageFolder).toString(), key -> new ArrayList<>()).add(root);
						}
					}
				}
			}
		}
		return name -> {
			String signature = name.substring(0, name.length() - ".class".length()) + ".sig";
			return rootsByPackage.getOrDefault(packageOf(name), List.of()).stream()
					.map(root -> root.resolve(signature)).filter(Files::exists).findFirst().orElse(null);
		};
	}

	/**
	 * The names of the modules of the JDK have a dot. The names of the top-level packages do not.
	 */
	private static boolean isModule(Path folder) {
		return nameOf(folder).contains(".");
	}

	private static String nameOf(Path folder) {
		return folder.getFileName().toString().replace("/", "");
	}

	private static String packageOf(String resourceName) {
		int lastSlash = resourceName.lastIndexOf('/');
		return lastSlash < 0 ? "" : resourceName.substring(0, lastSlash);
	}

	private static Path existing(Path path) {
		return Files.exists(path) ? path : null;
	}

	private static List<Path> children(Path folder) {
		if (!Files.isDirectory(folder)) {
			return List.of();
		}
		List<Path> children = new ArrayList<>();
		try (DirectoryStream<Path> stream = Files.newDirectoryStream(folder)) {
			stream.forEach(children::add);
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
		return children;
	}

	private static List<Path> folders(Path root) {
		try (Stream<Path> files = Files.walk(root)) {
			return files.filter(Files::isDirectory).toList();
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
	}

	private static FileSystem newFileSystem(Path archive) {
		try {
			return FileSystems.newFileSystem(archive);
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
	}

	private static FileSystem newFileSystem(URI uri, Map<String, ?> environment) {
		try {
			return FileSystems.newFileSystem(uri, environment);
		} catch (IOException e) {
			throw new UncheckedIOException(e);
		}
	}
}
