package org.xtext.gradle.internal.builder;

import java.io.BufferedInputStream;
import java.io.BufferedOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.eclipse.emf.common.util.URI;
import org.eclipse.emf.ecore.EClass;
import org.eclipse.emf.ecore.EClassifier;
import org.eclipse.emf.ecore.EPackage;
import org.eclipse.emf.ecore.EReference;
import org.eclipse.emf.ecore.EStructuralFeature;
import org.eclipse.xtext.build.IndexState;
import org.eclipse.xtext.build.Source2GeneratedMapping;
import org.eclipse.xtext.naming.QualifiedName;
import org.eclipse.xtext.resource.IEObjectDescription;
import org.eclipse.xtext.resource.IReferenceDescription;
import org.eclipse.xtext.resource.IResourceDescription;
import org.eclipse.xtext.resource.impl.ResourceDescriptionsData;
import org.eclipse.xtext.resource.persistence.SerializableEObjectDescription;
import org.eclipse.xtext.resource.persistence.SerializableReferenceDescription;
import org.eclipse.xtext.resource.persistence.SerializableResourceDescription;
import org.eclipse.xtext.util.UriUtil;

import com.google.common.collect.Lists;
import com.google.common.hash.HashCode;

/**
 * The index of the sources of a generator task and the files generated from them, as it is stored on disk. The file
 * also contains what the models on the model path exported and the classes on the classpath that the sources refer to.
 * <p>
 * The file has no absolute paths, so that a build in another location can read it. It stores a location on the model
 * path as the path within its entry and the position of that entry. The position only counts the entries with a model
 * at the same path, see {@link ModelpathEntry#byModelPath}. It stores other files relative to the project directory. It
 * writes a string that occurs more than once only the first time, and then refers to it by its number. It does the same
 * for folders and qualified names. Many of them share their parents, so it writes a new one as a reference to its
 * parent and its last segment.
 */
public class IndexFile {
	private static final int FORMAT = 1;

	private static final int NO_URI = 0;
	private static final int IN_PROJECT = 1;
	private static final int ELSEWHERE = 2;
	private static final int ON_MODELPATH = 3;

	/**
	 * Reads one index file at a time. Reading creates the URIs of all objects in the file. EMF interns the parts of
	 * each URI in pools that all threads share. Reads that run at the same time slow each other down far more than they
	 * gain from running in parallel.
	 */
	public static synchronized BuildState read(File file, File projectDir, List<ModelpathEntry> modelpath) throws IOException {
		try (Reader reader = new Reader(file, projectDir, modelpath)) {
			if (reader.readNumber() != FORMAT) {
				throw new IOException("The index has another format");
			}
			ModelpathSnapshot models = reader.readModelpathSnapshot();
			IndexState index = reader.readIndexState();
			return new BuildState(index, reader.readClasspathSnapshot(), models);
		} catch (RuntimeException e) {
			throw new IOException("The index is damaged", e);
		}
	}

	/**
	 * Writes the index to a temporary file first and then replaces the old one. If writing fails, the old one stays.
	 */
	public static void write(File file, File projectDir, List<ModelpathEntry> modelpath, BuildState state)
			throws IOException {
		file.getParentFile().mkdirs();
		File temporary = new File(file.getPath() + ".tmp");
		try (Writer writer = new Writer(temporary, projectDir, modelpath)) {
			writer.writeNumber(FORMAT);
			writer.writeModelpathSnapshot(state.modelpath());
			writer.writeIndexState(state.index());
			writer.writeClasspathSnapshot(state.classpath());
		}
		Files.move(temporary.toPath(), file.toPath(), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE);
	}

	/**
	 * Where a file is, independent of the location of the project.
	 */
	private static class Location {
		final int kind;
		final String folder;
		final String name;

		Location(int kind, String path) {
			this.kind = kind;
			int nameStart = path.lastIndexOf('/') + 1;
			this.folder = path.substring(0, nameStart);
			this.name = path.substring(nameStart);
		}
	}

	private record LocationKey(int kind, int folder, int name) {
	}

