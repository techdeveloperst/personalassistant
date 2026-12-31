plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.personalassistant"

    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.example.personalassistant"

        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion

        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Temporary debug signing for local release builds.
            // Replace with your release keystore before publishing.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    packaging {
        jniLibs {
            // Keep a single copy if Sherpa ONNX and the explicit ONNX Runtime
            // AAR package the same native runtime library.
            pickFirsts += "**/libonnxruntime.so"
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Sherpa ONNX wake-word detection.
    implementation("com.github.k2-fsa:sherpa-onnx:v2.0.3") {
        exclude(
            group = "com.github.k2-fsa.sherpa-onnx",
            module = "sherpa-onnx-jvm"
        )
    }

    // ONNX Runtime Android Java API and native libraries.
    // Confirm this AAR exists at android/app/libs/onnxruntime-android-1.28.2.aar.
    implementation(files("libs/onnxruntime-android-1.28.2.aar"))
}
