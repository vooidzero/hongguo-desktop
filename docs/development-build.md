# 从零搭建开发环境与构建应用

核对日期：2026-12-01。适用目标：Windows amd64（x64）和 macOS aarch64（arm64 / Apple Silicon）。命令默认在**本客户端仓库根目录**执行，另有 `cd` 的除外。

## 1. 版本与验证范围

| 项目 | 当前约定 |
| --- | --- |
| Flutter | **3.50.1**，以根目录 `.flutter-version` 为准 |
| Dart | Flutter 自带 **3.14.0**，不另装 Dart |
| 播放器 | media_kit / libmpv，依赖版本以 `pubspec.lock` 为准 |
| SDK 目录 | `.tools/flutter`，不提交 Git |
| Dart 包缓存 | `.tools/pub-cache`，不提交 Git |
| Windows | 已在 Windows x64、Visual Studio Community 2026 18.12.1、Windows SDK 10.0.26100.0 上构建并验证真实播放 |
| macOS | 工程与依赖已配置，**尚未在 Mac 实机编译和验收**；本节命令依据工程配置、锁定 Flutter 源码和官方文档核对 |

Windows 应用在 Windows 上构建；macOS 应用在 Mac 上构建，本文不提供跨系统交叉编译流程。macOS 工程的 deployment target 为 12.0，这不是开发机安装新版 Xcode 的最低系统要求；开发机应使用所选 Xcode 支持的 macOS。

构建不需要 Node.js、Go、Android Studio、Android SDK、系统 FFmpeg 或单独安装 mpv。Go 和 FFmpeg 仅用于可选的协议诊断；上游 openhongguo 仓库不是应用依赖。当前 Riverpod、Drift 是后续计划，不需要手工安装。

首次准备与构建需要网络：Flutter 引擎、pub.dev 依赖、GitHub 上的 libmpv 原生库，以及 macOS 的 CocoaPods / Swift Package Manager 依赖可能分别下载。预留足够空间，Visual Studio / Xcode 通常是占用最大的部分。