	private static class Writer implements AutoCloseable {
		private final DataOutputStream out;
		private final URI projectDir;
		private final String projectDirPrefix;
		private final List<ModelpathEntry> modelpath;
		private final Map<String, List<ModelpathEntry>> entriesByModel;
		private final Map<String, Integer> strings = new HashMap<>(1 << 14);
		private final Map<QualifiedName, Integer> qualifiedNames = new HashMap<>(1 << 14);
		private final Map<String, Integer> folders = new HashMap<>(1 << 12);
		private final Map<URI, Location> locations = new HashMap<>(1 << 12);

		Writer(File file, File projectDir, List<ModelpathEntry> modelpath) throws IOException {
			this.out = new DataOutputStream(new BufferedOutputStream(new FileOutputStream(file), 1 << 16));
			this.projectDir = UriUtil.createFolderURI(projectDir);
			this.projectDirPrefix = this.projectDir.toString();
			this.modelpath = modelpath;
			this.entriesByModel = ModelpathEntry.byModelPath(modelpath);
		}

		void writeModelpathSnapshot(ModelpathSnapshot snapshot) throws IOException {
			writeNumber(snapshot.getModels().size());
			for (Map.Entry<String, List<ModelpathSnapshot.Model>> models : snapshot.getModels().entrySet()) {
				writeString(models.getKey());
				writeNumber(models.getValue().size());
				for (ModelpathSnapshot.Model model : models.getValue()) {
					writeNumber(model.entry());
					writeExportedObjects(model.description());
				}
			}
		}

		void writeIndexState(IndexState state) throws IOException {
			List<IResourceDescription> descriptions = Lists.newArrayList(state.getResourceDescriptions().getAllResourceDescriptions());
			writeNumber(descriptions.size());
			for (IResourceDescription description : descriptions) {
				writeResourceDescription(description);
			}
			Source2GeneratedMapping fileMappings = state.getFileMappings();
			List<URI> generatedFiles = fileMappings.getAllGenerated();
			writeNumber(generatedFiles.size());
			for (URI generated : generatedFiles) {
				writeURI(generated);
				writeString(fileMappings.getOutputConfigName(generated));
				List<URI> sources = fileMappings.getSource(generated);
				writeNumber(sources.size());
				for (URI source : sources) {
					writeURI(source);
				}
			}
		}

		void writeClasspathSnapshot(ClasspathSnapshot snapshot) throws IOException {
			List<String> classNames = new ArrayList<>(snapshot.getClasses().keySet());
			Collections.sort(classNames);
			writeNumber(classNames.size());
			for (String className : classNames) {
				writeQualifiedName(QualifiedName.create(className.split("\\.")));
				out.writeLong(snapshot.getClasses().get(className).asLong());
			}
		}

		private void writeResourceDescription(IResourceDescription description) throws IOException {
			writeURI(description.getURI());
			writeExportedObjects(description);
			List<IReferenceDescription> references = Lists.newArrayList(description.getReferenceDescriptions());
			writeNumber(references.size());
			for (IReferenceDescription reference : references) {
				writeURI(reference.getSourceEObjectUri());
				writeURI(reference.getTargetEObjectUri());
				writeURI(reference.getContainerEObjectURI());
				writeEReference(reference.getEReference());
				writeNumber(reference.getIndexInList() + 1);
			}
			List<QualifiedName> importedNames = Lists.newArrayList(description.getImportedNames());
			writeNumber(importedNames.size());
			for (QualifiedName importedName : importedNames) {
				writeQualifiedName(importedName);
			}
		}

		private void writeExportedObjects(IResourceDescription description) throws IOException {
			List<IEObjectDescription> exportedObjects = Lists.newArrayList(description.getExportedObjects());
			writeNumber(exportedObjects.size());
			for (IEObjectDescription exported : exportedObjects) {
				writeURI(exported.getEObjectURI());
				writeEClass(exported.getEClass());
				writeQualifiedName(exported.getQualifiedName());
				String[] userDataKeys = exported.getUserDataKeys();
				writeNumber(userDataKeys.length);
				for (String key : userDataKeys) {
					writeString(key);
					writeString(exported.getUserData(key));
				}
			}
		}

		private void writeURI(URI uri) throws IOException {
			if (uri == null) {
				writeNumber(NO_URI);
				return;
			}
			Location location = locations.computeIfAbsent(uri.trimFragment(), this::encode);
			writeNumber(location.kind);
			writeFolder(location.folder);
			writeString(location.name);
			writeString(uri.fragment());
		}

