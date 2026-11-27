# hongguo_api

纯 Dart 协议包，不依赖 Flutter 或上游 SDK。参考版本与许可见 THIRD_PARTY_NOTICES.md。

## 当前实现（阶段 2a）

- 使用安全随机数生成匿名设备身份，固定的协议设备描述与请求头保持一致。
- 独立实现注册 JSON、gzip、SHA-512/AES-CBC tt-data 封装和 MD5 请求体摘要。
- 并发注册合并、成功后持久化、已有档案复用；没有自动换设备或无限重试。
- HTTP 总超时、响应体大小限制、gzip 解码、错误分类；错误文本不包含 URL、Cookie 或原始响应。
- 有序搜索参数，默认漫剧，翻页保留筛选；V5 播放请求使用 device_level=1 并请求全部清晰度。
- 搜索结果去重、详情和完整选集解析、0 起始集号归一化、播放模型分组、分辨率排序、备用 URL、独立音轨与加密标记。
- 当前仅解析明文和 Base64 HTTP(S) 播放地址；key_seed 封装地址、内容密钥和播放适配尚未实现。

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

2026-11-28：20 项测试通过；真实注册返回有效设备身份及 ttreq 游客票据。
加密封装向量与独立的 .NET SHA512 / AES-CBC-PKCS7 实现交叉校验。
测试使用本地回环 HTTP 服务器和明确标注的合成样例，不请求真实搜索或播放接口。

## 下一步（阶段 2b）

实现并校验 Gorgon / Helios / Medusa 与播放 V5 签名，保持签名字节和发送字节一致；
接入搜索、详情、分集、播放解析的真实网络调用，补充协议错误码和分页兼容处理。
接着验证加密地址与内容密钥适配，以及 media_kit 实际解码；这些能力尚未完成，
不能将注册成功或样例解析成功视为真实播放成功。

`Playback.highestClearStream` 只选择已知兼容编码且未加密的流，是候选选择策略，
不保证当前机器的硬件解码成功。后续播放器负责真正的能力检测与故障回退。
