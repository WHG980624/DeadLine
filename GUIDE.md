[← 返回 DeadLine](README.md) · [English](GUIDE.en.md)

# DeadLine 使用指南

<p align="center">
  <picture>
    <source media="(max-width: 680px) and (prefers-color-scheme: dark)" srcset="assets/readme/compact-guide-map-zh-dark.svg">
    <source media="(max-width: 680px)" srcset="assets/readme/compact-guide-map-zh-light.svg">
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/guide-map-zh-dark.svg">
    <img src="assets/readme/guide-map-zh-light.svg" width="100%" alt="会议摘要与全文分别在截止前 30 天、7 天和 1 天提醒。订阅默认提前 1 天和 1 小时提醒，可加选 15 分钟。额外重置有预告时通知，时间确定后提前 30 分钟再提醒。个人自然重置可单独设置。">
  </picture>
</p>

## 初次使用

1. [下载 DeadLine](https://github.com/WHG980624/DeadLine/releases/latest)，打开 DMG，把 **DeadLine.app** 拖到「应用程序」。
2. 打开 DeadLine，允许发送通知。首次安装时三个列表都为空。点击菜单栏的沙漏，进入对应分类，点右下角的「＋」添加。
3. 如果希望每天自动运行，在设置里打开「开机自动启动」。提醒需要 DeadLine 在后台运行。

这个版本使用本地临时签名，未经过 Apple 公证。如果提示“无法验证开发者”，先确认下载来源可信、文件未被篡改，再按 [Apple 的说明](https://support.apple.com/zh-cn/102445) 在「系统设置 → 隐私与安全性」中处理。

如果提示“已损坏”，请停止打开，核对来源并重新下载。

## 关注会议

在「会议」里点右下角的「＋」，搜索会议简称，选中要投的会议。展开卡片就能看到摘要、全文和补充材料各自的截止时间，离得最近的阶段排在最前面。

截稿时间可按本地时间或北京时间显示。将指针停在日期上，可查看会议公布的原始时间和时区。

会议日程来自 [CCFDDL](https://ccfddl.com/)。你可以按 CCF 等级和研究方向筛选，也可以手动添加目录里没有的会议或期刊。对于多轮投稿的会议，可以只关注指定的轮次或 Track。

- 正常情况下，成功同步后的 24 小时内会沿用本地日程。想马上核对，可以在设置里点「立即同步 CCFDDL」。
- 如果会议改期，提醒会按新日期重新计算。同步会保留你选定的轮次、手动补充的材料截止时间和备注。来源里的 `TBD` 不会覆盖已有日期。
- 如果摘要已经截止，全文日期还没公布，会议会留在「待公布」。最后一个阶段截止满 30 天后，会议移出主列表，备份里仍然保留。
- 按 `⌘F` 搜索已关注的会议。右键点卡片可以复制截止时间或打开征稿页面。临近截稿时，请以会议官网为准。

## 订阅和账期

在「订阅」里填写名称、到期时间和续费周期。到期时间可精确到分钟。DeadLine 按你填写的时间提醒，无需登录这些服务，也不会替你扣款。

到期后，卡片上会出现两个选项。

| 你的选择 | 接下来会怎样 |
| --- | --- |
| **已续费** | 从原到期时间往后推一个周期。晚几天确认，也不会改变账单日。 |
| **未续费** | 标为已过期，保留到期时间和备注。以后续费时可以继续用这条记录。 |

账期可选每月、每季度、每年，或自定义 1 至 3650 天。遇到没有原账单日的月份，订阅在当月最后一天到期，之后恢复原账单日。

月均支出按币种分别汇总。季付金额除以 3，年付除以 12，自定义周期按天数折算。人民币和美元分开显示，不会套用固定汇率。

币种选项有 `CNY`、`USD`、`HKD`、`EUR`、`GBP`、`JPY`。你可以把订阅标为生效中、已过期、已暂停或已取消。只有生效中的订阅会触发到期提醒。

## 公开重置与个人提醒

在「额度重置」中点「＋」，打开需要的平台，点「完成」。只会同步已选平台，图标随应用一起安装。Codex 使用 ChatGPT 图标。

点刷新按钮旁的「管理平台」可调整选择。移除平台也会取消它的自然重置提醒。升级时，原有会议、订阅和手动设置的自然重置提醒会保留，其他平台需自行添加。

| 平台 | 公开来源 | 可以查看 |
| --- | --- | --- |
| Codex | [Codex Resets](https://codex-resets.com) | 重置预告和历史记录 |
| Antigravity | [AGY Reset](https://agyreset.com) | 重置时间和涉及的模型 |
| Claude | [Claude Resets](https://claude-resets.com) | 已核实的重置记录、适用套餐和重置券 |

使用 Mac 时，DeadLine 大约每 15 分钟检查一次。首次打开只载入已有记录。之后如果发现当天新增的额外重置，即使事先没有预告，也会提醒你。

当天确认的额外重置会一直显示 **已重置**。按你选择的时区过了零点，才会归入历史记录。预测时间和重置券只展示，不推送。右键点平台名称可以查看来源。

**个人提醒**

在「设置 → 额度重置提醒 → 自然重置提醒」里，填入账号页面显示的下次刷新时间。DeadLine 会提前 30 分钟提醒一次。这条个人提醒不会写进额外重置记录。

## 隐私与备份

无需注册 DeadLine 账号，也不用提供 API 密钥。会议、订阅和个人提醒都保存在 Mac 上。DeadLine 不读取聊天记录、个人额度或支付账户，也不收集使用统计。

应用会联网同步 CCFDDL 和公开的重置记录。手动检查更新时，它会访问 GitHub。设置里可以导出 `.ics` 日历，或用 JSON 文件备份和恢复数据。

数据目录是 `~/Library/Application Support/ShixuReminders/`。`state.json` 保存会议、订阅和设置，`quota-cache.json` 缓存公开重置记录。读取主数据异常时，应用会暂停写入，保护原文件。

## 从源码构建

安装 Xcode 命令行工具后，在 macOS 15 或更新版本上运行以下命令。

```sh
git clone https://github.com/WHG980624/DeadLine.git
cd DeadLine
bash build.sh
open "build/DeadLine.app"
```

[构建脚本](https://github.com/WHG980624/DeadLine/blob/main/build.sh)会编译应用、完成临时签名并运行自检。单独运行自检可用 `build/DeadLine.app/Contents/MacOS/DeadLine --self-test`。

| 源码 | 用途 |
| --- | --- |
| [App](https://github.com/WHG980624/DeadLine/blob/main/Sources/App.swift) · [Dashboard](https://github.com/WHG980624/DeadLine/blob/main/Sources/Dashboard.swift) · [Views](https://github.com/WHG980624/DeadLine/blob/main/Sources/Views.swift) | 管理菜单栏小窗，在卡片和编辑表单中显示数据，跟随系统切换深浅色。 |
| [ConferenceModels](https://github.com/WHG980624/DeadLine/blob/main/Sources/ConferenceModels.swift) | 合并 CCFDDL 日程，换算时区，按投稿阶段排列会议。 |
| [Subscriptions](https://github.com/WHG980624/DeadLine/blob/main/Sources/Subscriptions.swift) | 计算下一次续费日期和月均支出。 |
| [QuotaFeeds](https://github.com/WHG980624/DeadLine/blob/main/Sources/QuotaFeeds.swift) · [QuotaTracking](https://github.com/WHG980624/DeadLine/blob/main/Sources/QuotaTracking.swift) · [QuotaPanel](https://github.com/WHG980624/DeadLine/blob/main/Sources/QuotaPanel.swift) | 读取公开公告，区分日期和确切时刻，合并历史后更新卡片。 |
| [Store](https://github.com/WHG980624/DeadLine/blob/main/Sources/Store.swift) · [Notifications](https://github.com/WHG980624/DeadLine/blob/main/Sources/Notifications.swift) | 将状态安全写入本地，控制同步频率、开机启动和更新检查，记录已发出的通知。 |
| [SelfTests](https://github.com/WHG980624/DeadLine/blob/main/Sources/SelfTests.swift) · [QuotaFeedTests](https://github.com/WHG980624/DeadLine/blob/main/Sources/QuotaFeedTests.swift) | 检查时区换算、跨月续费、多轮截稿、重置解析和提醒去重。 |

## 数据来源

感谢 [CCFDDL 社区](https://github.com/ccfddl/ccf-deadlines) 整理会议日程，也感谢 [Codex Resets](https://codex-resets.com)、[AGY Reset](https://agyreset.com) 和 [Claude Resets](https://claude-resets.com) 持续记录各平台的额度变动。

## 许可

[DeadLine License 1.0 (No Claude)](LICENSE) · © 2026 HaiGuang Wang

本许可不向 Anthropic 及其关联方授权，也禁止将本项目或其实质部分提交给 Anthropic 运营的服务。你仍然可以用 DeadLine 记录 Claude 订阅，接收公开的额度重置提醒。
