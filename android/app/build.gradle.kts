import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Populated by CI (.github/workflows/release.yml) from the encrypted bundle
// secrets/secrets.tar.gpg (scripts/secrets.sh restore, SECRETS_PASSPHRASE).
// Absent locally until restored, so release builds fall back to debug signing.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.chowdhuryelab.openreader"
    // ODF-P5-06: flutter.compileSdkVersion resolves to 36 on this Flutter
    // version, but receive_sharing_intent requires compileSdk 37 (confirmed
    // via a real `flutter build apk --debug` on this project's Android
    // toolchain, not assumed) - hardcoded per the build's own suggested fix.
    // compileSdk is backward-compatible, so this doesn't affect minSdk/targetSdk.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Enable core library desugaring required by some plugins (eg. flutter_local_notifications).
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.chowdhuryelab.openreader"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                storeFile = rootProject.file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // R8 shrink + obfuscate + resource shrink (native size and Dart
            // obfuscation are handled via --obfuscate --split-debug-info in CI).
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // Falls back to debug signing when key.properties is absent (e.g. local
            // `flutter run --release`); CI always has it, so published builds are
            // never debug-signed - enforced by the verification step in release.yml.
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}

// Add desugaring dependency for Java language features required by some plugins
dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // WindowCompat.enableEdgeToEdge (MainActivity) is new in 1.17. Plugins already bring 1.17; this
    // keeps it from resolving lower.
    implementation("androidx.core:core:1.17.0")
    // OCR models for non-Latin scripts. google_mlkit_text_recognition bundles Latin and only refers to
    // these (compileOnly), so the app adds them to read Japanese, Chinese, Korean and Devanagari scans
    // on the device, with no download. Keep the versions equal to the plugin's.
    implementation("com.google.mlkit:text-recognition-japanese:16.0.1")
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
    implementation("com.google.mlkit:text-recognition-korean:16.0.1")
    implementation("com.google.mlkit:text-recognition-devanagari:16.0.1")
}
