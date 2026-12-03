package org.xtext.gradle.internal.builder

import com.google.inject.Injector
import com.google.inject.Key
import java.io.File
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.Charset
import java.nio.file.Files
import java.util.List
import org.eclipse.emf.common.util.URI
import org.eclipse.emf.ecore.EClass
import org.eclipse.xtend.lib.annotations.FinalFieldsConstructor
import org.eclipse.xtext.AbstractRule
import org.eclipse.xtext.IGrammarAccess
import org.eclipse.xtext.formatting2.FormatterPreferenceKeys
import org.eclipse.xtext.formatting2.FormatterPreferences
import org.eclipse.xtext.formatting2.FormatterRequest
import org.eclipse.xtext.formatting2.IFormatter2
import org.eclipse.xtext.formatting2.regionaccess.TextRegionAccessBuilder
import org.eclipse.xtext.preferences.IPreferenceValues
import org.eclipse.xtext.preferences.IPreferenceValuesProvider
import org.eclipse.xtext.preferences.TypedPreferenceValues
import org.eclipse.xtext.resource.IResourceServiceProvider
import org.eclipse.xtext.resource.XtextResource
import org.eclipse.xtext.resource.XtextResourceSet
import org.eclipse.xtext.util.ReplaceRegion
import org.eclipse.xtext.xbase.imports.ImportOrganizer
import org.eclipse.xtext.xbase.imports.TypeUsageCollector
import org.eclipse.xtext.xtext.UsedRulesFinder
import org.eclipse.xtext.xtype.XtypePackage
import org.xtext.gradle.internal.protocol.GradleFormatRequest

/**
 * Organizes the imports of files and formats them, the way their languages do it in the IDE. A language can organize
 * imports when its grammar uses the import section of Xbase. It can format when it binds a formatter. A file keeps its
 * line separator.
 */
@FinalFieldsConstructor
class SourceFormatter {
	val GradleFormatRequest request
	val XtextResourceSet resourceSet

	/**
	 * Writes the formatted version of the file to the output directory, when it differs from the file. Leaves out a
	 * file outside the project directory, a file that is not valid in its encoding, a file with syntax errors and a file
	 * that its language fails to format.
	 */
	def void format(File file) {
		val uri = URI.createFileURI(file.absolutePath)
		val language = IResourceServiceProvider.Registry.INSTANCE.getResourceServiceProvider(uri)?.get(Injector)
		if (language === null) {
			return
		}
		val organizesImports = language.hasImportSection
		val formats = language.getExistingBinding(Key.get(IFormatter2)) !== null
		if (!organizesImports && !formats) {
			return
		}
		if (!file.toPath.startsWith(request.projectDir.toPath)) {
			request.logger.warn('''Did not format «file», because it is outside the project directory.''')
			return
		}
		val resource = resourceSet.getResource(uri, true) as XtextResource
		if (!file.isValid(resource.encoding)) {
			request.logger.warn('''Did not format «file», because it is not valid «resource.encoding».''')
			return
		}
		if (resource.parseResult.hasSyntaxErrors) {
			request.logger.warn('''Did not format «file», because it has syntax errors.''')
			return
		}
		try {
			val original = resource.parseResult.rootNode.text
			val lineSeparator = lineSeparatorOf(original)
			var text = original
			if (organizesImports) {
				text = organizeImports(file, resource, language, lineSeparator)
			}
			if (formats) {
				text = format(resource, language, lineSeparator)
			}
			if (text != original) {
				write(file, text, resource.encoding)
			}
		} catch (Exception e) {
			request.logger.warn('''Did not format «file», because its language failed to format it.''', e)
		}
	}

	private def boolean isValid(File file, String encoding) {
		try {
			Charset.forName(encoding).newDecoder.decode(ByteBuffer.wrap(Files.readAllBytes(file.toPath)))
			true
		} catch (CharacterCodingException e) {
			false
		}
	}

