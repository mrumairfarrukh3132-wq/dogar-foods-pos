plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}
android {
    namespace = "com.dogar.kitchen"
    compileSdk = 35
    defaultConfig {
        applicationId = "com.dogar.kitchen"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "0.2.0"
    }
    flavorDimensions += "appRole"
    productFlavors {
        create("relay") {
            dimension = "appRole"
            applicationId = "com.dogar.relay"
            resValue("string", "app_name", "Dogar Relay")
            buildConfigField("String", "APP_ROLE", "\"RELAY\"")
        }
        create("kitchen") {
            dimension = "appRole"
            applicationId = "com.dogar.kitchen"
            resValue("string", "app_name", "Dogar Kitchen")
            buildConfigField("String", "APP_ROLE", "\"KITCHEN\"")
        }
    }
    buildFeatures { buildConfig = true }
}
