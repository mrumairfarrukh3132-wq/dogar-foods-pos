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
        versionName = "0.1.0"
    }
}
