# 红果桌面客户端

个人使用的 Flutter 桌面客户端，目标平台为 Windows amd64 和 macOS aarch64。

## 技术方案

- Dart / Flutter：桌面界面与独立实现的接口客户端。
- media_kit / libmpv：视频播放，接入前先验证真实片源。
- Riverpod：应用状态。
- SQLite / Drift：按季收藏、最近播放分集、已播放分集集合与设置，不持久化集内时间进度。
- 不直接依赖 openhongguo SDK；协议实现参考 https://github.com/beilunyang/openhongguo 。

## 功能约定

- 首页：搜索、收藏、最近观看；搜索默认筛选漫剧，可切换真人剧。
- 详情：封面、标题、集数、热度、评分、标签、简介，按接口实际字段展示；选集网格始终展开。
- 播放：保持画面比例，右侧选集，支持分季、每 30 集分组、当前播放与已观看状态。
- 倍速：0.75、1、1.5、2、3，以及自定义；清晰度默认最高可播放项。
- 切换清晰度恢复进度与播放状态；收藏和观看历史保存在本机。
- 历史和收藏以短剧的单独一季为单位，卡片显示季标记和最近播放集号／该季总集数；点击直接从头播放该季最近观看的分集，尚未观看时从第 1 集开始。
- 每季保存最近播放的一个分集，以及独立的已播放分集集合。详情页定位并突出最近播放分集；网格区分未播放、已播放和当前／最近播放状态。
- 后期加入最近分集媒体缓存，默认总容量 2 GB，可设置；命中可用缓存时优先本地回看。
- 历史与缓存的具体约定见 [观看记录与缓存需求](docs/playback-history-cache.md)。
- 首版不包含推荐、评论、弹幕。
- 界面固定浅色：浅灰背景、白色卡片、青绿色强调色。Windows 使用 Segoe UI，中文回退到 Microsoft YaHei UI / Microsoft YaHei；macOS 使用 PingFang SC。语言环境固定为 zh_CN。

## 开发阶段

每个对话回合完成一个阶段，验证后进行 Git 提交。

1. 环境检查、桌面工程骨架和 Windows 编译验证。
2. 独立协议模块：2a 注册、数据模型和解析；2b 签名与真实搜索、详情、分集、播放链路验证。
3. 播放器：倍速、清晰度、选集、异常处理。
4. 按参考截图完成桌面首页、搜索、详情与播放布局。
5. 按季收藏、最近播放分集、已播放标记和设置持久化（不记录集内时间）。
6. 最近分集媒体缓存、容量设置与自动淘汰。
7. Windows/macOS 打包与平台验收。

## 本地开发

Flutter SDK 放在 `.tools/flutter`，不提交到 Git。Windows 使用 `scripts/flutter.ps1` 调用本地 SDK。
当前锁定 Flutter 3.50.1（Dart 3.14.0），版本记录在 `.flutter-version`；依赖锁文件提交到 Git。
macOS 使用相同稳定版本的 Flutter SDK 与 Xcode；必须在 macOS 环境构建和验证。

```powershell
.\scripts\flutter.ps1 pub get
.\scripts\flutter.ps1 analyze
.\scripts\flutter.ps1 test
.\scripts\flutter.ps1 build windows --release
.\scripts\flutter.ps1 run -d windows
```

Windows 构建输出为 `build/windows/x64/runner/Release/`，运行或分发时需保留整个目录，不能只复制 EXE。

原始界面参考由用户提供：详情页采用封面与基本信息区，分集从单行改为展开网格；播放页将移动端底部选集面板改为桌面右侧栏。
截图保存在 `docs/reference/`，仅作为设计参考，不作为应用内容。

## 上游协议参考

`references/openhongguo/` 是独立克隆的上游仓库，保留自身 Git 历史，并被本仓库忽略；不是应用依赖。
新工作区可运行 `git clone https://github.com/beilunyang/openhongguo.git references/openhongguo` 恢复参考源码。
首次参考版本为 `cac5dbc0e1150c0f93e309d8de68bb483f50f499`（v0.4.1）。

## 阶段 1 验证（2026-11-28）

- Visual Studio Community 2026 18.12.1、MSVC x64/x86、CMake、Windows SDK 10.0.26100.0 检查通过。
- `flutter analyze`：无问题。
- `flutter test`：默认漫剧、筛选切换与首页/收藏/历史导航测试通过。
- `flutter build windows --release`：Windows x64 Release 构建成功。
- 当前界面为工程骨架，搜索、片源、播放和数据库尚未接入；不代表功能已经完成。
- macOS 工程已生成并配置网络访问权限，尚未在 macOS 构建和运行。

## 阶段 2a 验证（2026-11-28）

- `packages/hongguo_api`：独立 Dart 协议包，未链接或调用 openhongguo SDK。
- 匿名注册真实请求成功，返回有效设备档案和游客票据；档案仅保存在忽略的 `data/` 目录。
- 20 项测试通过，涵盖注册加密向量、并发与持久化、搜索筛选、解析、播放加密标记及 HTTP 限制。
- 搜索/播放签名和真实片源播放属于下一步 2b，当前 UI 仍未接入；样例不会注入界面。
- 包内 README 记录验证命令、支持范围和剩余工作。

## 阶段 2b 验证（2026-11-28）

- 独立实现 Gorgon / Helios / Medusa 及旧播放接口 Argus / Ladon 签名；固定向量交叉校验通过。
- 新增 HongguoClient 搜索、详情与播放请求；真实搜索返回 6 项，详情返回第 16 季及 288 个分集。
- 播放 V5 空响应或 HTTP 404/405 时，只尝试一次旧接口；限流、认证及其他错误直接返回，复用同一设备。
- 33 项协议测试和包内静态检查通过。
- 当前播放实测仍为空响应；使用上游 v0.4.1 SDK 关闭换设备重试进行独立对照，也未取得播放结果。不能据此确定服务端原因或排除客户端兼容问题。
- 真实片源与解码验证尚未完成；下一步先排查播放链路，再接入播放器。UI 仍为骨架，尚未连接协议包。

## 播放取址修复（2026-11-30）

- 核查上游最新主分支、公开 Issue 与 PR；主分支仍为 v0.4.1，相关修复尚未合并。
- 参考 PR #17 修正 V5 路径，参考 PR #25 保留旧接口 Medusa；保持独立 Dart 实现。
- 使用已有设备验证两部漫剧，新路径成功取得五档播放模型；旧接口单独验证也成功。没有换设备。
- 返回流均为加密 bytevc1；尚未实现内容密钥与解密播放，不能视为实际播放成功。
- 详情见 [上游核查记录](docs/upstream-review-2026-11-30.md)。下一步完成加密媒体适配和播放器验证。

## 加密媒体适配（2026-11-30）

- 独立 Dart 实现 spade 内容密钥解析，按清晰度分别保留密钥材料，避免不同流误用同一密钥。
- 明确区分可准备播放的普通 MP4 / CENC AES-CTR 与暂不支持的编码、容器及加密方式。
- 使用现有设备取得全球死考首集的 1080p bytevc1 片源；FFmpeg 7.1 成功解码前 5 秒音视频、150 帧，退出码 0，未保存媒体。
- app_v1 / app_v2 / web_v2 合成向量与上游 Go 实现交叉核对通过；自动测试覆盖每档独立密钥、异常输入和不支持格式的拒绝处理。
- 当前完成的是解码链路验证；尚未接入 media_kit 的桌面画面显示、倍速与选集。下一步完成播放器接入。
