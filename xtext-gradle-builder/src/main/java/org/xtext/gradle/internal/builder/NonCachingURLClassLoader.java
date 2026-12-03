package org.xtext.gradle.internal.builder;

import java.io.IOException;
import java.net.MalformedURLException;
import java.net.URISyntaxException;
import java.net.URL;
import java.net.URLClassLoader;
import java.net.URLConnection;
import java.net.URLStreamHandler;

/**
 * Disables the caching of jar URLs, so that builds don't read stale jar files.
 */
class NonCachingURLClassLoader extends URLClassLoader {

	NonCachingURLClassLoader(URL[] urls, ClassLoader parent) {
		super(urls, parent);
	}

	@Override
	public URL findResource(String name) {
		URL resource = super.findResource(name);
		if (resource == null || !"jar".equals(resource.getProtocol())) {
			return resource;
		}
		try {
			return URL.of(resource.toURI(), new NonCachingHandler(resource));
		} catch (URISyntaxException | MalformedURLException e) {
			throw new IllegalStateException("Cannot read " + resource, e);
		}
	}

	private static class NonCachingHandler extends URLStreamHandler {
		private final URL resource;

		NonCachingHandler(URL resource) {
			this.resource = resource;
		}

		@Override
		protected URLConnection openConnection(URL url) throws IOException {
			URLConnection connection = resource.openConnection();
			connection.setUseCaches(false);
			return connection;
		}
	}
}
