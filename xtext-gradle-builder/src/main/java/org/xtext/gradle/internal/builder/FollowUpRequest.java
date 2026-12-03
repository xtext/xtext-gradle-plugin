package org.xtext.gradle.internal.builder;

import java.util.Set;

import org.eclipse.emf.common.util.URI;
import org.eclipse.xtext.build.BuildRequest;

/**
 * Takes the changes of the sources that earlier requests of the same build built, and builds the sources that these
 * changes affect. The changes are its external deltas. It does not build the sources of the earlier requests again, see
 * {@link GradleIndexer}.
 */
final class FollowUpRequest extends BuildRequest {
	private final Set<URI> built;

	FollowUpRequest(Set<URI> built) {
		this.built = built;
	}

	/**
	 * The sources that the earlier requests of the build built.
	 */
	Set<URI> getBuilt() {
		return built;
	}
}
