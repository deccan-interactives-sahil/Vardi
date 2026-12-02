import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

val keyFile = rootProject.file("key.properties")
val upload = Properties()
if (keyFile.isFile) keyFile.inputStream().use(upload::load)

android {
    namespace = "com.vardi.fitness"
    compileSdk = 36
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    defaultConfig {
        applicationId = "com.vardi.fitness"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    signingConfigs {
        if (keyFile.isFile) create("upload") {
            storeFile = file(upload.getProperty("storeFile"))
            storePassword = upload.getProperty("storePassword")
            keyAlias = upload.getProperty("keyAlias")
            keyPassword = upload.getProperty("keyPassword")
        }
        val debugPath = providers.environmentVariable("VARDI_TEST_DEBUG_KEYSTORE").orNull
        if (debugPath != null) getByName("debug").storeFile = file(debugPath)
    }
    buildTypes {
        release {
            if (keyFile.isFile) signingConfig = signingConfigs.getByName("upload")
        }
    }
}
kotlin {
    compilerOptions.jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
}
flutter {
    source = "../.."
}

dependencies {
    testImplementation("junit:junit:4.12")
}