		private Location encode(URI location) {
			String string = location.toString();
			ModelpathEntry entry = findModelpathEntry(string);
			if (entry != null) {
				String path = entry.relativePath(location);
				int position = entriesByModel.getOrDefault(path, List.of()).indexOf(entry);
				if (position >= 0) {
					return new Location(ON_MODELPATH + position, path);
				}
			}
			if (string.startsWith(projectDirPrefix)) {
				return new Location(IN_PROJECT, string.substring(projectDirPrefix.length()));
			}
			if (location.isFile()) {
				return new Location(IN_PROJECT, location.deresolve(projectDir, true, true, false).toString());
			}
			return new Location(ELSEWHERE, string);
		}

		private ModelpathEntry findModelpathEntry(String location) {
			ModelpathEntry found = null;
			for (ModelpathEntry entry : modelpath) {
				String base = entry.getBaseURI().toString();
				if (location.startsWith(base) && (found == null || base.length() > found.getBaseURI().toString().length())) {
					found = entry;
				}
			}
			return found;
		}

		private void writeEClass(EClass eClass) throws IOException {
			writeString(eClass.getEPackage().getNsURI());
			writeString(eClass.getName());
		}

		private void writeEReference(EReference eReference) throws IOException {
			writeEClass(eReference.getEContainingClass());
			writeString(eReference.getName());
		}

		/**
		 * Writes 0 for the empty name. Writes the number of a name that was written before as an even number. Writes 1
		 * for a new name, followed by its parent and its last segment.
		 */
		private void writeQualifiedName(QualifiedName name) throws IOException {
			if (name.isEmpty()) {
				writeNumber(0);
				return;
			}
			Integer known = qualifiedNames.get(name);
			if (known != null) {
				writeNumber((known + 1) << 1);
				return;
			}
			writeNumber(1);
			writeQualifiedName(name.skipLast(1));
			writeString(name.getLastSegment());
			qualifiedNames.put(name, qualifiedNames.size());
		}

		/**
		 * Writes 0 for the root folder. Writes the number of a folder that was written before as an even number. Writes
		 * 1 for a new folder, followed by its parent and its own name.
		 */
		private void writeFolder(String folder) throws IOException {
			if (folder.isEmpty()) {
				writeNumber(0);
				return;
			}
			Integer known = folders.get(folder);
			if (known != null) {
				writeNumber((known + 1) << 1);
				return;
			}
			int nameStart = folder.lastIndexOf('/', folder.length() - 2) + 1;
			writeNumber(1);
			writeFolder(folder.substring(0, nameStart));
			writeString(folder.substring(nameStart));
			folders.put(folder, folders.size());
		}

		/**
		 * Writes 0 for null. Writes the number of a string that was written before as an even number. Writes the length
		 * of a new string as an odd number, followed by the string.
		 */
		private void writeString(String string) throws IOException {
			if (string == null) {
				writeNumber(0);
				return;
			}
			Integer known = strings.get(string);
			if (known != null) {
				writeNumber((known + 1) << 1);
				return;
			}
			strings.put(string, strings.size());
			byte[] bytes = string.getBytes(StandardCharsets.UTF_8);
			writeNumber((bytes.length << 1) | 1);
			out.write(bytes);
		}

		/**
		 * Writes a number that is not negative in as few bytes as possible, seven bits per byte.
		 */
		void writeNumber(int number) throws IOException {
			while ((number & ~0x7F) != 0) {
				out.writeByte((number & 0x7F) | 0x80);
				number >>>= 7;
			}
			out.writeByte(number);
		}

		@Override
		public void close() throws IOException {
			out.close();
		}
	}

	private static class Reader implements AutoCloseable {
		private final DataInputStream in;
		private final URI projectDir;
		private final Map<String, List<ModelpathEntry>> entriesByModel;
		private final List<String> strings = new ArrayList<>(1 << 14);
		private final List<QualifiedName> qualifiedNames = new ArrayList<>(1 << 14);
		private final List<String> folders = new ArrayList<>(1 << 12);
		private final Map<LocationKey, URI> locations = new HashMap<>(1 << 12);
		private final Map<Long, EClass> eClasses = new HashMap<>();

