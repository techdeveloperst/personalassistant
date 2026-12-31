
import org.gradle.api.file.Directory
import org.gradle.api.tasks.Delete

allprojects {
    repositories {
        google()
        mavenCentral()

        // Repository required for Sherpa ONNX.
        maven {
            url = uri("https://jitpack.io")
        }
    }
}

// Keep all project build outputs in the Flutter root build directory.
val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()

rootProject.layout.buildDirectory.value(newBuildDir)

// Configure individual subproject build directories.
subprojects {
    val newSubprojectBuildDir: Directory =
        newBuildDir.dir(project.name)

    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

// Ensure the Android app project is evaluated before other subprojects.
subprojects {
    project.evaluationDependsOn(":app")
}

// Root clean task.
tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
