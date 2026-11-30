# 上游核查与播放取址修复

核查时间：2026-11-30（Asia/Shanghai）。读取 GitHub 公开页面、API 和 Git 引用；没有发布 Issue、评论或 PR。

## 上游状态

`origin/main` 仍为 `cac5dbc0e1150c0f93e309d8de68bb483f50f499`（v0.4.1）；本地参考仓库已 fetch，未改动主分支文件。核查时有 5 个开放 Issue、8 个开放 PR。

| 来源 | 发现 | 本项目处理 |
| --- | --- | --- |
| [PR #17](https://github.com/beilunyang/openhongguo/pull/17) | V5 路径去掉 player 段，保留结尾斜线 | 已独立应用并实测 |
| [PR #25](https://github.com/beilunyang/openhongguo/pull/25) | 旧播放请求需要保留 x-medusa | 已独立应用并单独实测；参考提交 09a0160f6f728bac624ea737eb4fdff1102e0303 |
| [PR #23](https://github.com/beilunyang/openhongguo/pull/23) | 提议整体回退签名版本、明文请求体和 device_level=4 | 未采用；现有签名及 gzip 请求已成功，无需同时更换多项参数 |
| [PR #16](https://github.com/beilunyang/openhongguo/pull/16) | 增加 video_tab 备用接口 | 已查看差异，暂未增加第三条路径 |
| [PR #22](https://github.com/beilunyang/openhongguo/pull/22) | 自定义备用 Provider | 暂未引入外部服务 |
| [PR #26](https://github.com/beilunyang/openhongguo/pull/26) | 搜索结果遗漏 series_cover | 本项目已读取该字段，本步补充回归断言 |
| [Issue #24](https://github.com/beilunyang/openhongguo/issues/24) | 合集 ID 查询失败、部分季缺少合集 ID 和集数 | 后续分季功能需区分季 ID 和合集 ID，不把缺字段直接当下架 |
| [Issue #15](https://github.com/beilunyang/openhongguo/issues/15) | 再次无法播放 | 仍开放，不能以其标题判定当前所有接口不可用 |

其他开放项包括搜索范围问题、初次使用失败、CLI 窗口大小，以及编解码筛选和首页卡片增强。本步没有直接合并任何 PR。PR 的作者实测陈述与本项目实测分开记录。

GitHub 匿名 REST API 在读取部分 PR 文件时触发限流；之后使用公开 Git 引用和页面查看，不把失败请求返回的数据当成相应 PR 差异。

## 本机验证

- 复用 11 月 28 日注册的本地设备，无新增注册或设备替换。
- 只改 V5 路径时，仙盆第 17 季首集取得五档模型。
- 单独验证旧接口：本地探针模拟 V5 404，使客户端仅向旧接口发送真实播放请求；保留 Medusa 后取得五档模型。
- 全球死考首集：探针记录 V5 HTTP 200、24444 字节，未走旧接口回退。
- 返回 1080p、720p、540p、480p、360p，编码 bytevc1，均标记加密；未下载媒体、未验证内容解密或播放器解码。
- 新路径固定值、gzip 签名字节、旧接口 Medusa、回退上限和认证/限流不重试均由自动测试覆盖。
- 33 项协议测试通过；追加搜索封面断言后定向复测通过，最终包内静态检查无问题。UI 未修改，本步未重新构建桌面安装包。

## 范围

本步解决已观察到的空响应取址问题。接口仍可能变化，当前成功不保证所有短剧、所有设备和未来日期都可用。下一步处理内容密钥、加密媒体适配和 media_kit 实际播放；UI、收藏和缓存仍按既定阶段推进。
