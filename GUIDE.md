[← 返回 DeadLine](README.md) · [English](GUIDE.en.md)

# DeadLine 使用指南

<p align="center">
  <a href="assets/readme/guide-demo-zh-light.gif"><picture><source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: dark)" srcset="assets/readme/guide-poster-zh-dark.png"><source media="(prefers-reduced-motion: reduce)" srcset="assets/readme/guide-poster-zh-light.png"><source media="(prefers-color-scheme: dark)" srcset="assets/readme/guide-demo-zh-dark.gif"><img src="assets/readme/guide-demo-zh-light.gif" width="100%" alt="从 Mac 菜单栏打开 DeadLine，查看会议截稿时间、同步投稿进度、确认订阅续费、查看额度重置。写作时，截稿提醒会在右上角弹出。"></picture></a>
</p>

## 初次使用

### Windows 11 x64

1. [下载 Windows 版 1.0.2](https://github.com/WHG980624/DeadLine/releases/download/v1.0.2/DeadLine-Windows-x64.zip)，完整解压 ZIP，保留所有子文件夹。双击 `DeadLine.exe`。程序已包含 .NET，需使用 [Microsoft Edge WebView2 运行时](https://developer.microsoft.com/microsoft-edge/webview2/)。
2. 点击任务栏时钟旁的绿色图标展开小窗。图标可能位于「显示隐藏的图标」中。再次点击、点窗外或按 Esc 收起，右键打开设置或退出。
3. 在「投稿进度」点「＋」添加平台，在官网登录后点「同步投稿」。其他操作见 [Windows 版使用说明](windows/README.md)。

### macOS 15 及以上

1. [下载 Mac 版 1.0.2](https://github.com/WHG980624/DeadLine/releases/download/v1.0.2/DeadLine-1.0.2-macOS.dmg)，打开 DMG，将 DeadLine 拖入「应用程序」。也可[从源码构建](#从源码构建)。
2. 打开 DeadLine，允许发送通知。点击菜单栏的沙漏，首次使用时四个页面都没有预设内容。「会议」「订阅」和「额度重置」点「＋」添加，「投稿进度」直接选平台。
3. 提醒需要 DeadLine 在后台运行。如需开机自动启动，先将应用移到「应用程序」文件夹，再到设置里开启。

### 更新 DeadLine

在「设置」中点「检查更新」。有新版本时，点「更新并重启」并确认。DeadLine 会从 GitHub Releases 下载对应系统的安装包，校验后再安装。应用只在你点击时检查版本。

如果当前版本没有这个按钮，或只能打开发布页，请先从 [GitHub Releases](https://github.com/WHG980624/DeadLine/releases/latest) 手动安装新版。

以下章节以 Mac 版为例。

## 关注会议

在「会议」里点右下角的「＋」，搜索会议简称，选中要投的会议。展开卡片就能看到摘要、全文和补充材料各自的截止时间，离得最近的阶段排在最前面。

截稿时间可按本地时间或北京时间显示。将指针停在日期上，可查看会议公布的原始时间和时区。

会议日程来自 [CCFDDL](https://ccfddl.com/)。你可以按 CCF 等级和研究方向筛选，也可以手动添加目录里没有的会议或期刊。对于多轮投稿的会议，可以只关注指定的轮次或 Track。

- 正常情况下，成功同步后的 24 小时内会沿用本地日程。想马上核对，可以在设置里点「立即同步 CCFDDL」。
- 如果会议改期，提醒会按新日期重新计算。同步会保留你选定的轮次、手动补充的材料截止时间和备注。来源里的 `TBD` 不会覆盖已有日期。
- 如果摘要已经截止，全文日期还没公布，会议会留在「待公布」。最后一个阶段截止满 30 天后，会议移出主列表，备份里仍然保留。
- 按 `⌘F` 搜索已关注的会议。右键点卡片可以复制截止时间或打开征稿页面。临近截稿时，请以会议官网为准。

## 投稿进度

首次打开「投稿进度」时，直接选择平台。之后可以点「＋」添加其他平台。

- **OpenReview** 可查看评审、讨论回复和审稿决定。**IEEE Publishing Portal** 可查看稿件状态、审稿决定和返修要求。选好平台后，在打开的官网窗口登录。
- **Elsevier** 需要先在官网填写稿号和通讯作者英文姓名。看到查询结果后，点「同步投稿」保存这篇稿件。
- **Microsoft CMT、Springer Nature、Taylor & Francis 和 Wiley** 在作者页面同步稿件。部分平台在应用内仍标有「试用」。

DeadLine 运行时每隔 24 小时同步一次投稿进度。想随时查看，可以点「立即同步」。如果邮件里另有回复或返修期限，展开稿件，点「添加回复期限」。截止前 7 天、1 天和 1 小时会收到提醒。

在 Mac 上，如果 IEEE 登录跳转较慢或网络暂时中断，DeadLine 会保留上次的稿件记录，在面板显示下次重试时间。收到验证提示时，点「前往官网」完成验证。IEEE 会话过期后，仍需重新登录。

IEEE 稿件录用后会移到「历史记录」，录用通知照常发送。如果还要交终稿，稿件会留在进行中，方便你查看截止时间。

「从投稿栏移除」会暂停检查和提醒，保留登录状态和记录。「断开连接」会清除该平台在本机的登录会话、投稿记录和手动添加的期限。两种操作都不影响官网的稿件。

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

再次点「＋」可调整选择。移除平台也会取消它的自然重置提醒。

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

无需注册 DeadLine 账号，也不用提供 API 密钥。会议、投稿记录、订阅和个人提醒都保存在 Mac 上。DeadLine 不读取聊天记录、个人额度或支付账户。

应用会联网同步 CCFDDL 和公开的重置记录，手动检查更新时会访问 GitHub。投稿进度只检查你已连接且保留在投稿栏的平台。Elsevier 的查询结果链接保存在本机钥匙串里。

设置里可以导出 `.ics` 日历。JSON 备份包含会议、订阅和提醒设置，投稿记录与登录会话单独存放。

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
