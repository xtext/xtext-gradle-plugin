package org.xtext.gradle.internal.builder

import java.util.List
import org.eclipse.emf.common.util.URI
import org.eclipse.emf.ecore.EcorePackage
import org.eclipse.xtext.naming.QualifiedName
import org.eclipse.xtext.resource.IResourceDescription
import org.eclipse.xtext.resource.persistence.SerializableEObjectDescription
import org.eclipse.xtext.resource.persistence.SerializableResourceDescription
import org.junit.Test

import static org.junit.Assert.*

class ModelpathSnapshotTest {

	static val FOLDER = "file:/models/"
	static val ARCHIVE = "archive:file:/library.jar!/"

	@Test
	def void addedRemovedAndChangedModelsAreReported() {
		val before = new ModelpathSnapshot(#{
			"Removed.mydsl" -> #[model(0, FOLDER + "Removed.mydsl", #["Removed"])],
			"Changed.mydsl" -> #[model(0, FOLDER + "Changed.mydsl", #["Before"])],
			"Same.mydsl" -> #[model(0, FOLDER + "Same.mydsl", #["Same"])]
		})
		val after = new ModelpathSnapshot(#{
			"Added.mydsl" -> #[model(0, FOLDER + "Added.mydsl", #["Added"])],
			"Changed.mydsl" -> #[model(0, FOLDER + "Changed.mydsl", #["Before", "After"])],
			"Same.mydsl" -> #[model(0, FOLDER + "Same.mydsl", #["Same"])]
		})

		assertEquals(#{
			"removed file:/models/Removed.mydsl",
			"changed file:/models/Changed.mydsl",
			"added file:/models/Added.mydsl"
		}, before.findChanges(after).map[describe(it)].toSet)
	}

	@Test
	def void aModelWithOtherTextThatExportsTheSameObjectsIsNotReported() {
		val before = new ModelpathSnapshot(#{"Model.mydsl" -> #[model(0, FOLDER + "Model.mydsl", #["First", "Second"])]})
		val after = new ModelpathSnapshot(#{"Model.mydsl" -> #[model(0, FOLDER + "Model.mydsl", #["First", "Second"], #["other.import"])]})

		assertEquals(#[], before.findChanges(after))
	}

	@Test
	def void modelsAtTheSamePathAreToldApartByTheirPosition() {
		val before = new ModelpathSnapshot(#{
			"Shared.mydsl" -> #[model(0, FOLDER + "Shared.mydsl", #["First"]), model(1, ARCHIVE + "Shared.mydsl", #["Second"])]
		})

		val secondChanged = new ModelpathSnapshot(#{
			"Shared.mydsl" -> #[model(0, FOLDER + "Shared.mydsl", #["First"]), model(1, ARCHIVE + "Shared.mydsl", #["Changed"])]
		})
		assertEquals(#["changed archive:file:/library.jar!/Shared.mydsl"], before.findChanges(secondChanged).map[describe(it)])

		val secondRemoved = new ModelpathSnapshot(#{"Shared.mydsl" -> #[model(0, FOLDER + "Shared.mydsl", #["First"])]})
		assertEquals(#["removed archive:file:/library.jar!/Shared.mydsl"], before.findChanges(secondRemoved).map[describe(it)])
	}

	@Test
	def void aNameRefersToTheModelOfTheFirstEntryThatExportsIt() {
		val before = new ModelpathSnapshot(#{
			"Order.mydsl" -> #[model(0, FOLDER + "Order.mydsl", #["Order", "Customer"])],
			"legacy/Order.mydsl" -> #[model(1, ARCHIVE + "legacy/Order.mydsl", #["Order"])]
		})

		val swapped = new ModelpathSnapshot(#{
			"Order.mydsl" -> #[model(1, FOLDER + "Order.mydsl", #["Order", "Customer"])],
			"legacy/Order.mydsl" -> #[model(0, ARCHIVE + "legacy/Order.mydsl", #["Order"])]
		})
		assertEquals(#{
			"changed file:/models/Order.mydsl",
			"changed archive:file:/library.jar!/legacy/Order.mydsl"
		}, before.findChanges(swapped).map[describe(it)].toSet)

		val anotherEntryInFront = new ModelpathSnapshot(#{
			"Other.mydsl" -> #[model(0, FOLDER + "Other.mydsl", #["Other"])],
			"Order.mydsl" -> #[model(1, FOLDER + "Order.mydsl", #["Order", "Customer"])],
			"legacy/Order.mydsl" -> #[model(2, ARCHIVE + "legacy/Order.mydsl", #["Order"])]
		})
		assertEquals(#["added file:/models/Other.mydsl"], before.findChanges(anotherEntryInFront).map[describe(it)])
	}

	private def ModelpathSnapshot.Model model(int entry, String uri, List<String> exportedNames) {
		model(entry, uri, exportedNames, #[])
	}

	private def ModelpathSnapshot.Model model(int entry, String uri, List<String> exportedNames, List<String> importedNames) {
		val model = URI.createURI(uri)
		new ModelpathSnapshot.Model(entry, new SerializableResourceDescription => [
			setURI(model)
			descriptions = exportedNames.map [ name |
				new SerializableEObjectDescription => [
					EObjectURI = model.appendFragment(name)
					EClass = EcorePackage.Literals.ECLASS
					qualifiedName = QualifiedName.create(name)
					userData = newHashMap
				]
			].toList
			references = #[]
			it.importedNames = importedNames.map[QualifiedName.create(split("\\."))]
		])
	}

	private def String describe(IResourceDescription.Delta delta) {
		val kind = if (delta.old === null) "added" else if (delta.getNew === null) "removed" else "changed"
		kind + " " + delta.uri
	}
}
