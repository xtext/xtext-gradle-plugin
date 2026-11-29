package org.xtext.gradle.builder;

import java.io.IOException;
import java.io.InputStream;
import java.net.URL;
import java.net.URLClassLoader;
import java.net.URLConnection;

/**
 * Opens each resource on its own, not through the jar files that the JVM shares between class loaders. A class loader
 * that is closed also closes the shared files it read from, for all other class loaders, which breaks a build that is
 * still reading from them. This class loader closes the file of a resource when its stream is closed, so closing the
 * class loader affects no other one.
 */
class NonCachingURLClassLoader extends URLClassLoader {

	NonCachingURLClassLoader(URL[] urls, ClassLoader parent) {
		super(urls, parent);
	}

	@Override
	public InputStream getResourceAsStream(String name) {
		URL url = getResource(name);
		if (url == null) {
			return null;
		}
		try {
			URLConnection connection = url.openConnection();
			connection.setUseCaches(false);
			return connection.getInputStream();
		} catch (IOException e) {
			return null;
		}
	}
}
