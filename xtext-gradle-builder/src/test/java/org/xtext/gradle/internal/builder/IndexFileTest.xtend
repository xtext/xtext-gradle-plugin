package org.xtext.gradle.internal.builder

import com.google.common.hash.HashCode
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.nio.charset.StandardCharsets
import java.nio.file.Files
import java.util.Arrays
import java.util.HashMap
import java.util.List
import java.util.Map
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.eclipse.emf.common.util.URI
import org.eclipse.emf.ecore.EClass
import org.eclipse.emf.ecore.EReference
import org.eclipse.emf.ecore.EcoreFactory
import org.eclipse.xtext.build.IndexState
import org.eclipse.xtext.build.Source2GeneratedMapping
import org.eclipse.xtext.naming.QualifiedName
import org.eclipse.xtext.resource.IEObjectDescription
import org.eclipse.xtext.resource.IResourceDescription
import org.eclipse.xtext.resource.impl.ResourceDescriptionsData
import org.eclipse.xtext.resource.persistence.SerializableEObjectDescription
import org.eclipse.xtext.resource.persistence.SerializableReferenceDescription
import org.eclipse.xtext.resource.persistence.SerializableResourceDescription
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

import static org.eclipse.emf.ecore.EcorePackage.Literals.*
import static org.junit.Assert.*

class IndexFileTest {

	@Rule public val temp = new TemporaryFolder

	File indexFile

	@Before
	def void setup() {
		indexFile = new File(temp.root, "index/state.bin")
	}

	@Test
	def void aStateIsReadAsItWasWritten() {
		val workspace = new File(temp.root, "workspace")
		val projectDir = new File(workspace, "project")
		val modelpath = modelpathIn(workspace, "models", "models.jar")
		val state = state(projectDir, modelpath)

		IndexFile.write(indexFile, projectDir, modelpath, state)

		assertEquals(describe(state), describe(IndexFile.read(indexFile, projectDir, modelpath)))
	}

	@Test
	def void aStateIsReadInAnotherLocation() {
		val before = new File(temp.root, "before")
		val after = new File(temp.root, "after/with space")
		val modelpathBefore = modelpathIn(before, "models", "models.jar")
		val modelpathAfter = modelpathIn(after, "moved models", "renamed.jar")
		IndexFile.write(indexFile, new File(before, "project"), modelpathBefore, state(new File(before, "project"), modelpathBefore))

		val read = IndexFile.read(indexFile, new File(after, "moved project"), modelpathAfter)

		assertEquals(describe(state(new File(after, "moved project"), modelpathAfter)), describe(read))
		assertFalse(new String(Files.readAllBytes(indexFile.toPath), StandardCharsets.ISO_8859_1).contains(temp.root.name))
	}

