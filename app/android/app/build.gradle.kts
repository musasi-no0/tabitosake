import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// リリース署名の設定。鍵はリポジトリの外に置き、scripts/build-release.sh がコンテナに渡す。
// RELEASE_KEY_PROPERTIES が無いときは debug 鍵で署名する（flutter run --release 用）。
val releaseKeyProperties = System.getenv("RELEASE_KEY_PROPERTIES")
    ?.let { file(it) }
    ?.takeIf { it.exists() }
    ?.let { f -> Properties().apply { f.inputStream().use { load(it) } } }

android {
    namespace = "io.github.musasino0.tabitosake"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "io.github.musasino0.tabitosake"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // アプリ一覧での表示名（AndroidManifest.xml の android:label）。debug・profile 版は見分けられるようにする
        manifestPlaceholders["appLabel"] = "旅と酒。"
    }

    signingConfigs {
        if (releaseKeyProperties != null) {
            create("release") {
                storeFile = file(releaseKeyProperties.getProperty("storeFile"))
                storePassword = releaseKeyProperties.getProperty("storePassword")
                keyAlias = releaseKeyProperties.getProperty("keyAlias")
                keyPassword = releaseKeyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            // リリース版と別のアプリとして並べてインストールできるようにする（署名が違うため）
            applicationIdSuffix = ".debug"
            manifestPlaceholders["appLabel"] = "旅と酒。debug"
        }
        // profile 版（性能の計測用。Flutter の Gradle プラグインが作る）も同じ理由で別のアプリにする。
        // 同じパッケージ名のままだと、署名の違いでリリース版の上に入れられず、記録を消して入れ直すことになりかねない
        maybeCreate("profile").apply {
            applicationIdSuffix = ".profile"
            manifestPlaceholders["appLabel"] = "旅と酒。計測"
        }
        release {
            signingConfig = signingConfigs.getByName(
                if (releaseKeyProperties != null) "release" else "debug"
            )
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