封面 HEIC 解码使用系统原生 API：Windows 使用 WIC，macOS 使用 ImageIO。不下载或编译第三方图片解码库。Windows 如果无法显示 HEIC 封面，请确认 Microsoft Store 的 HEIF 图像扩展以及所需的 HEVC 视频扩展已安装，安装后重启客户端；具体取决于系统现有编解码器。macOS 使用系统自带的 HEIC 支持，无需安装扩展。参见 [Microsoft WIC HEIF 文档](https://learn.microsoft.com/en-us/windows/win32/wic/heif-codec)。

真实封面验证：Windows 执行 `./scripts/flutter.ps1 test integration_test/cover_test.dart -d windows`；macOS 执行 `flutter test integration_test/cover_test.dart -d macos`。该测试需要网络，检查搜索及详情页实际解码后的图像，不依赖视频播放成功。

## 2. 获取本客户端源码

本仓库当前没有配置远程地址，不应把上游 `openhongguo` 当成本客户端源码。获取方式任选一种：

- 已有当前工作区：直接进入 `C:\Projects\codex\hongguo`。
- 从可访问的本客户端仓库克隆：将下面占位符替换为实际远程地址或本地 Git 仓库路径，再执行。

```text
git clone <本客户端仓库地址或已有本地仓库路径> hongguo
cd hongguo
```

- 从当前 Windows 工作区导出已提交源码，复制到另一台机器后解压：

```powershell
# 在当前仓库根目录执行；仅导出 HEAD 中已提交的文件。
git archive --format=zip --output=../hongguo-source.zip HEAD
```

源码 ZIP 不包含 Git 历史、未提交修改或 SDK。若希望保留历史，使用 Git 克隆。不要跨系统复制 `.tools/`、`.dart_tool/` 或 `build/`；在目标机器重新安装和生成。

## 3. Windows x64：首次安装

### 3.1 原生工具

1. 使用 Windows 10/11 x64，安装 [Git for Windows](https://git-scm.com/downloads/win)，确认新终端中 `git --version` 可用。
2. 安装 [Visual Studio Community](https://visualstudio.microsoft.com/downloads/)。在 Visual Studio Installer 中选择 **“使用 C++ 的桌面开发”**，保留 MSVC x64/x86 编译工具、Windows SDK、用于 Windows 的 C++ CMake 工具。Visual Studio Code 不能替代该工具链。工作负载要求见 [Flutter Windows 环境说明](https://docs.flutter.dev/platform-integration/windows/setup)。
3. 安装完成后重新打开 PowerShell。建议将仓库放在本用户可写的短路径，例如 `C:\Projects\hongguo`，不要放入 `Program Files`。

以下步骤使用 PowerShell。若脚本执行被本机策略阻止，可仅在本次终端执行：

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

### 3.2 安装项目固定版本 Flutter

在刚获取的客户端仓库根目录执行；已有 `.tools/flutter` 时不要重复克隆。

```powershell
New-Item -ItemType Directory -Force .tools | Out-Null
$flutterVersion = (Get-Content .flutter-version -Raw).Trim()
git clone --depth 1 --branch $flutterVersion https://github.com/flutter/flutter.git .tools/flutter
.\scripts\flutter.ps1 --version
.\scripts\flutter.ps1 config --enable-windows-desktop
.\scripts\flutter.ps1 precache --windows
.\scripts\flutter.ps1 doctor -v
.\scripts\flutter.ps1 devices
```

`flutter --version` 应显示 3.50.1 / Dart 3.14.0；`doctor` 的 Windows 和 Visual Studio 项应通过，`devices` 应包含 Windows。只做桌面开发时，无需为 Android 或 Chrome 项安装额外工具。

仓库的 PowerShell 包装脚本自动使用项目 SDK 和项目包缓存，不需要将 Flutter 永久加入系统 PATH。首次调用会下载 Dart 和工具缓存。也可以从 Flutter SDK archive 安装**同版本 Windows SDK**到 `.tools/flutter`，但不能让目录变成 `.tools/flutter/flutter`。

### 3.3 安装依赖与插件链接

```powershell
.\scripts\flutter.ps1 pub get
.\scripts\prepare-windows-plugins.ps1
```

未启用 Windows 开发者模式时，`pub get` 可能在依赖已下载后报 `Building with plugins requires symlink support`。此时继续运行项目的 `prepare-windows-plugins.ps1`：它读取 `.flutter-plugins-dependencies`，在 `windows/flutter/ephemeral/.plugin_symlinks` 下创建目录联接，不修改系统设置。

**只有这个插件链接错误可以按上述方式继续。** 如果 `pub get` 因版本解析或网络失败，先解决原始错误。脚本不替换已有链接；若更换依赖路径后链接指向旧位置，先执行 `flutter clean`，再重新运行 `pub get` 和联接脚本。

## 4. Windows：运行、验证、构建

### 开发运行

```powershell
.\scripts\flutter.ps1 run -d windows
```

这是 Debug 运行；终端中 `r` 热重载、`R` 热重启、`q` 结束。首次原生插件编译会比后续慢。

### 本地测试

```powershell
.\scripts\flutter.ps1 analyze
.\scripts\flutter.ps1 test
Push-Location packages/hongguo_api
..\..\scripts\dart.ps1 pub get
..\..\scripts\dart.ps1 analyze --fatal-infos
..\..\scripts\dart.ps1 test
Pop-Location
```

根目录测试与纯 Dart 协议包测试是两套测试，需要分别执行。包测试使用本地样例和回环服务；依赖下载完成后不需要真实短剧服务。

真实播放集成测试另行执行，会访问服务、创建或复用本机游客档案，并播放短段音视频：

```powershell
.\scripts\flutter.ps1 test integration_test/player_test.dart -d windows
```

### Release 构建与启动

先退出正在使用同一输出目录的客户端，避免 EXE / DLL 被占用。

```powershell
.\scripts\flutter.ps1 build windows --release
& .\build\windows\x64\runner\Release\hongguo_desktop.exe
```

在 Windows x64 主机上，本项目命令生成 x64 版本。产物目录为：

```text
build/windows/x64/runner/Release/
  hongguo_desktop.exe
  flutter_windows.dll
  libmpv-2.dll
  其他插件和图形 DLL
  data/
```

**分发或移动时保留整个 Release 目录，不能只复制 EXE。** 可以压缩为便携包：

```powershell
Compress-Archive -Path .\build\windows\x64\runner\Release\* -DestinationPath .\build\hongguo-windows-x64.zip -Force
```

另一台 Windows 机器若提示缺少 `VCRUNTIME` / `MSVCP`，安装微软官方 Visual C++ x64 Redistributable。当前构建流程生成便携目录/ZIP，没有生成安装向导或 MSIX，也不要求发布到应用商店。部署方式参考 [Flutter Windows 发布说明](https://docs.flutter.dev/deployment/windows)。

## 5. macOS arm64：首次安装

### 5.1 原生工具

在 Apple Silicon Mac 上使用原生 Terminal，不以 Rosetta 方式运行开发终端。

1. 安装完整 [Xcode](https://developer.apple.com/xcode/)，打开一次并完成组件安装；只有 Command Line Tools 不足以构建本项目。
2. 选择 Xcode 工具目录并完成首次初始化，然后按提示阅读、接受许可：

```sh
sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -runFirstLaunch
sudo xcodebuild -license
xcodebuild -version
uname -m
git --version
```

`uname -m` 应为 `arm64`。Xcode 不在默认位置时替换命令中的路径。安装要求与初始化方式见 [Flutter macOS 环境说明](https://docs.flutter.dev/platform-integration/macos/setup)。

3. 按 [Homebrew 官网](https://brew.sh/)安装 Homebrew 并完成其 PATH 提示，然后安装 CocoaPods：

```sh
brew install cocoapods
pod --version
```

本项目锁定的 `media_kit_libs_macos_video` 提供 `.podspec`，因此需要 CocoaPods；不能仅因工程启用了 Swift Package Manager 就跳过它。不要使用 Rosetta 的 Ruby / CocoaPods 混装 arm64 依赖。其他安装方法见 [CocoaPods 安装说明](https://guides.cocoapods.org/using/getting-started.html)。

### 5.2 安装固定 Flutter 与依赖

先取得本客户端源码并进入根目录，然后执行：

```sh
mkdir -p .tools
flutter_version="$(tr -d '\r\n' < .flutter-version)"
git clone --depth 1 --branch "$flutter_version" https://github.com/flutter/flutter.git .tools/flutter
export PATH="$PWD/.tools/flutter/bin:$PATH"
export PUB_CACHE="$PWD/.tools/pub-cache"
flutter --version
flutter config --enable-macos-desktop
flutter config --enable-macos-arm64-only
flutter precache --macos
flutter doctor -v
flutter devices
flutter pub get
```

每次开新终端，先进入仓库根目录并重新执行两行 `export`，再使用 `flutter` / `dart`。这里的 PATH 和包缓存均是绝对路径，进入子目录后仍有效；不要在协议包子目录重新计算 `$PWD/.tools`。

`--enable-macos-arm64-only` 是本项目锁定 Flutter 3.50.1 的配置项，会影响这台机器该 Flutter 配置下的其他项目；需要恢复 universal 默认行为时使用 `flutter config --no-enable-macos-arm64-only`。本版本默认 Release 可能生成 universal binary，因此不能只凭开发机是 Apple Silicon 就认定产物只有 arm64。

`doctor` 的 Xcode 和 CocoaPods 项应通过，`devices` 应包含 macOS。当前仓库尚未在 Mac 上生成和验证 CocoaPods 集成文件，首次 `run` / `build` 会由 Flutter 为仅支持 CocoaPods 的插件准备相关文件和执行依赖安装。不要先在 Windows 上手工执行 `pod install`，也不要用 `flutter create .` 覆盖现有平台配置。

## 6. macOS：运行、验证、构建

### 开发运行与本地测试

```sh
flutter run -d macos
```

退出开发运行后：

```sh
flutter analyze
flutter test
cd packages/hongguo_api
dart pub get
dart analyze --fatal-infos
dart test
cd ../..
```

真实播放集成测试（待 Mac 实机验收）：

```sh
flutter test integration_test/player_test.dart -d macos
```

### arm64 Release 构建、检查与启动

```sh
flutter build macos --release
lipo -archs build/macos/Build/Products/Release/hongguo_desktop.app/Contents/MacOS/hongguo_desktop
open build/macos/Build/Products/Release/hongguo_desktop.app
```

架构检查应输出 `arm64`。如果输出 `x86_64 arm64`，产物仍可在 Apple Silicon 运行，但不是单架构包；确认 arm64-only 配置后重新构建。若只输出 `x86_64`，不能通过本项目 arm64 验收。

产物是完整应用包 `build/macos/Build/Products/Release/hongguo_desktop.app`，保留整个 `.app` 内的 Frameworks 和资源。打包备份可用：

```sh
ditto -c -k --sequesterRsrc --keepParent \
  build/macos/Build/Products/Release/hongguo_desktop.app \
  build/hongguo-macos-arm64.zip
```

当前目标是本机个人使用，工程已有本地签名配置；首次 Mac 构建仍需确认实际签名结果。如果 Xcode 报签名错误，打开 `macos/Runner.xcworkspace`，在 Runner 的 Signing & Capabilities 检查本地签名选项、Bundle Identifier 和证书。不要把本地构建等同于已经完成 Developer ID 签名、公证或 App Store 发布；这些分发流程尚未实现，见 [Flutter macOS 发布说明](https://docs.flutter.dev/deployment/macos)。

工程 Debug 和 Release entitlement 均已包含 `com.apple.security.network.client`。修改签名或网络权限时，应同时检查两种配置，以免出现 Debug 可联网而 Release 无法取址的情况。

首次 Mac 构建后请检查 `git status`。若 Flutter 生成了 Podfile、Podfile.lock 或调整工程集成文件，审核后提交这些可复现构建配置；不要提交 Pods、编译产物和本机绝对路径缓存。

## 7. 日常更新与排错

- **版本一致性**：使用已提交的根目录及协议包 `pubspec.lock`；常规恢复环境用 `pub get`，不要用 `pub upgrade` 或 `flutter upgrade` 代替。SDK 版本变更应独立验证。
- **首次构建下载慢**：原生播放器库在平台构建阶段下载，`pub get` 成功不代表所有二进制已下载。检查 GitHub、Flutter 存储服务和 pub.dev 的网络可达性；不要禁用完整性校验。
- **Windows 找不到编译器**：在 Visual Studio Installer 确认 C++ 桌面工作负载及 SDK，然后重开终端、运行 `doctor -v`。不需要手工将 `cl.exe` 加入 PATH。
- **Windows 无法写入 EXE / DLL**：退出旧客户端后再构建，不能一边运行旧输出一边覆盖它。
- **macOS `pod` 不存在或架构冲突**：确认 `pod --version`、`uname -m` 和 Homebrew 的终端环境，先统一为原生 arm64 工具链。
- **macOS 缺少生成的 Swift 包、Podfile 或插件配置**：确认在 Mac 上从仓库根目录执行 `flutter pub get`，再执行 `flutter build macos --config-only` 检查迁移/依赖步骤的具体错误；不要直接双击尚未准备好的 `.xcodeproj` 绕过 Flutter。
- **清理后重建**：仅在缓存/配置确实失效时使用 `flutter clean`，随后 `pub get`；Windows 再运行联接脚本。清理会移除编译缓存，使下次构建变慢。
- **搜索/播放失败**：网络、上游接口、游客档案和媒体解码均可能影响运行，不应仅凭运行时取址失败判断编译环境无效。先区分编译错误和运行时错误。

客户端游客档案由 `path_provider` 存放在系统应用数据目录；命令行协议探针使用指定的 `data/` 文件，两者不是同一份档案。不要将设备档案、签名地址或内容密钥加入 Git。

收藏和观看历史保存在同一应用数据目录的 `library.json`，独立于设备档案和未来媒体缓存；升级时保留该文件即可保留记录。备份或手工恢复请先退出客户端，避免覆盖运行期间的新记录。

上游参考源码可选恢复：

```sh
git clone https://github.com/beilunyang/openhongguo.git references/openhongguo
git -C references/openhongguo checkout cac5dbc0e1150c0f93e309d8de68bb483f50f499
```

该目录被忽略，正常构建不需要它。播放器解码诊断命令及验证边界另见 `packages/hongguo_api/README.md`。
