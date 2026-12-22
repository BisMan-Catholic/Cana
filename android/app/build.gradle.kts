plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

/**
 * iCloud settings. The container and environment are in gradle.properties. The CloudKit API token and
 * its sign-in callback URL come from CloudKit Console and never go in git: set canaCloudKitApiToken
 * and canaCloudKitCallbackUrl in ~/.gradle/gradle.properties (or pass -P), or the
 * CANA_CLOUDKIT_API_TOKEN and CANA_CLOUDKIT_CALLBACK_URL environment variables. Without a token the
 * app builds and runs, and says that iCloud isn't set up in this build.
 */
fun setting(property: String, env: String): String =
    providers.gradleProperty(property).orElse(providers.environmentVariable(env)).orElse("").get()

val cloudKitContainer: String = providers.gradleProperty("canaCloudKitContainer").get()
val cloudKitEnvironment: String = providers.gradleProperty("canaCloudKitEnvironment").get()
val cloudKitApiToken = setting("canaCloudKitApiToken", "CANA_CLOUDKIT_API_TOKEN")
val cloudKitCallbackUrl = setting("canaCloudKitCallbackUrl", "CANA_CLOUDKIT_CALLBACK_URL")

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
        buildConfigField("String", "CLOUDKIT_CONTAINER", quoted(cloudKitContainer))
        buildConfigField("String", "CLOUDKIT_ENVIRONMENT", quoted(cloudKitEnvironment))
        buildConfigField("String", "CLOUDKIT_API_TOKEN", quoted(cloudKitApiToken))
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
        release {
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
}
