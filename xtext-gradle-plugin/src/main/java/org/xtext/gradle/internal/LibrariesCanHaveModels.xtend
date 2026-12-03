package org.xtext.gradle.internal

import org.gradle.api.attributes.AttributeCompatibilityRule
import org.gradle.api.attributes.CompatibilityCheckDetails
import org.gradle.api.attributes.Usage

/**
 * Lets a configuration that requests models take the jar of a library. This is for a library that does not offer its
 * models as a variant of their own. The models can be inside the jar. It takes the API variant of the library. Its
 * dependencies are only the libraries that the library exposes to others.
 */
class LibrariesCanHaveModels implements AttributeCompatibilityRule<Usage> {
	public static val MODELS = "xtext-models"

	override execute(CompatibilityCheckDetails<Usage> details) {
		if (details.consumerValue?.name == MODELS && details.producerValue?.name == Usage.JAVA_API) {
			details.compatible
		}
	}
}
