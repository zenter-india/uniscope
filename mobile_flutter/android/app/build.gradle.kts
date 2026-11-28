import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

// Release signing — key.properties + the .jks it points at are gitignored
// and generated locally (see android/key.properties.example if present, or
// `keytool -genkeypair`). Falls back to debug signing when absent so a fresh
// checkout without the keystore still builds (just not upload-able).
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseSigning = keystorePropertiesFile.exists()
if (hasReleaseSigning) {
    keystoreProperties.load(keystorePropertiesFile.inputStream())
}

android {
    // Matches the package name Play Console already has this app locked to
    // (a Console app's package is permanently fixed on its first upload;
    // this repo's previous com.uniscope.uniscope_mobile — a Flutter
    // default-looking name, never actually uploaded anywhere — was the
    // mismatch). Also mirrors the live production domain, uniscope.in.
    // Requires a matching google-services.json for this exact package —
    // see the CLAUDE.md note on this change for the one manual step left.
    namespace = "in.uniscope.app"
    // agora_rtc_engine's transitive androidx deps require compileSdk 36 —
    // flutter.compileSdkVersion (31) is too old for them.
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Required by flutter_local_notifications 19.x (it uses java.time
        // APIs that aren't in the minSdk's Android runtime).
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "in.uniscope.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Real upload signing when key.properties is present (see above);
            // falls back to the debug key otherwise so `flutter run --release`
            // still works on a machine without the keystore.
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            // Shrinks the release build and produces a mapping.txt that the
            // App Bundle upload includes automatically — without this, Play
            // Console warns "no deobfuscation file" on every single upload,
            // since there's nothing to generate. See proguard-rules.pro for
            // the keep rules this needs (Agora's JNI wrapper especially —
            // read that file's comment before touching this).
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

// The debug-signing fallback above is deliberate (keeps `flutter run
// --release` working on a machine without the keystore), but it was
// previously silent — a real upload build (`flutter build appbundle
// --release` / `flutter build apk --release`) run without key.properties
// would produce a debug-signed artifact with no visible signal that it
// isn't upload-ready. Loud, not fatal: still doesn't break the local
// convenience the fallback exists for.
if (!hasReleaseSigning) {
    gradle.taskGraph.whenReady {
        val runningReleaseBuildTask = allTasks.any {
            it.path.contains(":app:") &&
                (it.name.startsWith("assembleRelease") || it.name.startsWith("bundleRelease"))
        }
        if (runningReleaseBuildTask) {
            logger.warn(
                "\n" + "!".repeat(70) + "\n" +
                    "! key.properties not found — this release build is DEBUG-SIGNED.\n" +
                    "! It will be rejected by Play Console / TestFlight if uploaded.\n" +
                    "! See android/key.properties.example to set up real release signing.\n" +
                    "!".repeat(70) + "\n"
            )
        }
    }
}

flutter {
    source = "../.."
}

// KNOWN UPSTREAM ISSUE (agora_rtc_engine 6.5.4, reproduced on 6.6.3/6.6.4 too):
// io.agora.rtc:iris-rtc and io.agora.rtc:agora-special-full both declare
// manifest package "io.agora.rtc". AGP 8.3+ hard-fails the build on that
// duplicate namespace. The two .so files are mutually dependent (iris-rtc's
// libAgoraRtcWrapper.so dlopens agora-special-full's libagora-rtc-sdk.so at
// runtime), so simply excluding iris-rtc built the app but crashed "Join
// Call" with UnsatisfiedLinkError the instant it initialized the Agora
// engine (the JNI wrapper was gone).
//
// Real fix: both AARs are pure native-lib containers (empty classes.jar, no
// manifest components in either) — the "package" attribute is inert at
// runtime, it only feeds AGP's namespace bookkeeping. So we exclude the
// upstream iris-rtc module (unpatched, still collides) and vendor a copy
// with its manifest package rewritten to "io.agora.rtc.iris" instead — see
// app/libs/README.md for how it was produced and how to regenerate it.
// Both native libraries now load correctly.
configurations.all {
    exclude(group = "io.agora.rtc", module = "iris-rtc")
}

dependencies {
    implementation(files("libs/iris-rtc-patched.aar"))
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // UNI-43: reads the invite code Google Play passes along after install.
    implementation("com.android.installreferrer:installreferrer:2.2")
}
