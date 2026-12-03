pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
    // KSP drives Room's annotation processing. KSP 2.3+ is decoupled from the
    // Kotlin plugin version.
    id("com.google.devtools.ksp") version "2.3.14" apply false
    // Compose compiler for the Glance home-screen widget. Version tracks the
    // Kotlin plugin above (2.4.20).
    id("org.jetbrains.kotlin.plugin.compose") version "2.4.20" apply false
}

include(":app")
