**简体中文** · [English](README.en.md)

<h1 align="center">DeadLine</h1>

<p align="center">
  <strong>会议截稿与订阅续费，留在 Mac 菜单栏手边。</strong><br>
  分阶段查看投稿倒计时、自动同步 CCFDDL 公开日程，<br>
  到期当天在卡片上确认续费——零依赖原生 Swift 应用。
</p>

<p align="center">
  <a href="https://github.com/WHG980624/DeadLine/releases/latest"><strong>下载 macOS 版</strong></a> ·
  <a href="#会议截稿追踪">会议截稿</a> ·
  <a href="#订阅与续费管理">订阅续费</a> ·
  <a href="#亮屏智能提醒">智能提醒</a> ·
  <a href="#下载与安装">安装说明</a> ·
  <a href="https://github.com/WHG980624/DeadLine/releases">Releases</a> ·
  <a href="LICENSE">MIT</a>
</p>

<p align="center">
  <img src="assets/readme/conferences.png" width="31%" alt="DeadLine 会议面板：展示 CVPR 全文截稿倒计时与 IJCAI、ICML 摘要阶段进度">
  &nbsp;
  <img src="assets/readme/catalog.png" width="31%" alt="DeadLine 会议目录面板：支持关键词搜索、CCF 等级与研究方向筛选以及一键关注">
  &nbsp;
  <img src="assets/readme/subscriptions.png" width="31%" alt="DeadLine 订阅面板：展示分币种月均支出与到期项目的续费确认条">
</p>

<p align="center">
  <sub>原生菜单栏界面预览（示例数据） · 需要 macOS 15+ · 支持简体中文 / English 切换</sub>
</p>

## 菜单栏里的两条时间线

学术截稿和周期订阅有着同样的痛点：平时不想总去翻日历和账单，但真到临期又不能漏掉。DeadLine 把这两类日期收进 macOS 右上角的一枚沙漏图标里，点开就能在「会议」与「订阅」之间切换。

