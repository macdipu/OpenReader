allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
// android.builtInKotlin=false (gradle.properties) is needed by plugins that
// apply KGP themselves, but file_picker assumes AGP 9's built-in Kotlin and
// applies nothing, so its Kotlin sources (FilePickerPlugin) were never
// compiled. Apply KGP to it here, as soon as AGP is applied.
subprojects {
    if (project.name == "file_picker") {
        pluginManager.withPlugin("com.android.library") {
            pluginManager.apply("org.jetbrains.kotlin.android")
        }
    }
}
// desktop_drop 0.4.4 pins compileSdk 33, but it depends on AndroidX artifacts
// that require 34+. Override to the app's compileSdk to satisfy AAR metadata checks.
// Set it in androidComponents.finalizeDsl: withPlugin alone fires at
// `apply plugin`, before the plugin's own android { compileSdk 33 } block
// overwrites it, and afterEvaluate is too late (AGP has locked the DSL).
subprojects {
    if (project.name == "desktop_drop") {
        pluginManager.withPlugin("com.android.library") {
            val androidComponents = extensions.getByName("androidComponents")
            androidComponents.javaClass.methods
                .first {
                    it.name == "finalizeDsl" && it.parameterCount == 1 &&
                        it.parameterTypes[0] == Action::class.java
                }
                .invoke(androidComponents, Action<Any> {
                    javaClass.methods
                        .first { it.name == "setCompileSdk" && it.parameterCount == 1 }
                        .invoke(this, 37)
                })
        }
    }
}
// With android.builtInKotlin=false, plugins apply KGP themselves; under AGP 9
// the Kotlin jvmTarget then defaults to the running JDK (e.g. 25) while Java
// compiles at its own target (17 for most, 1.8 for older plugins), failing
// "Inconsistent JVM Target Compatibility". Make each Kotlin compile task use
// the target of its sibling Java task. Reflective since KGP classes are not
// on this script's classpath.
subprojects {
    tasks.configureEach {
        if (javaClass.name.contains("KotlinCompile") && name.endsWith("Kotlin")) {
            val javaTaskName = name.removeSuffix("Kotlin") + "JavaWithJavac"
            val opts = javaClass.methods.first { it.name == "getCompilerOptions" }.invoke(this)
            val prop = opts.javaClass.methods.first { it.name == "getJvmTarget" }.invoke(opts)
            val cls = Class.forName(
                "org.jetbrains.kotlin.gradle.dsl.JvmTarget", true, opts.javaClass.classLoader,
            )
            val from = cls.getMethod("fromTarget", String::class.java)
            @Suppress("UNCHECKED_CAST")
            (prop as Property<Any>).set(
                provider {
                    val jt = project.tasks.named(javaTaskName, JavaCompile::class.java).get()
                    val t = jt.targetCompatibility.let { if (it == "8") "1.8" else it }
                    from.invoke(null, t)
                },
            )
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
