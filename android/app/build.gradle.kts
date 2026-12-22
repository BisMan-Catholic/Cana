plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

/**
 * iCloud settings. The container is in gradle.properties. Each build type uses its own CloudKit
 * environment, as Xcode builds do: debug builds read and sign in to Development with
 * CLOUDKIT_API_TOKEN_DEV, and release builds to Production (the TestFlight and App Store data) with
 * CLOUDKIT_API_TOKEN. A CloudKit API token works only in the environment it was made in.
 *
 * The tokens and the sign-in callback URL (CLOUDKIT_CALLBACK_URL, set on both tokens) come from
 * CloudKit Console and never go in git: set them in ~/.gradle/gradle.properties, pass them with -P,
 * or set environment variables of the same names. A build without its token still builds and runs,
 * and says that iCloud isn't set up in it.
 */
fun setting(name: String): String =
    providers.gradleProperty(name).orElse(providers.environmentVariable(name)).orElse("").get()

val cloudKitContainer: String = providers.gradleProperty("canaCloudKitContainer").get()
val cloudKitCallbackUrl = setting("CLOUDKIT_CALLBACK_URL")

fun quoted(value: String) = "\"" + value.replace("\\", "\\\\").replace("\"", "\\\"") + "\""

android {
    namespace = "com.bismancatholic.cana"
    compileSdk {
        version = release(37) { minorApiLevel = 1 }
    }

    defaultConfig {
        // Never changes after the first Play Store release.
        applicationId = "com.bismancatholic.cana"
        // Android 8 and later (java.time and the Keystore features the sign-in needs).
        minSdk = 26
        targetSdk = 36
        versionCode = providers.gradleProperty("ckVersionCode").get().toInt()
        versionName = providers.gradleProperty("ckVersionName").get()
        // The Play screenshot test (androidTest), which the Google Play assets workflow runs.
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        buildConfigField("String", "CLOUDKIT_CONTAINER", quoted(cloudKitContainer))
        buildConfigField("String", "CLOUDKIT_CALLBACK_URL", quoted(cloudKitCallbackUrl))
    }

    signingConfigs {
        // CI passes the upload key through environment variables; local builds stay unsigned or debug-signed.
        val keystore = System.getenv("CK_UPLOAD_KEYSTORE")
        if (keystore != null) {
            create("upload") {
                storeFile = file(keystore)
                storePassword = System.getenv("CK_UPLOAD_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("CK_UPLOAD_KEY_ALIAS")
                keyPassword = System.getenv("CK_UPLOAD_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        debug {
            // Development data, so testing never touches real charts. Its own app ID keeps its
            // iCloud sign-in apart from the release build's, and lets both be installed at once.
            applicationIdSuffix = ".debug"
            buildConfigField("String", "CLOUDKIT_ENVIRONMENT", quoted("development"))
            buildConfigField("String", "CLOUDKIT_API_TOKEN", quoted(setting("CLOUDKIT_API_TOKEN_DEV")))
            // Charting (writing days to iCloud) is on only here, in Development, until a debug
            // iPhone build has shown that Core Data imports the days this app writes.
            buildConfigField("boolean", "CHARTING", "true")
        }
        release {
            buildConfigField("String", "CLOUDKIT_ENVIRONMENT", quoted("production"))
            buildConfigField("String", "CLOUDKIT_API_TOKEN", quoted(setting("CLOUDKIT_API_TOKEN")))
            // Read-only for now: Production holds real charts.
            buildConfigField("boolean", "CHARTING", "false")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfigs.findByName("upload")?.let { signingConfig = it }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
    }
}

dependencies {
    implementation(project(":core"))

    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material.icons)
    implementation(libs.androidx.activity.compose)
    // Apple's sign-in page, in a web view the app watches for the callback.
    implementation(libs.androidx.webkit)
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.kotlinx.coroutines.android)
    debugImplementation(libs.androidx.compose.ui.tooling)

    testImplementation(libs.junit)
    testImplementation(libs.kotlin.test)

    androidTestImplementation(libs.androidx.test.core)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.uiautomator)
}
