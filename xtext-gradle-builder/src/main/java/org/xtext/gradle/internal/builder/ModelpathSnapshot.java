package org.xtext.gradle.internal.builder;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.Function;

import org.eclipse.emf.common.util.URI;
import org.eclipse.xtext.naming.QualifiedName;
import org.eclipse.xtext.resource.IEObjectDescription;
import org.eclipse.xtext.resource.IResourceDescription;
import org.eclipse.xtext.resource.IResourceDescriptions;
import org.eclipse.xtext.resource.impl.DefaultResourceDescriptionDelta;
import org.eclipse.xtext.resource.persistence.SerializableResourceDescription;

/**
 * What the models on the model path exported when the sources were built. The path of a model within its entry and the
 * position of that entry identify the model. The position only counts the entries with a model at the same path, see
 * {@link ModelpathEntry#byModelPath}. So the snapshot is also valid for a renamed archive or a build in another
 * location.
 */
final class ModelpathSnapshot {
	private final Map<String, List<Model>> models;

	/**
	 * @param models the models by their path. Each path has one model for each entry with a model at that path, in the
	 *        order of the model path.
	 */
	ModelpathSnapshot(Map<String, List<Model>> models) {
		this.models = models;
	}

	Map<String, List<Model>> getModels() {
		return models;
	}

	/**
	 * A model on the model path.
	 *
	 * @param entry the position of the model's entry on the whole model path
	 * @param description the description of the model. It only needs to contain the objects that the model exports.
	 */
	record Model(int entry, IResourceDescription description) {
	}

	/**
	 * Identifies a model, see {@link ModelpathSnapshot}.
	 */
	private record Location(String path, int position) {
	}

	/**
	 * Takes the descriptions of the models from the index of each entry.
	 */
	static ModelpathSnapshot take(List<ModelpathEntry> modelpath,
			Function<ModelpathEntry, IResourceDescriptions> indexOf) {
		Map<ModelpathEntry, IResourceDescriptions> indexes = new HashMap<>();
		Map<ModelpathEntry, Integer> positions = new HashMap<>();
		for (ModelpathEntry entry : modelpath) {
			positions.putIfAbsent(entry, positions.size());
		}
		Map<String, List<Model>> models = new LinkedHashMap<>();
		ModelpathEntry.byModelPath(modelpath).forEach((path, entries) -> {
			List<Model> modelsAtPath = new ArrayList<>(entries.size());
			for (ModelpathEntry entry : entries) {
				URI model = entry.modelAt(path);
				IResourceDescription description = indexes.computeIfAbsent(entry, indexOf).getResourceDescription(model);
				modelsAtPath.add(new Model(positions.get(entry), description != null ? description : exportingNothing(model)));
			}
			models.put(path, modelsAtPath);
		});
		return new ModelpathSnapshot(models);
	}

	private static IResourceDescription exportingNothing(URI model) {
		SerializableResourceDescription description = new SerializableResourceDescription();
		description.setURI(model);
		description.setDescriptions(List.of());
		description.setReferences(List.of());
		description.setImportedNames(List.of());
		return description;
	}

	/**
	 * Lets Xtext find the sources that a change on the model path affects. Returns one delta for each model that was
	 * added, was removed or exports other objects than before.
	 * <p>
	 * A name that several models export refers to the model of the first entry, because Xtext searches the model path
	 * in its order. When another model comes first for such a name, for example because two entries changed places,
	 * both models count as changed.
	 */
	List<IResourceDescription.Delta> findChanges(ModelpathSnapshot current) {
		List<IResourceDescription.Delta> deltas = new ArrayList<>();
		Set<String> paths = new LinkedHashSet<>(models.keySet());
		paths.addAll(current.models.keySet());
		for (String path : paths) {
			List<Model> before = models.getOrDefault(path, List.of());
			List<Model> after = current.models.getOrDefault(path, List.of());
			for (int position = 0; position < Math.max(before.size(), after.size()); position++) {
				IResourceDescription.Delta delta = new DefaultResourceDescriptionDelta(
						position < before.size() ? before.get(position).description() : null,
						position < after.size() ? after.get(position).description() : null);
				if (delta.haveEObjectDescriptionsChanged()) {
					deltas.add(delta);
				}
			}
		}
		if (entriesMoved(current)) {
			deltas.addAll(findOtherFirstModels(current));
		}
		return deltas;
	}

	/**
	 * Whether a model that both snapshots have is in an entry at another position now. Otherwise another model can only
	 * come first for a name if a model was added or removed or exports other objects, which is a change already.
	 */
	private boolean entriesMoved(ModelpathSnapshot current) {
		for (Map.Entry<String, List<Model>> modelsAtPath : models.entrySet()) {
			List<Model> before = modelsAtPath.getValue();
			List<Model> after = current.models.getOrDefault(modelsAtPath.getKey(), List.of());
			for (int position = 0; position < Math.min(before.size(), after.size()); position++) {
				if (before.get(position).entry() != after.get(position).entry()) {
					return true;
				}
			}
		}
		return false;
	}

	private List<IResourceDescription.Delta> findOtherFirstModels(ModelpathSnapshot current) {
		Map<QualifiedName, Location> firstBefore = firstModelsOfSharedNames();
		Map<QualifiedName, Location> firstAfter = current.firstModelsOfSharedNames();
		Set<Location> changedBefore = new LinkedHashSet<>();
		Set<Location> changedAfter = new LinkedHashSet<>();
		firstBefore.forEach((name, before) -> {
			Location after = firstAfter.get(name);
			if (after != null && !after.equals(before)) {
				changedBefore.add(before);
				changedAfter.add(after);
			}
		});
		List<IResourceDescription.Delta> deltas = new ArrayList<>();
		for (Location location : changedBefore) {
			deltas.add(exportsNothingAnymore(description(location)));
		}
		for (Location location : changedAfter) {
			deltas.add(exportsNothingAnymore(current.description(location)));
		}
		return deltas;
	}

	/**
	 * The model that each name refers to, for the names that several models export.
	 */
	private Map<QualifiedName, Location> firstModelsOfSharedNames() {
		Map<QualifiedName, Location> first = new HashMap<>();
		Map<QualifiedName, Integer> firstEntry = new HashMap<>();
		Set<QualifiedName> shared = new HashSet<>();
		models.forEach((path, modelsAtPath) -> {
			for (int position = 0; position < modelsAtPath.size(); position++) {
				Location location = new Location(path, position);
				Model model = modelsAtPath.get(position);
				for (IEObjectDescription object : model.description().getExportedObjects()) {
					QualifiedName name = object.getName();
					Location other = first.get(name);
					if (other == null) {
						first.put(name, location);
						firstEntry.put(name, model.entry());
					} else if (!other.equals(location)) {
						shared.add(name);
						if (model.entry() < firstEntry.get(name)) {
							first.put(name, location);
							firstEntry.put(name, model.entry());
						}
					}
				}
			}
		});
		first.keySet().retainAll(shared);
		return first;
	}

	private IResourceDescription description(Location location) {
		return models.get(location.path()).get(location.position()).description();
	}

	private static IResourceDescription.Delta exportsNothingAnymore(IResourceDescription description) {
		return new DefaultResourceDescriptionDelta(description, exportingNothing(description.getURI()));
	}
}
