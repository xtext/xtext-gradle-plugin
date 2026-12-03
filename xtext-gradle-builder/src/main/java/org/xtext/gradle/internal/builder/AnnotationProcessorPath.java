package org.xtext.gradle.internal.builder;

import java.io.File;
import java.net.MalformedURLException;
import java.net.URL;
import java.net.URLClassLoader;
import java.util.List;

import org.eclipse.emf.ecore.resource.ResourceSet;
import org.eclipse.xtend.core.macro.FilteringClassLoader;
import org.eclipse.xtend.core.macro.ProcessorInstanceForJvmTypeProvider.ProcessorClassloaderAdapter;
import org.eclipse.xtend.lib.macro.TransformationContext;

/**
 * Lets Xtend run active annotations from the annotation processor path. Otherwise Xtend runs them from the classpath.
 * Then a change to any class on the classpath could change the generated code.
 * <p>
 * The active annotations share some libraries with Xtend. Xtend shares the same libraries with the active annotations
 * that it loads from the classpath. Xtend's own active annotations, like {@code @Accessors}, come from these
 * libraries. So they need nothing on the annotation processor path.
 */
class AnnotationProcessorPath {
	private static final List<String> SHARED_PACKAGES = List.of("org.eclipse.xtext.xbase.lib", "org.eclipse.xtend.lib",
			"org.eclipse.xtend2.lib", "com.google.common");

	/**
	 * Attaches the class loader for the active annotations to the resource set. Xtend closes it when the adapter is
	 * removed from the resource set.
	 */
	static void attach(ResourceSet resourceSet, List<File> annotationProcessorPath, URLClassLoader classpath) {
		resourceSet.eAdapters().add(new ProcessorClassloaderAdapter(new ProcessorLoader(annotationProcessorPath, classpath)));
	}

	private static class ProcessorLoader extends NonCachingURLClassLoader {
		private final URLClassLoader classpath;

		ProcessorLoader(List<File> annotationProcessorPath, URLClassLoader classpath) {
			super(toURLs(annotationProcessorPath),
					new FilteringClassLoader(TransformationContext.class.getClassLoader(), SHARED_PACKAGES));
			this.classpath = classpath;
		}

		@Override
		protected Class<?> findClass(String name) throws ClassNotFoundException {
			try {
				return super.findClass(name);
			} catch (ClassNotFoundException notOnProcessorPath) {
				if (classpath.findResource(name.replace('.', '/') + ".class") != null) {
					throw new ClassNotFoundException(name
							+ " is on the classpath, but not on the annotation processor path. Active annotations only run from the annotation processor path. Add the library that contains it to the annotationProcessor configuration.",
							notOnProcessorPath);
				}
				throw notOnProcessorPath;
			}
		}

		private static URL[] toURLs(List<File> files) {
			URL[] urls = new URL[files.size()];
			for (int i = 0; i < urls.length; i++) {
				try {
					urls[i] = files.get(i).toURI().toURL();
				} catch (MalformedURLException e) {
					throw new IllegalArgumentException(e);
				}
			}
			return urls;
		}
	}
}
