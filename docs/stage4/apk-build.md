# APK 构建记录（2026-12-15）

## 一、产物

| 项 | 值 |
|---|---|
| 文件 | `dist/PKMon-v21.apk` |
| 大小 | 63.7 MB |
| SHA256 | `8BF946C006C257E8A79AB03BC6F30C122C10B2119681AF58F2FEC3349E943893` |
| 构建命令 | `flutter build apk --release` |
| 签名 | debug keystore（AGP 自动生成，用于课程演示；发布需正式签名） |
| ABI | arm64-v8a / armeabi-v7a / x86_64 |

## 二、本机构建环境（缺一样都会失败）

| 组件 | 版本 | 路径 | 备注 |
|---|---|---|---|
| Android SDK | — | `C:\android-sdk` | 必须是 ASCII 路径 |
| platform | android-36 | `platforms\android-36` | Flutter 3.47 要求 SDK 36 |
| build-tools | 36.0.0（必需）、36.1.0、35.0.0、28.0.3 | `build-tools\*` | R8 找 36.0.0 |
| platform-tools | latest | `platform-tools\` | 含 adb |
| NDK | 28.2.13676358（r28c） | `ndk\28.2.13676358` | Flutter 默认要求 |
| CMake | 3.22.1 | `cmake\3.22.1`（含 bin/share/doc） | NDK 需要 |
| JDK | 17 | `.tools\jdk17\jdk17.0.20_12` | AGP 要求 |
| Gradle | 9.3.1 | `tmp/gradle-home`（GRADLE_USER_HOME 必须可写） | wrapper 走华为云镜像 |
| PUB_CACHE | — | `C:\pwork\pubcache` | 含中文路径会导致 ninja chdir 失败 |
| ANDROID_USER_HOME | — | `C:\pwork\.android` | 默认 `~/.android` 在本机被拒写 |
| APPDATA / LOCALAPPDATA | — | `tmp\darthome\...` | Flutter 写 `.flutter_tool_state` 需要可写 |

## 三、踩过的坑（按顺序）

| # | 现象 | 原因 | 解决 |
|---|---|---|---|
| 1 | `sdkmanager` 报 Failed to download any source lists | 网络/代理 | 改用手动下载 SDK 组件 zip（repository2-3.xml 查文件名） |
| 2 | Flutter 要 SDK 36 / build-tools 28.0.3 | SDK 版本不足 | 补 platform-36、build-tools 36.1.0/28.0.3 |
| 3 | `~/.gradle/wrapper` 访问失败 | GRADLE_USER_HOME 不可写 | 设 `GRADLE_USER_HOME=C:\...\tmp\gradle-home` |
| 4 | `Could not resolve com.android.databinding` | 网络慢/超时 | 加阿里云 maven 镜像（settings.gradle.kts、build.gradle.kts） |
| 5 | NDK not configured | 未装 NDK | 手动下载 r28c → `ndk\28.2.13676358` |
| 6 | CMake 3.22.1 not found / CMAKE_ROOT 找不到 | 未装 / 目录结构错 | 手动下载 cmake-3.22.1-windows.zip，保留 bin+share+doc 结构 |
| 7 | `ninja: chdir ... No such file` | PUB_CACHE 路径含中文 | 把 pub cache 复制到 `C:\pwork\pubcache` 并 `flutter pub get` |
| 8 | `AccessDeniedException: .../.android/debug.keystore.lock` | `~/.android` 不可写 | 设 `ANDROID_USER_HOME=C:\pwork\.android` |

## 四、给别人构建的命令（PowerShell）

```powershell
$env:ANDROID_HOME="C:\android-sdk"; $env:ANDROID_SDK_ROOT="C:\android-sdk"
$env:JAVA_HOME="<JDK17>"; $env:ANDROID_USER_HOME="C:\pwork\.android"
$env:PUB_CACHE="C:\pwork\pubcache"; $env:GRADLE_USER_HOME="<可写目录>"
$env:APPDATA="<可写目录>"; $env:LOCALAPPDATA="<可写目录>"
$env:PATH="$env:JAVA_HOME\bin;C:\android-sdk\platform-tools;C:\android-sdk\cmake\3.22.1\bin;$env:PATH"
cd C:\pwork\client
flutter pub get
flutter build apk --release
# 产物：build\app\outputs\flutter-apk\app-release.apk
```

## 五、真机安装（手机连上后）

1. 手机：设置 → 关于手机 → 连点版本号 7 次 → 开发人员选项 → 开 USB 调试（HarmonyOS 4.2 支持 APK）。
2. USB 连接电脑，手机弹窗允许调试。
3. `adb install -r dist\PKMon-v21.apk`（adb 在 `C:\android-sdk\platform-tools\adb.exe`）。
4. 打开 PKMon → 允许定位权限 → 走到图书馆 → 验证驻留/遭遇/答题。
