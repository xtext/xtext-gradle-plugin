---
layout: default
title: Xtend Compiler
weight: 20
---

Xtend Compiler
===================

A Gradle plugin for compiling [Xtend](http://xtend-lang.org) source code.

Getting Started
------

Apply the latest [org.xtext.xtend](http://plugins.gradle.org/plugin/org.xtext.xtend) plugin. Then add the Xtend library.

<div class="dsl-tabs" markdown="1">

```kotlin
plugins {
  id("org.xtext.xtend") version "5.0.0"
}

repositories {
  mavenCentral()
}

dependencies {
  implementation("org.eclipse.xtext:org.eclipse.xtend.lib:2.45.0")
}
```

```groovy
plugins {
  id 'org.xtext.xtend' version '5.0.0'
}

repositories {
  mavenCentral()
}

dependencies {
  implementation 'org.eclipse.xtext:org.eclipse.xtend.lib:2.45.0'
}
```

</div>

Features
--------

- Incrementally compiles Xtend sources to Java
- Enhances Java classes with Xtend debug information
- Formats Xtend files and organizes their imports
- Integrates seamlessly with the [Xtext Builder](xtext-builder.html) plugin and other Xtext languages
- Sets up the Xtend compiler in Eclipse when you import your project with Buildship
- Works with the build cache, the configuration cache and isolated projects
- Supports Gradle 8.5 and above (tested up to 9.9.3)
- Supports Xtend 2.40 and above (tested up to 2.45.0)
- Requires Java 21 or newer

Source Folders
--------------

The plugin compiles the Xtend files in the Java folders of each source set. If your Xtend files are in another folder, add it to the Xtend sources:

<div class="dsl-tabs" markdown="1">

```kotlin
sourceSets {
  main {
    xtend.sources.srcDir("src/main/xtend")
  }
}
```

```groovy
sourceSets {
  main.xtend.sources.srcDir 'src/main/xtend'
}
```

</div>

You can configure the output folder for each source set. By default it is `build/xtend/<sourceSet.name>`.

<div class="dsl-tabs" markdown="1">

```kotlin
sourceSets {
  main {
    xtend.outputDir = file("xtend-gen")
  }
  test {
    xtend.outputDir = file("test/xtend-gen")
  }
}
```

```groovy
sourceSets {
  main.xtend.outputDir = file('xtend-gen')
  test.xtend.outputDir = file('test/xtend-gen')
}
```

</div>

Active Annotations
------------------

Xtend runs active annotations from the annotation processor path, like the Java compiler does with annotation processors. Add the library that contains them to the `annotationProcessor` configuration. Your code refers to the annotations, so the compile classpath needs the library, too.

<div class="dsl-tabs" markdown="1">

```kotlin
dependencies {
  implementation(project(":annotations"))
  annotationProcessor(project(":annotations"))
}
```

```groovy
dependencies {
  implementation project(':annotations')
  annotationProcessor project(':annotations')
}
```

</div>

Xtend's own active annotations, like `@Accessors` and `@Data`, come with the Xtend compiler. They need nothing on the annotation processor path.

Formatting
----------

The `xtextFormat` task formats your Xtend files and organizes their imports. The `xtextFormatCheck` task fails if a file needs formatting. The formatter reads its settings from the Xtend preferences:

<div class="dsl-tabs" markdown="1">

```kotlin
xtend {
  preferences(mapOf("indentation" to "  ", "line.width.max" to 100))
}
```

```groovy
xtend {
  preferences indentation: '  ', 'line.width.max': 100
}
```

</div>

See the [Xtext Builder](xtext-builder.html#formatting) for more.

Options
--------

The Xtend plugin comes with good default settings that will suit most projects. But you can customize every aspect:

<div class="dsl-tabs" markdown="1">

```kotlin
import org.xtext.gradle.SourceInstaller

xtend {
  generator {
    //whether to generate @SuppressWarnings("all"), enabled by default
    suppressWarningsAnnotation = false
    //the Java version of the generated code
    //by default the version that the Java compiler of the source set is set to
    javaSourceLevel = 17
    //whether to generate the @Generated annotation, disabled by default
    //needs javax.annotation:javax.annotation-api on the compile classpath
    generatedAnnotation {
      active = true
      comment = "Copyright My Cool Company"
      includeDate = true
    }
  }
  debugger {
    //how to install debug info into the compiled classes
    //SMAP adds the Xtend source to the debug info, which is the default
    //PRIMARY makes Xtend the only source (throws away Java line numbers)
    sourceInstaller = SourceInstaller.PRIMARY
    //whether to hide synthetic variables in the debugger
    hideSyntheticVariables = true
  }
  validator {
    //adjust severity of issues
    //available levels are error, warning, info and ignore
    error("org.eclipse.xtend.core.validation.IssueCodes.unused_private_member")
    //these issue codes can be found in your Eclipse project's .settings/org.eclipse.xtend.core.Xtend.prefs
    //after enabling Project > Properties > Xtend > Errors/Warnings: [X] Enable project specific settings
  }
}
```

```groovy
import org.xtext.gradle.SourceInstaller

xtend {
  generator {
    //whether to generate @SuppressWarnings("all"), enabled by default
    suppressWarningsAnnotation = false
    //the Java version of the generated code
    //by default the version that the Java compiler of the source set is set to
    javaSourceLevel = 17
    //whether to generate the @Generated annotation, disabled by default
    //needs javax.annotation:javax.annotation-api on the compile classpath
    generatedAnnotation {
      active = true
      comment = "Copyright My Cool Company"
      includeDate = true
    }
  }
  debugger {
    //how to install debug info into the compiled classes
    //SMAP adds the Xtend source to the debug info, which is the default
    //PRIMARY makes Xtend the only source (throws away Java line numbers)
    sourceInstaller = SourceInstaller.PRIMARY
    //whether to hide synthetic variables in the debugger
    hideSyntheticVariables = true
  }
  validator {
    //adjust severity of issues
    //available levels are error, warning, info and ignore
    error 'org.eclipse.xtend.core.validation.IssueCodes.unused_private_member'
    //these issue codes can be found in your Eclipse project's .settings/org.eclipse.xtend.core.Xtend.prefs
    //after enabling Project > Properties > Xtend > Errors/Warnings: [X] Enable project specific settings
  }
}
```

</div>