		Reader(File file, File projectDir, List<ModelpathEntry> modelpath) throws IOException {
			this.in = new DataInputStream(new BufferedInputStream(new FileInputStream(file), 1 << 16));
			this.projectDir = UriUtil.createFolderURI(projectDir);
			this.entriesByModel = ModelpathEntry.byModelPath(modelpath);
		}

		ModelpathSnapshot readModelpathSnapshot() throws IOException {
			int pathCount = readNumber();
			Map<String, List<ModelpathSnapshot.Model>> models = new LinkedHashMap<>(pathCount);
			for (int i = 0; i < pathCount; i++) {
				String path = readString();
				int modelCount = readNumber();
				List<ModelpathSnapshot.Model> modelsAtPath = new ArrayList<>(modelCount);
				for (int position = 0; position < modelCount; position++) {
					int entry = readNumber();
					SerializableResourceDescription description = new SerializableResourceDescription();
					description.setURI(onModelpath(position, path));
					description.setDescriptions(readExportedObjects());
					description.setReferences(List.of());
					description.setImportedNames(List.of());
					modelsAtPath.add(new ModelpathSnapshot.Model(entry, description));
				}
				models.put(path, modelsAtPath);
			}
			return new ModelpathSnapshot(models);
		}

		IndexState readIndexState() throws IOException {
			int descriptionCount = readNumber();
			List<IResourceDescription> descriptions = new ArrayList<>(descriptionCount);
			for (int i = 0; i < descriptionCount; i++) {
				descriptions.add(readResourceDescription());
			}
			Source2GeneratedMapping fileMappings = new Source2GeneratedMapping();
			int generatedCount = readNumber();
			for (int i = 0; i < generatedCount; i++) {
				URI generated = readURI();
				String outputConfigName = readString();
				int sourceCount = readNumber();
				for (int j = 0; j < sourceCount; j++) {
					fileMappings.addSource2Generated(readURI(), generated, outputConfigName);
				}
			}
			return new IndexState(new ResourceDescriptionsData(descriptions), fileMappings);
		}

		ClasspathSnapshot readClasspathSnapshot() throws IOException {
			int classCount = readNumber();
			Map<String, HashCode> classes = new HashMap<>(classCount);
			for (int i = 0; i < classCount; i++) {
				classes.put(readQualifiedName().toString(), HashCode.fromLong(in.readLong()));
			}
			return new ClasspathSnapshot(classes);
		}

		private IResourceDescription readResourceDescription() throws IOException {
			SerializableResourceDescription description = new SerializableResourceDescription();
			description.setURI(readURI());
			description.setDescriptions(readExportedObjects());
			int referenceCount = readNumber();
			List<SerializableReferenceDescription> references = new ArrayList<>(referenceCount);
			for (int i = 0; i < referenceCount; i++) {
				SerializableReferenceDescription reference = new SerializableReferenceDescription();
				reference.setSourceEObjectUri(readURI());
				reference.setTargetEObjectUri(readURI());
				reference.setContainerEObjectURI(readURI());
				reference.setEReference(readEReference());
				reference.setIndexInList(readNumber() - 1);
				references.add(reference);
			}
			description.setReferences(references);
			int importedCount = readNumber();
			List<QualifiedName> importedNames = new ArrayList<>(importedCount);
			for (int i = 0; i < importedCount; i++) {
				importedNames.add(readQualifiedName());
			}
			description.setImportedNames(importedNames);
			return description;
		}

		private List<SerializableEObjectDescription> readExportedObjects() throws IOException {
			int exportedCount = readNumber();
			List<SerializableEObjectDescription> exportedObjects = new ArrayList<>(exportedCount);
			for (int i = 0; i < exportedCount; i++) {
				SerializableEObjectDescription exported = new SerializableEObjectDescription();
				exported.setEObjectURI(readURI());
				exported.setEClass(readEClass());
				exported.setQualifiedName(readQualifiedName());
				int userDataCount = readNumber();
				HashMap<String, String> userData = new HashMap<>(userDataCount);
				for (int j = 0; j < userDataCount; j++) {
					userData.put(readString(), readString());
				}
				exported.setUserData(userData);
				exportedObjects.add(exported);
			}
			return exportedObjects;
		}

