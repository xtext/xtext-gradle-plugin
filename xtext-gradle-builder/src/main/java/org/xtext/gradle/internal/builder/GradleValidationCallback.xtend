package org.xtext.gradle.internal.builder

import java.util.List
import org.eclipse.emf.common.util.URI
import org.eclipse.xtend.lib.annotations.FinalFieldsConstructor
import org.eclipse.xtext.build.BuildRequest.IPostValidationCallback
import org.eclipse.xtext.validation.Issue
import org.gradle.api.logging.Logger

/**
 * Logs the issues of the validated files in the form that compilers use: "path:line:column: severity: message". IDEs
 * and other tools link issues in this form to their place in the file. Keeps the errors, so that the build can fail
 * with them.
 */
@FinalFieldsConstructor
class GradleValidationCallback implements IPostValidationCallback {
	val Logger logger
	val List<String> errors = newArrayList

	override afterValidate(URI validated, Iterable<Issue> issues) {
		for (issue : issues) {
			switch (issue.severity) {
				case ERROR: {
					val error = format(validated, issue, "error")
					logger.error(error)
					errors += error
				}
				case WARNING: {
					logger.warn(format(validated, issue, "warning"))
				}
				case INFO: {
					logger.info(format(validated, issue, "info"))
				}
				case IGNORE: {
					logger.debug(format(validated, issue, "ignored"))
				}
				default: {
				}
			}
		}
		return errorFree
	}

	def boolean isErrorFree() {
		errors.empty
	}

	/**
	 * Lists the errors, followed by their number, like the Java compiler does when a compilation fails.
	 */
	def String getFailureMessage() {
		val count = if (errors.size == 1) "1 error" else errors.size + " errors"
		(#["Xtext validation failed; see the errors below."] + errors + #[count]).join(System.lineSeparator)
	}

	private def String format(URI validated, Issue issue, String severity) {
		val position = new StringBuilder(location(issue.uriToProblem ?: validated))
		if (issue.lineNumber !== null) {
			position.append(":").append(issue.lineNumber)
			if (issue.column !== null) {
				position.append(":").append(issue.column)
			}
		}
		position + ": " + severity + ": " + issue.message
	}

	private def String location(URI uri) {
		val file = uri.trimFragment
		if (file.isFile) file.toFileString else file.toString
	}
}
