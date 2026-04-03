plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.thermal_printer_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.example.thermal_printer_app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        
        // MultiDex support untuk apps dengan banyak dependencies
        multiDexEnabled = true
    }

    // ═════════════════════════════════════════════════════════════════════════════
    // APK SIZE OPTIMIZATION
    // ═════════════════════════════════════════════════════════════════════════════
    
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            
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