	@Test
	def void aSourceInAFolderWithAColonInItsNameKeepsItsLocation() {
		val projectDir = new File(temp.root, "project")
		val source = fileURI(new File(projectDir, "my:src/Source.mydsl"))
		val state = stateOf(resource(source, #[], #[], #[]))

		IndexFile.write(indexFile, projectDir, #[], state)

		assertEquals(describe(state), describe(IndexFile.read(indexFile, projectDir, #[])))
	}

	@Test
	def void theModelsOfARemovedEntryGetURIsThatNoFileHas() {
		val projectDir = new File(temp.root, "project")
		val modelpath = modelpathIn(temp.root, "models", "models.jar")
		val folder = modelpath.get(0)
		IndexFile.write(indexFile, projectDir, modelpath, state(projectDir, modelpath))

		val read = IndexFile.read(indexFile, projectDir, #[folder])

		val expected = state(projectDir, [folder.modelAt(it)]) [
			switch it {
				case "archive/Only.mydsl": URI.createURI("removed-model:/0/archive/Only.mydsl")
				case "common/Shared.mydsl": URI.createURI("removed-model:/1/common/Shared.mydsl")
			}
		]
		assertEquals(describe(expected), describe(read))
	}

	@Test
	def void anIndexOfAnotherFormatIsNotRead() {
		val projectDir = new File(temp.root, "project")
		val modelpath = modelpathIn(temp.root, "models", "models.jar")
		IndexFile.write(indexFile, projectDir, modelpath, state(projectDir, modelpath))
		val content = Files.readAllBytes(indexFile.toPath)
		content.set(0, (content.get(0) + 1) as byte)
		Files.write(indexFile.toPath, content)

		assertUnreadable("another format", indexFile, projectDir, modelpath)
	}

	@Test
	def void aTruncatedIndexIsNotRead() {
		val projectDir = new File(temp.root, "project")
		val modelpath = modelpathIn(temp.root, "models", "models.jar")
		IndexFile.write(indexFile, projectDir, modelpath, state(projectDir, modelpath))
		val content = Files.readAllBytes(indexFile.toPath)
		val truncated = new File(temp.root, "truncated.bin")

		for (length : 0 ..< content.length) {
			Files.write(truncated.toPath, Arrays.copyOf(content, length))
			assertUnreadable("truncated to " + length + " of " + content.length + " bytes", truncated, projectDir, modelpath)
		}
	}

	@Test
	def void anIndexWithAnUnknownClassIsNotRead() {
		val projectDir = new File(temp.root, "project")
		val unknown = EcoreFactory.eINSTANCE.createEClass => [name = "Unknown"]
		EcoreFactory.eINSTANCE.createEPackage => [
			name = "unknown"
			nsURI = "http://www.example.org/unknown"
			EClassifiers += unknown
		]
		val source = fileURI(new File(projectDir, "src/Source.mydsl"))
		IndexFile.write(indexFile, projectDir, #[], stateOf(resource(source, #[exported(source, "/0", "Source", unknown, emptyMap)], #[], #[])))

		assertUnreadable("unknown class", indexFile, projectDir, #[])
	}

	/**
	 * A state with sources inside and outside of the project. The sources refer to each other, to a Java type and to
	 * the models on the model path. The first entry of the model path is a folder, the second an archive. Both have a
	 * model at the same path.
	 */
	private def BuildState state(File projectDir, List<ModelpathEntry> modelpath) {
		state(projectDir, [modelpath.get(0).modelAt(it)], [modelpath.get(1).modelAt(it)])
	}

	private def BuildState state(File projectDir, (String)=>URI inFolder, (String)=>URI inArchive) {
		val inside = fileURI(new File(projectDir, "src/pkg/Inside.mydsl"))
		val outside = fileURI(new File(projectDir.parentFile, "shared/Outside.mydsl"))
		val javaString = URI.createURI("java:/Objects/java.lang.String")
		val onlyInFolder = inFolder.apply("folder/Only.mydsl")
		val sharedInFolder = inFolder.apply("common/Shared.mydsl")
		val onlyInArchive = inArchive.apply("archive/Only.mydsl")
		val sharedInArchive = inArchive.apply("common/Shared.mydsl")

		val sources = #[
			resource(inside,
				#[
					exported(inside, "/0", "pkg.Inside", ECLASS, #{"abstract" -> "false", "interface" -> "true"}),
					exported(inside, "/0/@eStructuralFeatures.0", "pkg.Inside.name", EATTRIBUTE, emptyMap)
				],
				#[
					reference(inside.appendFragment("/0"), onlyInFolder.appendFragment("/0"), null, ECLASS__ESUPER_TYPES, 0),
					reference(inside.appendFragment("/0"), sharedInFolder.appendFragment("/0"), null, ECLASS__ESUPER_TYPES, 1),
					reference(inside.appendFragment("/0/@eStructuralFeatures.0"), javaString.appendFragment("java.lang.String"),
						inside.appendFragment("/0"), ETYPED_ELEMENT__ETYPE, -1)
				],
				#["folder.only", "common.shared", "java.lang.string"]
			),
			resource(outside,
				#[exported(outside, "/0", "shared.Outside", ECLASS, #{"abstract" -> "true"})],
				#[
					reference(outside.appendFragment("/0"), onlyInArchive.appendFragment("/0"), outside.appendFragment("/"), ECLASS__ESUPER_TYPES, 2),
					reference(outside.appendFragment("/0"), sharedInArchive.appendFragment("/0"), outside.appendFragment("/"), ECLASS__ESUPER_TYPES, 3),
					reference(outside.appendFragment("/0"), inside.appendFragment("/0"), null, ECLASS__ESUPER_TYPES, 4)
				],
				#["archive.only", "common.shared", "pkg.inside"]
			)
		]

		val generated = new Source2GeneratedMapping
		generated.addSource2Generated(inside, fileURI(new File(projectDir, "src-gen/pkg/Inside.java")), "DEFAULT_OUTPUT")
		generated.addSource2Generated(outside, fileURI(new File(projectDir, "src-gen/pkg/Inside.java")), "DEFAULT_OUTPUT")
		generated.addSource2Generated(outside, fileURI(new File(projectDir, "docs/Outside.html")), "docs")

		val classes = new ClasspathSnapshot(#{
			"com.example.Foo" -> HashCode.fromLong(1),
			"com.example.Outer$Inner" -> HashCode.fromLong(-2),
			"TopLevel" -> HashCode.fromLong(Long.MAX_VALUE)
		})

		val models = new ModelpathSnapshot(#{
			"folder/Only.mydsl" -> #[exporting(0, onlyInFolder, "folder.Only")],
			"common/Shared.mydsl" -> #[exporting(0, sharedInFolder, "common.SharedInFolder"), exporting(1, sharedInArchive, "common.SharedInArchive")],
			"archive/Only.mydsl" -> #[exporting(1, onlyInArchive, "archive.Only")]
		})

		new BuildState(new IndexState(new ResourceDescriptionsData(sources), generated), classes, models)
	}

	private def BuildState stateOf(IResourceDescription source) {
		val index = new IndexState(new ResourceDescriptionsData(#[source]), new Source2GeneratedMapping)
		new BuildState(index, new ClasspathSnapshot(emptyMap), new ModelpathSnapshot(emptyMap))
	}

	private def List<ModelpathEntry> modelpathIn(File base, String folderName, String archiveName) {
		#[modelFolder(new File(base, folderName)), modelArchive(new File(base, archiveName))]
	}

	private def ModelpathEntry modelFolder(File location) {
		for (path : #["folder/Only.mydsl", "common/Shared.mydsl"]) {
			val file = new File(location, path)
			file.parentFile.mkdirs
			Files.writeString(file.toPath, path)
		}
		new ModelpathEntry(location)[fileExtension == "mydsl"]
	}

	private def ModelpathEntry modelArchive(File location) {
		location.parentFile.mkdirs
		val zip = new ZipOutputStream(new FileOutputStream(location))
		try {
			for (path : #["archive/Only.mydsl", "common/Shared.mydsl"]) {
				zip.putNextEntry(new ZipEntry(path))
				zip.write(path.getBytes(StandardCharsets.UTF_8))
				zip.closeEntry
			}
		} finally {
			zip.close
		}
		new ModelpathEntry(location)[fileExtension == "mydsl"]
	}

	private def URI modelAt(ModelpathEntry entry, String path) {
		URI.createURI(entry.baseURI.toString + path)
	}

	private def URI fileURI(File file) {
		URI.createFileURI(file.absolutePath)
	}

	private def ModelpathSnapshot.Model exporting(int entry, URI model, String name) {
		new ModelpathSnapshot.Model(entry, resource(model, #[exported(model, "/0", name, ECLASS, #{"model" -> name})], #[], #[]))
	}

	private def IResourceDescription resource(URI uri, List<SerializableEObjectDescription> exported,
		List<SerializableReferenceDescription> references, List<String> importedNames) {
		new SerializableResourceDescription => [
			setURI(uri)
			descriptions = exported
			it.references = references
			it.importedNames = importedNames.map[QualifiedName.create(split("\\."))]
		]
	}

	private def SerializableEObjectDescription exported(URI resource, String fragment, String name, EClass eClass,
		Map<String, String> data) {
		new SerializableEObjectDescription => [
			EObjectURI = resource.appendFragment(fragment)
			it.EClass = eClass
			qualifiedName = QualifiedName.create(name.split("\\."))
			userData = new HashMap(data)
		]
	}

	private def SerializableReferenceDescription reference(URI source, URI target, URI container, EReference eReference,
		int indexInList) {
		new SerializableReferenceDescription => [
			sourceEObjectUri = source
			targetEObjectUri = target
			containerEObjectURI = container
			it.EReference = eReference
			it.indexInList = indexInList
		]
	}

	private def void assertUnreadable(String message, File file, File projectDir, List<ModelpathEntry> modelpath) {
		try {
			IndexFile.read(file, projectDir, modelpath)
			fail("The index was read although it has " + message)
		} catch (IOException expected) {
		}
	}

	/**
	 * Describes everything that a state holds, independent of the order of its sources and generated files.
	 */
	private def String describe(BuildState state) {
		val lines = <String>newArrayList
		val models = state.modelpath.models
		for (path : models.keySet.sort) {
			for (model : models.get(path)) {
				lines += "model " + path + " at " + model.description.URI + " in entry " + model.entry
				lines += model.description.exportedObjects.map[describe(it)]
			}
		}
		for (source : state.index.resourceDescriptions.allResourceDescriptions.sortBy[it.URI.toString]) {
			lines += "source " + source.URI
			lines += source.exportedObjects.map[describe(it)]
			lines += source.referenceDescriptions.map [
				"  refers from " + sourceEObjectUri + " to " + targetEObjectUri + " in " + containerEObjectURI + " by "
					+ nameOf(it.EReference) + " at " + indexInList
			]
			lines += source.importedNames.map["  imports " + it]
		}
		val generated = state.index.fileMappings
		for (file : generated.allGenerated.sortBy[toString]) {
			lines += "generated " + file + " into " + generated.getOutputConfigName(file) + " from "
				+ generated.getSource(file).map[toString].sort.join(", ")
		}
		val classes = state.classpath.classes
		for (className : classes.keySet.sort) {
			lines += "class " + className + " " + classes.get(className)
		}
		lines.join("\n")
	}

	private def String describe(IEObjectDescription exported) {
		"  exports " + exported.qualifiedName + " as " + nameOf(exported.EClass) + " at " + exported.EObjectURI + " with "
			+ exported.userDataKeys.sort.map[it + "=" + exported.getUserData(it)].join(", ")
	}

	private def String nameOf(EClass eClass) {
		eClass.EPackage.nsURI + "#" + eClass.name
	}

	private def String nameOf(EReference eReference) {
		nameOf(eReference.EContainingClass) + "." + eReference.name
	}
}
