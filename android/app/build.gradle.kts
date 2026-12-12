import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 发布签名从本机的 android/key.properties 读取；这个文件和 keystore 都不入库。
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}
val hasReleaseKeystore = keystorePropertiesFile.exists()
// 正式包必须使用固定 release keystore。CI 只做构建验证，允许退回 debug 签名。
val allowDebugSigning = (findProperty("allowDebugSigning") as String?)?.toBoolean()
    ?: (System.getenv("CI") == "true")

android {
    namespace = "io.github.yvgui2004.pocketbook"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.yvgui2004.pocketbook"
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
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                val storeFilePath = keystoreProperties.getProperty("storeFile")
                    ?: error("android/key.properties 缺少 storeFile")
                storeFile = rootProject.file(storeFilePath)
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // 本机有 key.properties 时用固定 release keystore；没有则直接失败，
            // 避免误产出 debug 签名的“正式包”。CI 构建验证可用 CI=true 或
            // -PallowDebugSigning=true 退回 debug 签名（产物不可分发）。
            signingConfig = when {
                hasReleaseKeystore -> signingConfigs.getByName("release")
                allowDebugSigning -> {
                    logger.warn(
                        "android/key.properties not found; release build uses debug signing " +
                            "(allowDebugSigning). Do not distribute this artifact."
                    )
                    signingConfigs.getByName("debug")
                }
                // 没有密钥时先配置为 debug；真正执行 release 打包前由下方
                // task graph 检查统一拦截，build/assemble 也不能绕过。
                else -> signingConfigs.getByName("debug")
            }
        }
    }
}

// 不看命令行字符串，而看实际进入任务图的打包任务。这样 ./gradlew build、
// ./gradlew assemble 以及直接 assembleRelease/bundleRelease 都走同一道检查。
gradle.taskGraph.whenReady {
    val packagesRelease = allTasks.any { task ->
        task.project == project && task.name in setOf(
            "assembleRelease",
            "bundleRelease",
            "packageRelease",
        )
    }
    if (packagesRelease && !hasReleaseKeystore && !allowDebugSigning) {
        throw GradleException(
            "缺少 android/key.properties：正式包必须使用固定 release keystore 签名。" +
                "仅做构建验证请加 -PallowDebugSigning=true。"
        )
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
