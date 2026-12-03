package org.xtext.gradle.internal.builder;

import java.util.Collection;
import java.util.Set;

import org.eclipse.emf.common.util.URI;
import org.eclipse.xtext.build.BuildContext;
import org.eclipse.xtext.build.BuildRequest;
import org.eclipse.xtext.build.Indexer;
import org.eclipse.xtext.resource.IResourceDescription;
import org.eclipse.xtext.resource.IResourceDescriptions;
import org.eclipse.xtext.resource.impl.ChunkedResourceDescriptions;

/**
 * Lets the languages decide whether a change affects a source, with the same index that their scopes use. That index
 * contains the sources of the task and every entry of the model path. Xtext's own indexer only passes the index of the
 * sources. The default container manager of a language looks for the containers of a changed model in an archive. So
 * it fails with only the index of the sources.
 * <p>
 * Leaves out the sources that earlier requests of the same build built, when a {@link FollowUpRequest} looks for the
 * sources that its changes affect. The earlier requests built these sources from the current state of all sources, so
 * the changes of the sources that they built along with them do not affect them.
 */
final class GradleIndexer extends Indexer {
	private IResourceDescriptions visibleResources;
	private Set<URI> built = Set.of();

	@Override
	public IndexResult computeAndIndexAffected(BuildRequest request, BuildContext context) {
		visibleResources = ChunkedResourceDescriptions.findInEmfObject(context.getResourceSet());
		built = request instanceof FollowUpRequest followUp ? followUp.getBuilt() : Set.of();
		return super.computeAndIndexAffected(request, context);
	}

	@Override
	protected boolean isAffected(IResourceDescription candidate, IResourceDescription.Manager manager,
			Collection<IResourceDescription.Delta> newDeltas, Collection<IResourceDescription.Delta> allDeltas,
			IResourceDescriptions resourceDescriptions) {
		return !built.contains(candidate.getURI()) && super.isAffected(candidate, manager, newDeltas, allDeltas,
				visibleResources != null ? visibleResources : resourceDescriptions);
	}
}
