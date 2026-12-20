plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
}

android {
    // Wie auf dem iPhone: intern „Hielos“, für Nutzer „Eis gude!“.
    namespace = "de.kirchnerm.hielos"
    compileSdk { version = release(37) { minorApiLevel = 1 } }

    defaultConfig {
        // Play-Paketname; im Store unveränderlich. Der Code-Namespace bleibt intern „hielos“.
        applicationId = "de.kirchner.eisgude"
        minSdk = 26
        targetSdk = 36
        versionCode = 2
        versionName = "1.0"
    }

    signingConfigs {
        // Upload-Schlüssel liegt außerhalb des Repos, Angaben in ~/.gradle/gradle.properties.
        create("release") {
            val path = providers.gradleProperty("EISGUDE_UPLOAD_STORE_FILE").orNull
            if (path != null) {
                storeFile = file(path)
                storePassword = providers.gradleProperty("EISGUDE_UPLOAD_STORE_PASSWORD").orNull
                keyAlias = providers.gradleProperty("EISGUDE_UPLOAD_KEY_ALIAS").orNull
                keyPassword = providers.gradleProperty("EISGUDE_UPLOAD_KEY_PASSWORD").orNull
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // Ohne Upload-Schlüssel (lokal) mit dem Debug-Schlüssel signieren, damit sich der
            // Release-Build installieren lässt. In den Play Store geht nur der Upload-Schlüssel.
            signingConfig = if (providers.gradleProperty("EISGUDE_UPLOAD_STORE_FILE").isPresent) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // Dieselbe Fixture wie die Swift-Tests von HielosKit.
    sourceSets.getByName("test").resources.srcDir("../../HielosKit/Tests/HielosKitTests/Resources")

    packaging { resources.excludes += "/META-INF/{AL2.0,LGPL2.1}" }
}

dependencies {
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.ui.tooling.preview)
    implementation(libs.compose.material3)
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.process)
    implementation(libs.androidx.work)
    implementation(libs.glance.appwidget)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.kotlinx.coroutines.android)
    debugImplementation(libs.compose.ui.tooling)
    testImplementation(libs.kotlin.test.junit)
}