	/**
	 * Organizes the imports, unless the file uses types that cannot be resolved. It would remove the imports of those
	 * types.
	 */
	private def String organizeImports(File file, XtextResource resource, Injector language, String lineSeparator) {
		val text = resource.parseResult.rootNode.text
		val typeUsages = language.getInstance(TypeUsageCollector).collectTypeUsages(resource)
		if (!typeUsages.unresolvedTypeUsages.empty) {
			request.logger.warn('''Did not organize the imports of «file», because some of the types it uses cannot be resolved.''')
			return text
		}
		val changes = language.getInstance(ImportOrganizer).getOrganizedImportChanges(resource)
		if (changes.empty) {
			return text
		}
		val organized = apply(changes, text, lineSeparator)
		resource.reparse(organized)
		organized
	}

	/**
	 * Applies the changes to the text. The import organizer uses the line separator of the JVM in the changes. This
	 * replaces it with the line separator of the file.
	 */
	private def String apply(List<ReplaceRegion> changes, String text, String lineSeparator) {
		val result = new StringBuilder(text)
		for (change : changes.sortBy[offset].reverseView) {
			result.replace(change.offset, change.endOffset, change.text.replaceAll("\\r\\n|\\r|\\n", lineSeparator))
		}
		result.toString
	}

	private def String format(XtextResource resource, Injector language, String lineSeparator) {
		val regions = language.getInstance(TextRegionAccessBuilder).forNodeModel(resource).create
		val formatterRequest = language.getInstance(FormatterRequest) => [
			textRegionAccess = regions
			preferences = TypedPreferenceValues.castOrWrap(preferences(resource, language, lineSeparator))
		]
		regions.rewriter.renderToString(language.getInstance(IFormatter2).format(formatterRequest))
	}

	/**
	 * The preferences of the language. The language decides on the indentation and the line separator itself, unless
	 * the preferences contain them. This passes the line separator of the file instead.
	 */
	private def IPreferenceValues preferences(XtextResource resource, Injector language, String lineSeparator) {
		val configured = request.preferencesByLanguage.get(resource.languageName) ?: emptyMap
		val defaults = language.formatterPreferences.getPreferenceValues(resource)
		return [ key |
			configured.get(key.id) ?: if (key.id == FormatterPreferenceKeys.lineSeparator.id) {
				lineSeparator
			} else {
				defaults.getPreference(key)
			}
		]
	}

	private def IPreferenceValuesProvider getFormatterPreferences(Injector language) {
		val binding = language.getExistingBinding(Key.get(IPreferenceValuesProvider, FormatterPreferences))
		binding?.provider?.get ?: language.getInstance(IPreferenceValuesProvider)
	}

	private def String lineSeparatorOf(String text) {
		val lineEnd = text.indexOf("\n")
		if (lineEnd > 0 && text.startsWith("\r\n", lineEnd - 1)) "\r\n" else "\n"
	}

	/**
	 * Whether the grammar of the language uses the import section of Xbase, in any of the rules that it uses. This is
	 * the same check that decides whether the language can organize imports in Eclipse.
	 */
	private def boolean hasImportSection(Injector language) {
		val grammarAccess = language.getExistingBinding(Key.get(IGrammarAccess))
		if (grammarAccess === null) {
			return false
		}
		val usedRules = <AbstractRule>newHashSet
		new UsedRulesFinder(usedRules).compute(grammarAccess.provider.get.grammar)
		usedRules.exists [
			val classifier = type?.classifier
			name == "XImportSection" && classifier instanceof EClass
				&& XtypePackage.Literals.XIMPORT_SECTION.isSuperTypeOf(classifier as EClass)
		]
	}

	private def void write(File file, String text, String encoding) {
		val target = request.outputDirectory.toPath.resolve(request.projectDir.toPath.relativize(file.toPath))
		Files.createDirectories(target.parent)
		Files.writeString(target, text, Charset.forName(encoding))
	}
}
