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
// Which Mihon extension API the native host is built against:
//   own       - Yomiko's own re-implementation of the 1.4 / 1.5 API (src/mihonapi-own)
//   vendored  - Mihon's real source-api, copied by tools/vendor_mihon.py (src/mihon-vendored) + the 1.6 adapter (src/mihon16)
val mihonApi = (findProperty("yomikoMihonApi") as String?) ?: "own"
val vendored = nativeEnabled && mihonApi == "vendored"

// Files from older layouts (they moved to src/mihonapi-own and src/mihon16). Unzipping a new version over an old checkout leaves
// the old copies behind, and then every class is compiled twice ("Redeclaration" / "Conflicting overloads"). Remove them first.
listOf(
    "src/native/java/eu/kanade/tachiyomi/source",
    "src/native/java/eu/kanade/tachiyomi/util",
    "src/native/java/eu/kanade/tachiyomi/network/Requests.kt",
    "src/native/java/eu/kanade/tachiyomi/network/OkHttpExtensions.kt",
    "src/native/java/eu/kanade/tachiyomi/network/ProgressListener.kt",
    "src/native/java/eu/kanade/tachiyomi/network/ProgressResponseBody.kt",
    "src/native/java/eu/kanade/tachiyomi/network/interceptor/RateLimitInterceptor.kt",
    "src/native/java/eu/kanade/tachiyomi/network/interceptor/SpecificHostRateLimitInterceptor.kt",
    "src/native/java/com/krisuu24/yomiko/mihon/MihonEngine.kt",
    "src/mihonapi-own/java/eu/kanade/tachiyomi/network/interceptor/RateLimitInterceptor.kt",
    "src/mihonapi-own/java/eu/kanade/tachiyomi/network/interceptor/SpecificHostRateLimitInterceptor.kt",
).forEach { delete(file(it)) }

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
        val main = sourceSets.getByName("main").java
        main.srcDir("src/native/java")
        if (vendored) {
            main.srcDir("src/mihon16/java")
            main.srcDir("src/mihon-vendored/java")
        } else {
            main.srcDir("src/mihonapi-own/java")
        }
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
    implementation("org.jspecify:jspecify:1.0.0")         // annotations used in newer Jsoup signatures
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("io.coil-kt:coil-compose:2.7.0")

    if (nativeEnabled) {
        // LNReader / JS plugins
        implementation("io.github.dokar3:quickjs-kt:+")
        // Mihon extension host
        implementation("io.reactivex:rxjava:1.3.8")
        implementation("uy.kohesive.injekt:injekt-core:1.16.1")      // Maven Central (the JitPack coordinates are gone); same package names as Mihon uses
        implementation("androidx.preference:preference-ktx:1.2.1")
    }
    if (vendored) {
        // things Mihon's own sources need
        implementation("org.jetbrains.kotlinx:kotlinx-serialization-protobuf:1.9.0")
        implementation("com.squareup.okhttp3:okhttp-brotli:5.1.0")
        implementation("org.jetbrains.kotlinx:kotlinx-serialization-json-okio:1.9.0")   // Json.decodeFromBufferedSource (Mihon's OkHttpExtensions)
        implementation("com.squareup.logcat:logcat:+")
        implementation("androidx.core:core-ktx:1.15.0")
    }
}
