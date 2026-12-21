import java.util.Properties
import java.util.Base64

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

val signingProperties = Properties()
val signingFile = rootProject.file("key.properties")
if (signingFile.exists()) signingFile.inputStream().use { signingProperties.load(it) }
val releaseApplicationId = providers.environmentVariable("PH_APPLICATION_ID").orNull
val unsignedValidation = providers.environmentVariable("PH_UNSIGNED_VALIDATION").orNull == "true"
val geminiResearch = providers.gradleProperty("dart-defines").orNull.orEmpty()
    .split(',').filter { it.isNotEmpty() }
    .any { String(Base64.getDecoder().decode(it), Charsets.UTF_8) == "PH_GEMINI_RESEARCH=true" }
val hasReleaseSigning = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
    .all { !signingProperties.getProperty(it).isNullOrBlank() }

android {
    namespace = "com.example.ph_analyzer"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = JavaVersion.VERSION_17.toString() }
    defaultConfig {
        applicationId = releaseApplicationId ?: "com.example.ph_analyzer"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["phAppLabel"] = if (geminiResearch) "Labzo Research" else "Labzo"
    }
    signingConfigs {
        if (hasReleaseSigning) {
            create("production") {
                storeFile = rootProject.file(signingProperties.getProperty("storeFile"))
                storePassword = signingProperties.getProperty("storePassword")
                keyAlias = signingProperties.getProperty("keyAlias")
                keyPassword = signingProperties.getProperty("keyPassword")
            }
        }
    }
    buildTypes {
        release {
            signingConfig = if (!unsignedValidation && hasReleaseSigning) signingConfigs.getByName("production") else null
        }
    }
    sourceSets.getByName("release").manifest.srcFile(
        if (geminiResearch) "src/research/AndroidManifest.xml" else "src/offline/AndroidManifest.xml"
    )
}

// Compile-only CI builds may be unsigned. Normal release builds must never use debug keys.
val validateProductionRelease = tasks.register("validateProductionRelease") {
    doLast {
        if (!unsignedValidation) {
            check(!releaseApplicationId.isNullOrBlank() && !releaseApplicationId.startsWith("com.example.")) {
                "Set PH_APPLICATION_ID to your registered production application ID."
            }
            check(hasReleaseSigning) { "Configure android/key.properties with your production signing key." }
            check(!geminiResearch || releaseApplicationId?.endsWith(".research") == true) {
                "Build the adult research APK with a separate PH_APPLICATION_ID ending in .research."
            }
        }
    }
}
tasks.configureEach {
    if (name == "preReleaseBuild") dependsOn(validateProductionRelease)
}
flutter { source = "../.." }
