package org.xtext.gradle.internal.builder

import java.util.Set
import org.xtext.gradle.internal.protocol.IncrementalXtextBuilderFactory

class XtextGradleBuilderFactory implements IncrementalXtextBuilderFactory {
	
	override get(Set<String> setupNames, String encoding) {
		new XtextGradleBuilder(setupNames, encoding)
	}
	
}