package org.xtext.gradle.test

import com.google.common.io.Files
import java.io.File
import java.util.List
import org.objectweb.asm.ClassReader
import org.objectweb.asm.ClassVisitor
import org.objectweb.asm.Label
import org.objectweb.asm.MethodVisitor
import org.objectweb.asm.Opcodes

/**
 * The debug information of a class file.
 */
class DebugInfo extends ClassVisitor {
	public String sourceFile
	public String sourceMap
	public val List<Integer> lineNumbers = newArrayList
	public val List<String> localVariables = newArrayList

	new(File classFile) {
		super(Opcodes.ASM9)
		new ClassReader(Files.toByteArray(classFile)).accept(this, 0)
	}

	override visitSource(String sourceFile, String sourceMap) {
		this.sourceFile = sourceFile
		this.sourceMap = sourceMap
	}

	override visitMethod(int access, String name, String descriptor, String signature, String[] exceptions) {
		new MethodVisitor(Opcodes.ASM9) {
			override visitLineNumber(int line, Label start) {
				lineNumbers += line
			}

			override visitLocalVariable(String name, String descriptor, String signature, Label start, Label end, int index) {
				localVariables += name
			}
		}
	}
}
