package org.xtext.gradle.test

import com.google.common.io.Files
import com.google.common.io.MoreFiles
import com.google.common.io.RecursiveDeleteOption
import java.io.File
import java.nio.charset.StandardCharsets
import java.util.Collections
import java.util.Set
import java.util.regex.Pattern
import org.eclipse.xtend.lib.annotations.Accessors
import org.gradle.testkit.runner.BuildResult
import org.gradle.testkit.runner.BuildTask
import org.gradle.testkit.runner.GradleRunner
import org.gradle.testkit.runner.TaskOutcome
import org.gradle.util.GradleVersion
import org.junit.rules.ExternalResource
import org.junit.rules.TemporaryFolder
import org.xtext.gradle.internal.MinimumVersions

import static org.junit.Assert.*

class GradleBuildTester extends ExternalResource {
	public final static String GRADLE_VERSION = System.getProperty("gradle.version", MinimumVersions.GRADLE)
	final static Pattern UNEXPECTED_FAILURE = Pattern.compile(
		"Deprecated Gradle features were used|problems? w(as|ere) found \\w+ the configuration cache|Configuration cache state could not be cached"
	)
	val temp = new TemporaryFolder
	ProjectUnderTest rootProject
	GradleRunner gradle
	boolean isolatedProjects = true

	override protected before() throws Throwable {
		temp.create
		rootProject = new ProjectUnderTest => [
			name = "root"
			projectDir = temp.newFolder(name)
			owner = this
		]
		gradle = GradleRunner.create.withGradleVersion(GRADLE_VERSION).withPluginClasspath.withProjectDir(rootProject.projectDir).forwardOutput()
	}

	override protected after() {
		temp.delete
	}

	def ProjectUnderTest getRootProject() {
		rootProject
	}

	/**
	 * Moves the build to another directory and removes its outputs and what Gradle stored about earlier builds, as if
	 * the build was checked out on another machine.
	 */
	def void relocate() {
		val newLocation = new File(temp.root, rootProject.name + "-relocated")
		java.nio.file.Files.move(rootProject.projectDir.toPath, newLocation.toPath)
		rootProject.moveTo(newLocation)
		MoreFiles.deleteRecursively(new File(newLocation, ".gradle").toPath, RecursiveDeleteOption.ALLOW_INSECURE)
		rootProject.deleteOutputs
		gradle.withProjectDir(newLocation)
	}

	/**
	 * Builds with the configuration cache, but without isolated projects. This is for builds that isolated projects
	 * does not support on every Gradle version.
	 */
	def void switchOffIsolatedProjects() {
		isolatedProjects = false
	}

	def BuildResult build(String... tasks) {
		gradle.withArguments(tasks + defaultArguments).build
	}

	def BuildResult buildAndFail(String... tasks) {
		val result = gradle.withArguments(tasks + defaultArguments).buildAndFail
		val unexpectedFailure = UNEXPECTED_FAILURE.matcher(result.output)
		if (unexpectedFailure.find) {
			fail("The build failed for an unexpected reason: " + unexpectedFailure.group + "\n" + result.output)
		}
		result
	}

	private def getDefaultArguments() {
		#[
			"-Dhttp.connectionTimeout=120000",
			"-Dhttp.socketTimeout=120000",
			"-s",
			"--warning-mode=fail",
			if (isolatedProjects) isolatedProjectsArgument else "--configuration-cache"
		]
	}

	/**
	 * Isolated projects turns the configuration cache on as well. Its property has another name before Gradle 9.7.
	 */
	private static def getIsolatedProjectsArgument() {
		val stable = GradleVersion.version(GRADLE_VERSION) >= GradleVersion.version("9.7")
		'''-Dorg.gradle.«IF !stable»unsafe.«ENDIF»isolated-projects=true'''.toString
	}

	def void setContent(File file, CharSequence content) {
		file.parentFile.mkdirs
		file.createNewFile
		Files.asCharSink(file, StandardCharsets.UTF_8).write(content)
	}

	def void append(File file, CharSequence content) {
		if(file.exists) {
			file.content = file.contentAsString + content
		} else {
			file.content = content
		}
	}

	def void <<(File file, CharSequence content) {
		file.append(content)
	}

	def String getContentAsString(File file) {
		Files.asCharSource(file, StandardCharsets.UTF_8).read
	}

	def byte[] getContent(File file) {
		Files.toByteArray(file)
	}

	def void shouldExist(File file) {
		if(!file.exists) {
			val relativePath = rootProject.projectDir.toPath.relativize(file.toPath)
			fail('''File '«relativePath»' should exist but it does not.''')
		}
	}

	def void shouldNotExist(File file) {
		if(file.exists) {
			val relativePath = rootProject.projectDir.toPath.relativize(file.toPath)
			fail('''File '«relativePath»' should not exist but it does.''')
		}
	}

	def void shouldContain(File file, CharSequence content) {
		assertEquals(content.toString, file.contentAsString)
	}

	def void shouldBeUpToDate(BuildTask task) {
		task.shouldBe(TaskOutcome.UP_TO_DATE)
	}

	def void shouldBe(BuildTask task, TaskOutcome outcome) {
		if(task.outcome != outcome) {
			fail('''Expected task '«task.path»' to be «outcome» but was: <«task.outcome»>''')
		}
	}

	def void shouldNotBeUpToDate(BuildTask task) {
		task.shouldNotBe(TaskOutcome.UP_TO_DATE)
	}

	def void shouldNotBe(BuildTask task, TaskOutcome outcome) {
		if(task.outcome == outcome) {
			fail('''Expected task '«task.path»' not to be «outcome» but it was.''')
		}
	}

	private def addSubProjectToBuild(ProjectUnderTest project) {
		val settingsFile = rootProject.file("settings.gradle")
		settingsFile.append("\ninclude '" + project.path + "'")
	}

	@Accessors(PUBLIC_GETTER)
	static class ProjectUnderTest {
		extension GradleBuildTester owner
		ProjectUnderTest parent
		String name
		File projectDir
		val subProjects = <ProjectUnderTest>newLinkedHashSet

		def void setBuildFile(CharSequence content) {
			new File(projectDir, 'build.gradle').content = content
		}

		def File getBuildFile() {
			new File(projectDir, 'build.gradle')
		}

		def File file(String relativePath) {
			new File(projectDir, relativePath)
		}

		def File createFile(String relativePath, CharSequence content) {
			val file = file(relativePath)
			file.content = content
			file
		}

		private def void moveTo(File newLocation) {
			projectDir = newLocation
			subProjects.forEach[moveTo(new File(newLocation, name))]
		}

		private def void deleteOutputs() {
			val outputs = file('build')
			if (outputs.exists) {
				MoreFiles.deleteRecursively(outputs.toPath, RecursiveDeleteOption.ALLOW_INSECURE)
			}
			subProjects.forEach[deleteOutputs]
		}

		def ProjectUnderTest createSubProject(String name) {
			val newProject = new ProjectUnderTest
			newProject.name = name
			newProject.projectDir = file(name)
			newProject.parent = this
			newProject.owner = owner
			subProjects += newProject
			owner.addSubProjectToBuild(newProject)
			newProject
		}

		def Set<ProjectUnderTest> getSubProjects() {
			Collections.unmodifiableSet(subProjects)
		}

		def String getPath() {
			if(parent === null) {
				""
			} else {
				parent.path + ":" + name
			}
		}
	}
}
