package org.xtext.gradle.internal.builder

import com.google.common.base.Predicate
import com.google.common.hash.HashCode
import com.google.common.hash.Hashing
import com.google.common.io.Files
import java.io.File
import java.nio.charset.StandardCharsets
import java.util.List
import java.util.zip.ZipFile
import org.eclipse.emf.common.util.URI
import org.eclipse.xtend.lib.annotations.Accessors
import org.eclipse.xtext.mwe.PathTraverser

/**
 * A folder or archive on the model path, together with the models in it.
 * The paths and contents of its models identify it. Its other files do not matter.
 */
@Accessors(PUBLIC_GETTER)
class ModelpathEntry {
	val File location
	val URI baseURI
	val List<URI> models
	val HashCode hash

	new(File location, Predicate<URI> isModel) {
		this.location = location
		baseURI = if (location.isFile) {
			URI.createURI("archive:" + URI.createFileURI(location.absolutePath) + "!/")
		} else {
			URI.createFileURI(location.absolutePath + File.separator)
		}
		models = new PathTraverser().findAllResourceUris(location.path, isModel).sortBy[toString]
		hash = computeHash
	}

	def String relativePath(URI model) {
		model.toString.substring(baseURI.toString.length)
	}

	private def computeHash() {
		val hasher = Hashing.sha256.newHasher
		readModels [ path, content |
			hasher.putString(path, StandardCharsets.UTF_8)
			hasher.putInt(content.length)
			hasher.putBytes(content)
		]
		hasher.hash
	}

	private def void readModels((String, byte[])=>void reader) {
		if (location.isFile) {
			val archive = new ZipFile(location)
			try {
				for (path : models.map[relativePath]) {
					reader.apply(path, archive.getInputStream(archive.getEntry(path)).readAllBytes)
				}
			} finally {
				archive.close
			}
		} else {
			for (model : models) {
				reader.apply(model.relativePath, Files.toByteArray(new File(model.toFileString)))
			}
		}
	}
}
