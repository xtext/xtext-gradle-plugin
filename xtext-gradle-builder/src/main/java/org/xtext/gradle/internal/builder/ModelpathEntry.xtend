package org.xtext.gradle.internal.builder

import com.google.common.base.Predicate
import com.google.common.hash.HashCode
import com.google.common.hash.Hashing
import com.google.common.io.Files
import java.io.File
import java.nio.charset.StandardCharsets
import java.util.HashMap
import java.util.LinkedHashMap
import java.util.List
import java.util.Map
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
	val Map<URI, HashCode> modelHashes
	val HashCode hash

	new(File location, Predicate<URI> isModel) {
		this.location = location
		baseURI = if (location.isFile) {
			URI.createURI("archive:" + URI.createFileURI(location.absolutePath) + "!/")
		} else {
			URI.createFileURI(location.absolutePath + File.separator)
		}
		models = new PathTraverser().findAllResourceUris(location.path, isModel).sortBy[toString]
		modelHashes = hashModels
		hash = hashEntry
	}

	/**
	 * The entries that have a model at each path, in the order of the model path. The path of a model and its position
	 * in that list identify it, like the name of a class on the classpath. That does not depend on where the entries
	 * are or what they are called. Several entries can have a model at the same path. Xtext reads all of them. The
	 * position tells them apart.
	 */
	def static Map<String, List<ModelpathEntry>> byModelPath(List<ModelpathEntry> modelpath) {
		val result = new LinkedHashMap<String, List<ModelpathEntry>>
		for (entry : modelpath) {
			for (model : entry.models) {
				result.computeIfAbsent(entry.relativePath(model))[newArrayList] += entry
			}
		}
		result
	}

	/**
	 * The path of a model of this entry within the entry.
	 */
	def String relativePath(URI model) {
		model.toString.substring(baseURI.toString.length)
	}

	/**
	 * The URI of the model at the given path within this entry.
	 */
	def URI modelAt(String path) {
		URI.createURI(baseURI.toString + path)
	}

	/**
	 * The models of this version of the entry that the given version did not have, or had with other contents.
	 */
	def List<URI> modelsChangedSince(ModelpathEntry before) {
		models.filter[modelHashes.get(it) != before.modelHashes.get(it)].toList
	}

	/**
	 * The models that the given version of the entry had and this version does not have.
	 */
	def List<URI> modelsRemovedSince(ModelpathEntry before) {
		before.models.filter[!modelHashes.containsKey(it)].toList
	}

	private def hashModels() {
		val hashes = new HashMap<URI, HashCode>
		readModels [ model, content |
			hashes.put(model, Hashing.sha256.hashBytes(content))
		]
		hashes
	}

	private def hashEntry() {
		val hasher = Hashing.sha256.newHasher
		for (model : models) {
			hasher.putString(model.relativePath, StandardCharsets.UTF_8)
			hasher.putBytes(modelHashes.get(model).asBytes)
		}
		hasher.hash
	}

	private def void readModels((URI, byte[])=>void reader) {
		if (location.isFile) {
			val archive = new ZipFile(location)
			try {
				for (model : models) {
					reader.apply(model, archive.getInputStream(archive.getEntry(model.relativePath)).readAllBytes)
				}
			} finally {
				archive.close
			}
		} else {
			for (model : models) {
				reader.apply(model, Files.toByteArray(new File(model.toFileString)))
			}
		}
	}
}
