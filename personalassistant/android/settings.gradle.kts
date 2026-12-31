pluginManagement {
    // Resolve the Flutter SDK from android/local.properties.
    // This keeps Flutter's Gradle plugins tied to the SDK used by this project.
    val flutterSdkPath = run {
        val properties = java.util.Properties()
        val localPropertiesFile = file("local.properties")

        require(localPropertiesFile.exists()) {
            "android/local.properties was not found. Run 'flutter pub get' from the Flutter project root."
        }

        localPropertiesFile.inputStream().use { input ->
            properties.load(input)
        }

        val sdkPath = properties.getProperty("flutter.sdk")

        require(!sdkPath.isNullOrBlank()) {
            "flutter.sdk is not set in android/local.properties."
        }

        sdkPath
    }

    // Include Flutter's Gradle build so Flutter plugins can be resolved.
    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    // Flutter plugin loader must be applied in settings.
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"

    // Keep the versions aligned with the currently configured Android project.
    // AGP 9.0.1 and Kotlin 2.3.20 have already configured and compiled this project.
    id("com.android.application") version "9.0.1" apply false
    id("org.jetbrains.kotlin.android") version "2.3.20" apply false
    id("org.gradle.toolchains.foojay-resolver-convention") version "1.0.0"
}

include(":app")
