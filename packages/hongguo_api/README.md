# hongguo_api

纯 Dart 协议包，不依赖 Flutter 或上游 SDK。参考版本与许可见 THIRD_PARTY_NOTICES.md。

## 当前实现（阶段 2a / 2b）

- 使用安全随机数生成匿名设备身份，固定的协议设备描述与请求头保持一致。
- 独立实现注册 JSON、gzip、SHA-512/AES-CBC tt-data 封装和 MD5 请求体摘要。
- 并发注册合并、成功后持久化、已有档案复用；没有自动换设备或无限重试。
- HTTP 总超时、响应体大小限制、gzip 解码、错误分类；错误文本不包含 URL、Cookie 或原始响应。
- 有序搜索参数，默认漫剧，翻页保留筛选；V5 播放请求使用 device_level=1 并请求全部清晰度。
- 搜索结果去重、详情和完整选集解析、0 起始集号归一化、播放模型分组、分辨率排序、备用 URL、独立音轨与加密标记。
- 当前仅解析明文和 Base64 HTTP(S) 播放地址；key_seed 封装地址尚未实现。
- 每档流独立保存 spade_a，纯 Dart 解析 AES-128 内容密钥；prepareMedia 仅接受已知编码的普通 MP4 或 CENC AES-CTR，未知加密和无效密钥明确拒绝，DASH/HLS 暂不接入解码适配。
- HongguoClient 提供真实搜索、详情和播放请求；签名直接绑定发送的有序查询串和请求体字节。
- Gorgon / Helios / Medusa 及旧接口 Argus / Ladon 与上游固定向量核对。Medusa field-13 当前仅实现并选择已验证的 variant 5，在最多 1024 毫秒的 ticket 窗口内寻找；没有声称支持全部变体。
- 播放 V5 返回空响应或 HTTP 404/405 时，使用同一档案尝试一次旧接口；不会自动换设备，也不会对限流、登录要求或其他错误进行兼容重试。

## 验证

在本目录使用项目锁定的 Dart SDK（Flutter 3.50.1 自带 Dart 3.14.0）：

```powershell
..\..\scripts\dart.ps1 pub get
..\..\scripts\dart.ps1 analyze --fatal-infos
..\..\scripts\dart.ps1 test
```

真实注册探针（按需运行；复用本地档案，不打印标识和票据）：

```powershell
..\..\scripts\dart.ps1 run bin/probe_registration.dart ../../data/device-profile.json
```

2026-11-28：33 项测试通过，静态检查无问题；真实注册返回有效设备身份及 ttreq 游客票据。
加密封装向量与独立的 .NET SHA512 / AES-CBC-PKCS7 实现交叉校验。
测试使用本地回环 HTTP 服务器和明确标注的合成样例，不请求真实搜索或播放接口。

真实搜索、详情和播放探针（复用现有档案，只打印结果摘要）：

```powershell
..\..\scripts\dart.ps1 run bin/probe_catalog.dart ../../data/device-profile.json 仙盆 --playback
```

2026-11-28 真实搜索返回 6 项，详情返回第 16 季及 288 个分集。播放新旧接口均为空响应；
现有档案和一次新档案对照没有取得片源，上游 SDK v0.4.1 独立诊断（关闭换设备重试）也未成功。
上游诊断仅为本地对照，不属于应用依赖。原因尚未确定，不将空响应解释为片源不存在。

2026-11-30 参考未合并 PR #17 改正 V5 路径、参考 PR #25 保留旧接口 Medusa 后，
已有设备成功取得播放模型。V5 直接返回 HTTP 200 / 24444 字节，无回退；旧接口单独验证也成功。
两部漫剧返回 360p / 480p / 540p / 720p / 1080p，编码 bytevc1，全部标记加密。
探针仅输出路由名称、状态、响应大小及流摘要，不打印 URL、票据、签名或响应正文。
完整上游核查及验证边界见 ../../docs/upstream-review-2026-11-30.md。

## 剩余工作

取址和 FFmpeg CENC 解码已验证；继续补充业务错误码、分页兼容、key_seed 地址，
以及 media_kit 实际播放。不能将短段命令行解码成功视为桌面 UI 播放完成。

## 短段解码验证（2026-11-30）

```powershell
..\..\scripts\dart.ps1 run bin/probe_decode.dart ../../data/device-profile.json 全球死考 C:/Tools/ffmpeg/bin/ffmpeg.exe
```

复用已有档案，自动选择返回模型中最高分辨率流。FFmpeg 7.1 对真实 1080p bytevc1
CENC AES-CTR 片源解码 5 秒（视频和音频均为必需映射），成功输出 150 帧、退出码 0。
探针设置网络及进程超时，只输出帧数、时长和退出码，不保存媒体、不打印密钥和签名 URL。
FFmpeg 是本步诊断工具，不是桌面程序运行依赖；后续由 media_kit/libmpv 接收 PreparedMedia。
本步最终 38 项测试通过、静态检查无问题；三种封装的合成向量经独立 Go 实现交叉核对。

`Playback.highestClearStream` 只选择已知兼容编码且未加密的流，是候选选择策略，
不保证当前机器的硬件解码成功。后续播放器负责真正的能力检测与故障回退。

## 播放取址修复（2026-12-03）

参考 [openhongguo issue #27](https://github.com/beilunyang/openhongguo/issues/27#issuecomment-7366571908)，
设备签名 flags 从 `04 05 00 00 00 00 00 00` 调整为 8 个零；Medusa 消息、外层封装和 Gorgon 共享同一来源，保持一致。
没有更换设备档案、修改请求路径或增加重试。历史模拟器签名测试向量保持原样。

同一档案、同一剧集对比：修改前 V5 和 legacy 均 HTTP 200 / 0 字节；修改后 V5 返回 24,633 字节，包含 1080p～360p 五档 bytevc1 流。
41 项协议测试及静态检查通过；Windows 真实桌面集成测试通过，覆盖封面、实际播放、暂停、倍速、切换清晰度和换集。