| 视图 | 一眼看到什么 | 如何保持最新 |
| --- | --- | --- |
| **会议** | 摘要、全文与补充材料各阶段倒计时，按紧迫程度排序并支持**系统本地时区 / 北京时间（`UTC+8`）**展示，可直接在主列表快速检索。 | 内置 CCF-A 初始目录，自动从 [CCFDDL](https://ccfddl.com/) 同步更新，并支持多轮次 / Track 手动指定。 |
| **订阅** | 分币种月均支出汇总、账期进度条与精确到分（`HH:mm`）的到期倒计时。 | 按精确到期时刻提前提醒（**1 天 / 1 小时 / 15 分钟**可选），到期后弹出「已续费 / 未续费」确认条并保留原锚点日与时刻。 |

## 会议截稿追踪

学术投稿往往不止一个截止日期。DeadLine 按阶段拆开记录，始终把当前最先需要处理的节点摆在前面。

- **分阶段一目了然与列表快筛。** 展开会议卡片即可同时查看**摘要 / 注册**、**全文**与**补充材料**。已过阶段自动打勾，下一节点高亮标记；鼠标悬停在时间上可查看官网原始时区描述（例如 `2026.11.16 23:59 AoE`）。点击底栏放大镜按钮（或按 `⌘F`）即可按会议名称、领域或轮次即时过滤已关注列表并自动展开命中分组；右键卡片还可一键复制截稿时间、打开官网或静音。
- **自动时区换算。** 支持解析 `AoE`（`UTC-12`）、`PT`（含夏令时）、`UTC`/`GMT`、任意 `UTC±HH:MM` 偏移以及标准 IANA 时区，并可在设置中切换按**系统本地时区**或**北京时间（`UTC+8`）**显示。进度条随临近程度变色：14 天内转琥珀色，48 小时内转红色。
- **合理分组与自动归档。** 列表分为可折叠的**即将截止**、**待公布**与**已截止**三组，优先按最近的投稿节点排序。如果只公布了摘要日期且已截止、全文日期仍为 `TBD`，会议会留在「待公布」而不会误判消失；最终节点截止满 30 天后退出主列表，但仍保留在导出备份中。
- **菜单栏内直接筛选 CCFDDL 完整目录。** 首次启动预置主流 AI / CV / ML 顶会；点击右下角 **＋**（或进入**设置 → 筛选与管理会议**），即可在菜单栏小窗内直接浏览 **380+ 个 CCFDDL 会议**（覆盖全部 10 个计算机领域）。支持按简称/名称搜索、按 **CCF 等级（A / B / C）**与**研究方向**筛选，一键关注或取消关注；对于 CCFDDL 未收录的会议或期刊，点右上角**手动新建**即可自由录入（官网链接与研究领域均为选填）。

### 自动同步 CCFDDL

应用运行期间会在启动、Mac 唤醒及后台定时检查 [CCFDDL 公开会议数据](https://ccfddl.com/conference/initial.json)，并将完整目录缓存在本地以便随时快速检索。最近 24 小时内成功同步过则沿用本地记录，也可在设置里点击**立即同步 CCFDDL** 手动刷新并查看同步状态。

- **定向匹配。** 同步所有你已关注的会议简称（不区分大小写），已关注系列发布新一届未来截稿时也会自动加入列表。
- **多轮次 / Track 自由切换。** 对多轮次或多 Track 会议（如 OOPSLA、VLDB），默认自动匹配最近的未来轮次；在会议编辑页中可手动切换特定轮次/Track，后续同步 CCFDDL 时会持续保留你的选择。
- **智能且保守的合并。** `TBD` 不会覆盖已有日期，本地补充材料与备注始终保留，编辑窗口打开期间若后台更新了日期也会防止误覆盖。

## 订阅与续费管理

把常用的工具、云服务与会员放进轻量账本，清楚知道每个月花了多少、下一笔什么时候到期。

- **分币种折算月均支出。** 支持 `CNY`、`USD`、`HKD`、`EUR`、`GBP`、`JPY` 及自定义币种。顶部汇总卡片按币种分别折算月均开销（按季除以 3、按年除以 12、自定义天数按比例折算），不强行套用估算汇率混合相加。
- **精确到几点几分的真实日历周期推进。** 支持**每月**、**每季度**、**每年**与**自定义天数（1–3650 天）**，并可精确设置到期时分（`HH:mm`）。跨小月和闰年时同时保留锚点日与具体时刻：例如锚定每月 31 日 `14:35` 的订阅，二月落在 28 日 `14:35`，三月仍回到 31 日 `14:35`；闰年 2 月 29 日的年订阅次年顺延至 2 月 28 日同一时刻。
- **到期精确确认。** 账期进度条在到期前 7 天转琥珀色、前 24 小时转红色，48 小时内切换为小时/分钟倒计时；到达到期时刻后，卡片内直接出现续费确认条：

| 操作 | 本地账本变化 |
| --- | --- |
| **已续费** | 从本期记录的到期时刻往后推进一个周期（而非从点击时间重算），保留原锚点日与 `HH:mm`。 |
| **未续费** | 将状态标为「已过期」，保留原到期时间与备注；日后恢复使用时可在卡片内再次记录续费。 |

在编辑窗口中也可手动切换**生效中**、**已过期**、**已暂停**与**已取消**状态。所有操作仅维护本地记录，不绑定或触碰任何支付账户。

## 亮屏智能提醒

| 提醒事件 | 默认时机 | 说明 |
| --- | --- | --- |
| 首次同步到明确未来截稿日期 | 公布时通知一次 | 当待公布或新一届会议首次出现确定截稿时间时触发 |
| 论文全文截稿 | 提前 **30 / 7 / 1 天** | 可在设置中逐项开关 |
| 摘要 / 注册与补充材料 | 提前 **1 天** | 每个节点提醒一次 |
| 生效中的订阅 | 精确到期前 **1 天 / 1 小时**（可选 **15 分钟**） | 可在设置中逐项开关，通知展示具体几点几分 |

**只在你使用电脑时推送，不轰炸过期通知。** Mac 睡眠或锁屏期间暂缓推送；解锁恢复使用后，仅按当前真实剩余时间补发一条仍然有用的提醒——例如离全文截稿还剩 5 天才打开电脑，只会提醒「还有 5 天截稿」，不会把错过的 30 天和 7 天通知连弹出来。点击系统通知会直接打开对应分组。

## 为日常使用打磨的细节

- **中英双语界面与开机自启开关。** 默认跟随 macOS 系统语言（支持**跟随系统 / 简体中文 / English** 一键切换），并在设置页内置原生**开机自动启动**开关（`SMAppService`）。
- **安静驻留菜单栏。** 采用 macOS 附属应用模式（`LSUIElement`），菜单栏仅显示原生单色沙漏图标，不占程序坞空间；悬停图标即可看到最近一场会议倒计时与 24 小时内需要关注的条目数量。
- **原生深浅色毛玻璃质感。** 基于 SwiftUI 与 AppKit `.popover` 材质打造，搭配自适应草木绿主题色；弹窗高度随内容自动贴合，点击通知唤起的独立窗口也支持一键收回到菜单栏。
- **按需静音、直达官网与检查更新。** 卡片内可一键跳转会议官方 CFP 页面核对细则，右键快捷复制截稿时间或静音某场会议，并可在设置中手动检查 GitHub 新版本发布。
- **本地优先、日历导出与备份恢复。** 全部数据以可读 JSON 保存在 `~/Library/Application Support/ShixuReminders/state.json`，采用原子写入与严格格式校验；若文件异常会自动暂停写入以保护原始数据，随时可在设置中一键导出标准 **`.ics` 日历**，或**导出与导入 JSON 备份**。
- **零第三方依赖。** 纯 Swift 5 与系统框架构建；仅在读取 CCFDDL 公开日程或手动检查 GitHub Releases 更新时发起只读网络请求，无需账号与 API Key，无任何遥测上报。

## 下载与安装

当前版本：**[v1.2.0](https://github.com/WHG980624/DeadLine/releases/tag/v1.2.0)**，支持 **macOS 15（Sequoia）** 及以上系统的 **Apple Silicon（M 系列）** 与 **Intel** Mac。

| 平台 | 安装包 |
| --- | --- |
| macOS 15+（Apple Silicon & Intel 通用） | [前往 GitHub Releases 下载最新通用 DMG](https://github.com/WHG980624/DeadLine/releases/latest) |

[全部版本](https://github.com/WHG980624/DeadLine/releases)

1. 打开 DMG，将 **DeadLine.app** 拖入 **应用程序（Applications）**。
2. **首次打开放行**：由于开源版本采用本地临时签名、未经过 Apple 付费公证，首次打开时 macOS 可能会拦截提示“无法验证开发者”或“已损坏”。在终端执行一次下面命令即可正常打开（之后不再提示）：

```sh
xattr -dr com.apple.quarantine /Applications/DeadLine.app
```

*（也可以在弹窗点击完成后，前往 **系统设置 → 隐私与安全性**，滑到底部点击 **仍要打开**。）*

3. 启动后点击右上角菜单栏沙漏图标，按提示允许 macOS 通知，可在设置中直接开启**开机自动启动**，以及切换界面语言或显示时区。

<details>
<summary><strong>从源码构建与开发</strong></summary>

需要 **macOS 15+** 和 Xcode 命令行工具（如未安装可先运行 `xcode-select --install`）。本机编译的应用不带隔离标签，可直接打开：

```sh
git clone https://github.com/WHG980624/DeadLine.git
cd DeadLine
bash build.sh
open "build/DeadLine.app"
```

`build.sh` 会按本机架构调用系统框架编译生成 `build/DeadLine.app`，完成本地临时签名，并自动执行内置自检用例。

| 路径 | 职责 |
| --- | --- |
| [`Sources/App.swift`](Sources/App.swift) | 应用入口、`NSStatusItem` 弹窗生命周期与休眠/解锁监听 |
| [`Sources/Dashboard.swift`](Sources/Dashboard.swift) | 菜单栏面板界面、会议/订阅卡片、设置页与自适应配色系统 |
| [`Sources/Views.swift`](Sources/Views.swift) | 会议与订阅编辑表单、独立管理窗口与 JSON 导出面板 |
| [`Sources/ConferenceModels.swift`](Sources/ConferenceModels.swift) | 会议数据模型、阶段解析、时间线分组、时区换算与 CCFDDL 合并逻辑 |
| [`Sources/Subscriptions.swift`](Sources/Subscriptions.swift) | 订阅周期推进、月末/闰年锚点计算与分币种月均支出统计 |
| [`Sources/Notifications.swift`](Sources/Notifications.swift) | 亮屏提醒规划、去重账本与 `UserNotifications` 推送投递 |
| [`Sources/Store.swift`](Sources/Store.swift) | 状态仓库、原子 JSON 持久化、开机自启控制、版本检查与同步节流控制 |
| [`Sources/Localization.swift`](Sources/Localization.swift) | 简体中文 / English 本地化文案与本地 / 北京时间偏好逻辑 |
| [`Sources/SelfTests.swift`](Sources/SelfTests.swift) | 内置自检用例（覆盖时区换算、跨月续费、多轮次同步、双语通知与亮屏提醒去重） |
| [`Resources/conferences.json`](Resources/conferences.json) | 首次启动加载的内置 CCF-A 初始会议目录 |
| [`build.sh`](build.sh) | 零依赖 `swiftc` 编译打包、临时签名与自检脚本 |

构建完成后，可随时单独运行内置自检用例：

```sh
build/DeadLine.app/Contents/MacOS/DeadLine --self-test
```

用户数据保存在本机 `~/Library/Application Support/ShixuReminders/state.json`。

</details>

## 致谢

会议截稿日期同步基于开源项目 [CCFDDL（`ccfddl/ccf-deadlines`）](https://github.com/ccfddl/ccf-deadlines)（[ccfddl.com](https://ccfddl.com/)）的公开数据。感谢项目维护者与社区贡献者持续整理和维护学术会议日程。

## 许可证

[MIT](LICENSE) © 2026 HaiGuang Wang。欢迎使用、修改和贡献。
