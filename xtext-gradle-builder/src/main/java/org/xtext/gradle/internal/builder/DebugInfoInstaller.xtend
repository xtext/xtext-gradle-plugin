package org.xtext.gradle.internal.builder

import com.google.common.io.Files
import com.google.inject.Inject
import com.google.inject.Provider
import java.io.File
import java.io.FileInputStream
import java.io.IOException
import org.eclipse.xtext.generator.trace.AbstractTraceRegion
import org.eclipse.xtext.generator.trace.SourceRelativeURI
import org.eclipse.xtext.generator.trace.TraceAsPrimarySourceInstaller
import org.eclipse.xtext.generator.trace.TraceAsSmapInstaller
import org.eclipse.xtext.generator.trace.TraceFileNameProvider
import org.eclipse.xtext.generator.trace.TraceRegionSerializer
import org.objectweb.asm.ClassReader
import org.objectweb.asm.ClassVisitor
import org.objectweb.asm.Opcodes
import org.slf4j.LoggerFactory
import org.xtext.gradle.internal.protocol.GradleInstallDebugInfoRequest

/**
 * Installs the debug information of Xtext languages into class files.
 * A class file gets it when its Java source was generated and has a trace file.
 * It does not open the class files of other sources.
 */
//TODO move to Xtext
class DebugInfoInstaller {
	static val logger = LoggerFactory.getLogger(DebugInfoInstaller)

	@Inject Provider<TraceAsPrimarySourceInstaller> traceAsPrimarySourceInstallerProvider
	@Inject Provider<TraceAsSmapInstaller> traceAsSmapInstaller
	@Inject TraceFileNameProvider traceFileNameProvider
	@Inject TraceRegionSerializer traceRegionSerializer

	def void installDebugInfo(GradleInstallDebugInfoRequest request) throws IOException {
		val traces = <File, AbstractTraceRegion>newHashMap
		for (entry : request.javaFileByClassFile.entrySet) {
			val classFile = entry.key
			val javaFile = entry.value
			val traceFile = new File(traceFileNameProvider.getTraceFromJava(javaFile.absolutePath))
			if (traceFile.exists) {
				val classContent = Files.toByteArray(classFile)
				if (classContent.isCompiledFrom(javaFile)) {
					if (!traces.containsKey(traceFile)) {
						traces.put(traceFile, readTraceFile(traceFile))
					}
					installDebugInfo(request, classFile, classContent, javaFile, traces.get(traceFile))
				}
			}
		}
	}

	/**
	 * A class file names its source file. If that is the file of another language, the language is the primary source
	 * of the class already. That can only be installed once.
	 */
	def private boolean isCompiledFrom(byte[] classContent, File javaFile) {
		readSourceFileName(classContent) == javaFile.name
	}

	def private String readSourceFileName(byte[] classContent) {
		val sourceFileNames = <String>newArrayList
		new ClassReader(classContent).accept(new ClassVisitor(Opcodes.ASM9) {
			override visitSource(String source, String debug) {
				sourceFileNames += source
			}
		}, ClassReader.SKIP_CODE)
		sourceFileNames.head
	}

	def private void installDebugInfo(GradleInstallDebugInfoRequest request, File classFile, byte[] classContent, File javaFile, AbstractTraceRegion trace) throws IOException {
		val traceToBytecodeInstaller = createTraceToBytecodeInstaller(request, trace.associatedSrcRelativePath)
		if (traceToBytecodeInstaller === null) {
			return
		}
		traceToBytecodeInstaller.setTrace(javaFile.name, trace)
		logger.info('''Installing Xtext debug information into «classFile» using «traceToBytecodeInstaller.class.simpleName»''')
		val newClassContent = traceToBytecodeInstaller.installTrace(classContent) ?: classContent
		Files.write(newClassContent, classFile)
	}

	def private createTraceToBytecodeInstaller(GradleInstallDebugInfoRequest request, SourceRelativeURI sourceFile) {
		val debugInfoConfig = request.sourceInstallerByFileExtension.get(sourceFile.URI.fileExtension)
		if (debugInfoConfig === null) {
			return null
		}
		if (debugInfoConfig.primarySource) {
			val installer = traceAsPrimarySourceInstallerProvider.get
			installer.setHideSyntheticVariables(debugInfoConfig.isHideSyntheticVariables)
			return installer
		}
		return traceAsSmapInstaller.get
	}

	def private AbstractTraceRegion readTraceFile(File traceFile) throws IOException {
		val in = new FileInputStream(traceFile)
		try {
			return traceRegionSerializer.readTraceRegionFrom(in)
		} finally {
			in.close()
		}
	}
}
