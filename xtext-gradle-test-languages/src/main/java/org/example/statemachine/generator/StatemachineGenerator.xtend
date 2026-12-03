package org.example.statemachine.generator

import com.google.inject.Inject
import org.eclipse.emf.ecore.resource.Resource
import org.eclipse.xtext.generator.AbstractGenerator
import org.eclipse.xtext.generator.IFileSystemAccess2
import org.eclipse.xtext.generator.IGeneratorContext
import org.eclipse.xtext.naming.IQualifiedNameProvider
import org.example.statemachine.statemachine.Statemachine

/**
 * Generates a Java class for every state machine. An instance of it tracks the state of one entity.
 */
class StatemachineGenerator extends AbstractGenerator {

	@Inject extension IQualifiedNameProvider

	override void doGenerate(Resource resource, IFileSystemAccess2 fsa, IGeneratorContext context) {
		for (sm : resource.contents.filter(Statemachine)) {
			fsa.generateFile(
				sm.fullyQualifiedName.toString("/") + ".java",
				sm.compile)
		}
	}

	private def compile(Statemachine sm) '''
		«val name = sm.fullyQualifiedName»
		«IF name.segmentCount > 1»
			package «name.skipLast(1)»;

		«ENDIF»
		public class «name.lastSegment» {
			private final «sm.entity.fullyQualifiedName» entity;
			private String state = "«sm.states.head.name»";

			public «name.lastSegment»(«sm.entity.fullyQualifiedName» entity) {
				this.entity = entity;
			}

			public «sm.entity.fullyQualifiedName» getEntity() {
				return entity;
			}

			public String getState() {
				return state;
			}

			public void handle(String event) {
				«FOR state : sm.states»
					«FOR transition : state.transitions»
						if (state.equals("«state.name»") && event.equals("«transition.event.name»")) {
							state = "«transition.state.name»";
							return;
						}
					«ENDFOR»
				«ENDFOR»
			}
		}
	'''
}
