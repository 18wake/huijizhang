plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.huijizhang.huiwanji"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.huijizhang.huiwanji"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // 版本号以 pubspec.yaml 的 version: x.y.z+code 为准（勿在此硬编码）。
        // pubspec 只能放合法三段版本；显示版本按约定拼成 v{主}.{次}.{当日迭代}.{MMDD}：
        // versionCode 形如 YYMMDDNN（NN = 当日迭代序号，MMDD = 月日），例：
        // 8.0.0+26102300 → v8.0.0.1023；同日第二版 26102301 → v8.0.1.1023。
        versionCode = flutter.versionCode
        versionName = run {
            val vc = flutter.versionCode?.toString()?.toIntOrNull() ?: 0
            val iter = vc % 100
            val mmdd = ((vc / 100) % 10000).toString().padStart(4, '0')
            val base = (flutter.versionName ?: "1.0.0").split(".")
            if (vc >= 10000000) "${base[0]}.${base[1]}.$iter.$mmdd"
            else flutter.versionName ?: "1.0.0"
        }
    }

    buildTypes {
        release {
            // 0.5.1：显式关闭 R8 代码混淆/优化与资源收缩（AGP 9 起 release 默认开启）。
            // 上一版线上出现「自动记账失效、通知捕获不到、常驻通知消失」，
            // 高强度混淆/优化对通知监听服务这类系统回调路径有风险，
            // 本 App 以可靠性优先，宁可包体大一点也不做混淆。
            isMinifyEnabled = false
            isShrinkResources = false
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // 微信转账完成页偶尔不暴露无障碍文本；中文模型随包提供，离线识别截图。
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20180813")
}
