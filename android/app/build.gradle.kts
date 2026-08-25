import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// ─── Release signing (key.properties di-gitignore) ────────────────────────────
// Fallback ke debug signing bila key.properties tidak ada (build lokal/dev).
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) load(FileInputStream(f))
}
val hasReleaseKeystore = keystoreProperties.isNotEmpty()

android {
    namespace = "com.printeverywhere.app"
    // Pin eksplisit — jangan ikut flutter.* mentah agar perilaku FGS stabil
    // antar upgrade Flutter.
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.printeverywhere.app"
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // MultiDex support untuk apps dengan banyak dependencies
        multiDexEnabled = true
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = keystoreProperties["storeFile"]?.let { file(it as String) }
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                logger.warn("WARNING: key.properties tidak ditemukan — release APK pakai DEBUG signing!")
                signingConfigs.getByName("debug")
            }

            
            // Enable code shrinking, obfuscation, and optimization
            isMinifyEnabled = true
            
            // Enable resource shrinking
            isShrinkResources = true
            
            // ProGuard rules file
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
        debug {
            // Disable shrinking untuk build cepat saat development
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    // Split APK per ABI - akan menghasilkan beberapa APK lebih kecil
    // Flutter akan otomatis handle ini
    splits {
        abi {
            isEnable = true
            reset()
            // Hanya include ABI yang umum di HP (tidak perlu x86 untuk device fisik)
            include("arm64-v8a")
            isUniversalApk = true // Juga buat universal APK sebagai fallback
        }
    }
}

flutter {
    source = "../.."
}
