import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

// "Native" sources (QuickJS for LNReader/JS plugins + the Mihon extension host) live in src/native.
// CI first builds with them; if they fail to compile it rebuilds with -PyomikoNative=false so the app still ships.
val nativeEnabled = (findProperty("yomikoNative") as String?) != "false"

android {
    namespace = "com.krisuu24.yomiko"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.krisuu24.yomiko"
        minSdk = 26
        targetSdk = 34
        versionCode = (findProperty("yomikoVersionCode") as String?)?.toIntOrNull() ?: 1
        versionName = (findProperty("yomikoVersionName") as String?) ?: "1.0.0"
    }

    signingConfigs {
        // Stable release key from CI secrets (see android/README.md). Without it the debug key is used.
        val ks = System.getenv("YOMIKO_KEYSTORE")
        if (ks != null && file(ks).exists()) {
            create("release") {
                storeFile = file(ks)
                storePassword = System.getenv("YOMIKO_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("YOMIKO_KEY_ALIAS")
                keyPassword = System.getenv("YOMIKO_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures {
        compose = true
    }
    if (nativeEnabled) {
        sourceSets.getByName("main").java.srcDir("src/native/java")
    }
    packaging {
        resources.excludes += "/META-INF/{AL2.0,LGPL2.1}"
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2024.10.01")
    implementation(composeBom)
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("com.squareup.okhttp3:okhttp:5.1.0")
    implementation("org.jsoup:jsoup:1.18.1")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("io.coil-kt:coil-compose:2.7.0")

    if (nativeEnabled) {
        // LNReader / JS plugins
        implementation("io.github.dokar3:quickjs-kt:+")
        // Mihon extension host
        implementation("io.reactivex:rxjava:1.3.8")
        implementation("com.github.inorichi.injekt:injekt-core:65b0440")
        implementation("androidx.preference:preference-ktx:1.2.1")
    }
}
