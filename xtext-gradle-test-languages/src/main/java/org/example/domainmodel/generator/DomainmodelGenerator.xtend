package org.example.domainmodel.generator

import com.google.inject.Inject
import org.eclipse.emf.ecore.resource.Resource
import org.eclipse.xtext.generator.AbstractFileSystemAccess
import org.eclipse.xtext.generator.AbstractGenerator
import org.eclipse.xtext.generator.IFileSystemAccess2
import org.eclipse.xtext.generator.IGeneratorContext
import org.eclipse.xtext.naming.IQualifiedNameProvider
import org.example.domainmodel.domainmodel.Entity
import org.example.domainmodel.domainmodel.Feature

/**
 * Generates a Java bean for every entity. The bean lists the names of all its properties, including those of the
 * entities it extends. When the build has an outlet named RESOURCES, it also generates a properties
 * file for every entity that lists its features.
 */
class DomainmodelGenerator extends AbstractGenerator {
	static val RESOURCES = "RESOURCES"

	@Inject extension IQualifiedNameProvider

	override void doGenerate(Resource resource, IFileSystemAccess2 fsa, IGeneratorContext context) {
		for (e : resource.allContents.toIterable.filter(Entity)) {
			fsa.generateFile(
				e.fullyQualifiedName.toString("/") + ".java",
				e.compile)
			if (fsa.hasOutlet(RESOURCES)) {
				fsa.generateFile(e.fullyQualifiedName.toString("/") + ".properties", RESOURCES, e.compileProperties)
			}
		}
	}

	private def hasOutlet(IFileSystemAccess2 fsa, String outlet) {
		fsa instanceof AbstractFileSystemAccess && (fsa as AbstractFileSystemAccess).outputConfigurations.containsKey(outlet)
	}

	private def compileProperties(Entity e) '''
		name=«e.name»
		features=«e.features.map[name].join(",")»
	'''

	private def compile(Entity e) '''
		«IF e.eContainer.fullyQualifiedName !== null»
			package «e.eContainer.fullyQualifiedName»;

		«ENDIF»
		public class «e.name» «IF e.superType !== null»extends «e.superType.fullyQualifiedName» «ENDIF»{
			public static final String[] PROPERTIES = {«e.allFeatures.map['"' + name + '"'].join(", ")»};

			«FOR f : e.features»
				«f.compile»
			«ENDFOR»
		}
	'''

	private def allFeatures(Entity e) {
		val entities = <Entity>newArrayList
		var current = e
		while (current !== null && !entities.contains(current)) {
			entities.add(0, current)
			current = current.superType
		}
		entities.map[features].flatten
	}

	private def compile(Feature f) '''
		private «f.type.fullyQualifiedName» «f.name»;

		public «f.type.fullyQualifiedName» get«f.name.toFirstUpper»() {
			return «f.name»;
		}

		public void set«f.name.toFirstUpper»(«f.type.fullyQualifiedName» «f.name») {
			this.«f.name» = «f.name»;
		}
	'''
}