		private URI readURI() throws IOException {
			int kind = readNumber();
			if (kind == NO_URI) {
				return null;
			}
			int folder = readFolderId();
			int name = readStringId();
			URI location = locations.computeIfAbsent(new LocationKey(kind, folder, name),
					key -> decode(key.kind(), folder(key.folder()) + strings.get(key.name())));
			String fragment = readString();
			return fragment == null ? location : location.appendFragment(fragment);
		}

		private URI decode(int kind, String path) {
			if (kind == IN_PROJECT) {
				return relativeURI(path).resolve(projectDir);
			}
			if (kind == ELSEWHERE) {
				return URI.createURI(path);
			}
			return onModelpath(kind - ON_MODELPATH, path);
		}

		/**
		 * Finds a model on the current model path. A model that is no longer there gets a URI that no file has. It then
		 * counts as removed, so the builder builds the sources that refer to it again.
		 */
		private URI onModelpath(int position, String path) {
			List<ModelpathEntry> entries = entriesByModel.getOrDefault(path, List.of());
			if (position < entries.size()) {
				return entries.get(position).modelAt(path);
			}
			return URI.createURI("removed-model:/" + position + "/" + path);
		}

		/**
		 * Makes a URI from a path in the project without parsing the path. Otherwise a colon in the name of a folder
		 * would make that folder the scheme of the URI.
		 */
		private static URI relativeURI(String path) {
			return URI.createHierarchicalURI(path.split("/", -1), null, null);
		}

		private EClass readEClass() throws IOException {
			int nsURI = readStringId();
			int name = readStringId();
			long key = ((long) nsURI << 32) | (name & 0xFFFFFFFFL);
			EClass eClass = eClasses.get(key);
			if (eClass == null) {
				eClass = findEClass(strings.get(nsURI), strings.get(name));
				eClasses.put(key, eClass);
			}
			return eClass;
		}

		private EClass findEClass(String nsURI, String name) throws IOException {
			EPackage ePackage = EPackage.Registry.INSTANCE.getEPackage(nsURI);
			EClassifier eClass = ePackage == null ? null : ePackage.getEClassifier(name);
			if (!(eClass instanceof EClass)) {
				throw new IOException("The index refers to the unknown class " + name + " of " + nsURI);
			}
			return (EClass) eClass;
		}

		private EReference readEReference() throws IOException {
			EClass eClass = readEClass();
			String name = readString();
			EStructuralFeature eReference = eClass.getEStructuralFeature(name);
			if (!(eReference instanceof EReference)) {
				throw new IOException("The index refers to the unknown reference " + name + " of " + eClass.getName());
			}
			return (EReference) eReference;
		}

		private QualifiedName readQualifiedName() throws IOException {
			int code = readNumber();
			if (code == 0) {
				return QualifiedName.EMPTY;
			}
			if ((code & 1) == 0) {
				return qualifiedNames.get((code >>> 1) - 1);
			}
			QualifiedName name = readQualifiedName().append(readString());
			qualifiedNames.add(name);
			return name;
		}

		/**
		 * Returns the number of the folder, or -1 for the root folder.
		 */
		private int readFolderId() throws IOException {
			int code = readNumber();
			if (code == 0) {
				return -1;
			}
			if ((code & 1) == 0) {
				return (code >>> 1) - 1;
			}
			String parent = folder(readFolderId());
			folders.add(parent + readString());
			return folders.size() - 1;
		}

		private String folder(int id) {
			return id < 0 ? "" : folders.get(id);
		}

		private String readString() throws IOException {
			int id = readStringId();
			return id < 0 ? null : strings.get(id);
		}

		/**
		 * Returns the number of the string, or -1 for null.
		 */
		private int readStringId() throws IOException {
			int code = readNumber();
			if (code == 0) {
				return -1;
			}
			if ((code & 1) == 0) {
				return (code >>> 1) - 1;
			}
			byte[] bytes = new byte[code >>> 1];
			in.readFully(bytes);
			strings.add(new String(bytes, StandardCharsets.UTF_8));
			return strings.size() - 1;
		}

		int readNumber() throws IOException {
			int number = 0;
			for (int shift = 0; shift < 32; shift += 7) {
				int b = in.readUnsignedByte();
				number |= (b & 0x7F) << shift;
				if ((b & 0x80) == 0) {
					return number;
				}
			}
			throw new IOException("The index is damaged");
		}

		@Override
		public void close() throws IOException {
			in.close();
		}
	}
}
