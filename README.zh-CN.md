[English](README.md) · **简体中文**

<h1 align="center">DeadLine</h1>

<p align="center">
  <strong>会议截稿与订阅续费，留在 Mac 菜单栏手边。</strong><br>
  分阶段查看投稿倒计时、自动同步 CCFDDL 公开日程，<br>
  到期当天在卡片上确认续费——零依赖原生 Swift 应用。
</p>

<p align="center">
  <a href="#快速开始"><strong>快速开始</strong></a> ·
  <a href="#会议截稿追踪">会议截稿</a> ·
  <a href="#订阅与续费管理">订阅续费</a> ·
  <a href="#亮屏智能提醒">智能提醒</a> ·
  <a href="#为日常使用打磨的细节">设计细节</a>
</p>

<p align="center">
  <img src="assets/readme/conferences.png" width="46%" alt="DeadLine 会议面板：展示 CVPR 全文截稿倒计时与 IJCAI、ICML 摘要阶段进度">
  &nbsp;&nbsp;
  <img src="assets/readme/subscriptions.png" width="46%" alt="DeadLine 订阅面板：展示分币种月均支出与到期项目的续费确认条">
</p>

<p align="center">
  <sub>原生菜单栏界面预览（示例数据） · 需要 macOS 15+</sub>
</p>

## 菜单栏里的两条时间线

学术截稿和周期订阅有着同样的痛点：平时不想总去翻日历和账单，但真到临期又不能漏掉。DeadLine 把这两类日期收进 macOS 右上角的一枚沙漏图标里，点开就能在「会议」与「订阅」之间切换。

| 视图 | 一眼看到什么 | 如何保持最新 |
| --- | --- | --- |
| **会议** | 摘要、全文与补充材料各阶段倒计时，按紧迫程度排序并统一换算为北京时间（`UTC+8`）。 | 内置 CCF-A 初始目录，并自动从 [CCFDDL](https://ccfddl.com/) 同步已确认的截稿更新。 |
| **订阅** | 分币种月均支出汇总、账期进度条与下次续费日期。 | 到期当天弹出「已续费 / 未续费」确认条，按周期推进并保留原本的扣费锚点日。 |

## 会议截稿追踪

学术投稿往往不止一个截止日期。DeadLine 按阶段拆开记录，始终把当前最先需要处理的节点摆在前面。

- **分阶段一目了然。** 展开会议卡片即可同时查看**摘要 / 注册**、**全文**与**补充材料**。已过阶段自动打勾，下一节点高亮标记；鼠标悬停在时间上可查看官网原始时区描述（例如 `2026.11.16 23:59 AoE`）。
- **自动时区换算。** 支持解析 `AoE`（`UTC-12`）、`PT`（含夏令时）、`UTC`/`GMT`、任意 `UTC±HH:MM` 偏移以及标准 IANA 时区，统一折算为北京时间（`UTC+8`）。进度条随临近程度变色：14 天内转琥珀色，48 小时内转红色。
- **合理分组与自动归档。** 列表分为可折叠的**即将截止**、**待公布**与**已截止**三组，优先按最近的投稿节点排序。如果只公布了摘要日期且已截止、全文日期仍为 `TBD`，会议会留在「待公布」而不会误判消失；最终节点截止满 30 天后退出主列表，但仍保留在导出备份中。
- **开箱即用的 CCF-A 初始目录。** 首次启动内置主流 AI / CV / ML 顶会（**CVPR**、**ICCV**、**ECCV**、**ICML**、**NeurIPS**、**ICLR**、**AAAI**、**IJCAI**，基于 2026 第七版 CCF-A 主会目录），随时可通过右下角 **＋** 添加或编辑自定义会议。

### 自动同步 CCFDDL

应用运行期间会在启动、Mac 唤醒及后台定时检查 [CCFDDL 公开会议数据](https://ccfddl.com/conference/initial.json)；最近 24 小时内成功同步过则沿用本地记录，也可在设置里点击**立即同步 CCFDDL** 手动刷新并查看同步状态。

- **定向匹配。** 仅同步本地已关注会议简称的更新（不区分大小写；跳过采用滚动周期的 `ACL`），已关注系列发布新一届明确未来截稿时也会自动加入列表。
- **保守合并。** `TBD` 不会覆盖已有日期，同一阶段存在多轮不同时间时不会擅自替你选择；本地补充材料与备注始终保留，且在编辑窗口打开期间若后台同步更新了日期，会阻止旧草稿误覆盖。

## 订阅与续费管理

把常用的工具、云服务与会员放进轻量账本，清楚知道每个月花了多少、下一笔什么时候到期。

- **分币种折算月均支出。** 支持 `CNY`、`USD`、`HKD`、`EUR`、`GBP`、`JPY` 及自定义币种。顶部汇总卡片按币种分别折算月均开销（按季除以 3、按年除以 12、自定义天数按比例折算），不强行套用估算汇率混合相加。
- **贴合真实日历的周期推进。** 支持**每月**、**每季度**、**每年**与**自定义天数（1–3650 天）**。跨小月和闰年时保留锚点日：例如锚定每月 31 日的订阅，二月落在 28 日，三月仍回到 31 日；闰年 2 月 29 日的年订阅次年顺延至 2 月 28 日。
- **到期手动确认。** 账期进度条在到期前 7 天转琥珀色、前 1 天转红色；到期当天，卡片内直接出现续费确认条：

| 操作 | 本地账本变化 |
| --- | --- |
| **已续费** | 从本期记录的到期日往后推进一个周期（而非从点击当天重算），保留原锚点日。 |
| **未续费** | 将状态标为「已过期」，保留原到期日与备注；日后恢复使用时可在卡片内再次记录续费。 |

在编辑窗口中也可手动切换**生效中**、**已过期**、**已暂停**与**已取消**状态。所有操作仅维护本地记录，不绑定或触碰任何支付账户。

## 亮屏智能提醒

| 提醒事件 | 默认时机 | 说明 |
| --- | --- | --- |
| 首次同步到明确未来截稿日期 | 公布时通知一次 | 当待公布或新一届会议首次出现确定截稿时间时触发 |
| 论文全文截稿 | 提前 **30 / 7 / 1 天** | 可在设置中逐项开关 |
| 摘要 / 注册与补充材料 | 提前 **1 天** | 每个节点提醒一次 |
| 生效中的订阅 | 到期前 **1 天**起 | 当前账期提醒一次，直至确认续费 |

**只在你使用电脑时推送，不轰炸过期通知。** Mac 睡眠或锁屏期间暂缓推送；解锁恢复使用后，仅按当前真实剩余时间补发一条仍然有用的提醒——例如离全文截稿还剩 5 天才打开电脑，只会提醒「还有 5 天截稿」，不会把错过的 30 天和 7 天通知连弹出来。点击系统通知会直接打开对应分组。

## 为日常使用打磨的细节

- **安静驻留菜单栏。** 采用 macOS 附属应用模式（`LSUIElement`），菜单栏仅显示原生单色沙漏图标，不占程序坞空间；悬停图标即可看到 24 小时内需要关注的条目数量。
- **原生深浅色毛玻璃质感。** 基于 SwiftUI 与 AppKit `.popover` 材质打造，搭配自适应草木绿主题色；弹窗高度随内容自动贴合，点击通知唤起的独立窗口也支持一键收回到菜单栏。
- **按需静音与直达官网。** 卡片内可一键跳转会议官方 CFP 页面核对细则，也可单独静音某场暂不投稿的会议，不影响其他会议或订阅提醒。
- **本地优先与安全存储。** 全部数据以可读 JSON 保存在 `~/Library/Application Support/ShixuReminders/state.json`，采用原子写入与严格格式校验；若文件异常会自动暂停写入以保护原始数据，随时可在设置中一键导出 JSON 备份。
- **零第三方依赖。** 纯 Swift 5 与系统框架构建；除读取 CCFDDL 公开日程外不发起其他网络请求，无需账号与 API Key，无任何遥测上报。

## 快速开始

需要 **macOS 15（Sequoia）** 或更高版本，以及 Xcode 命令行工具（`swiftc`）。如果尚未安装编译器，可先运行：

```sh
xcode-select --install
```

克隆仓库后在根目录编译、运行自检并启动：

```sh
git clone https://github.com/WHG980624/DeadLine.git
cd DeadLine
bash build.sh
open "build/DeadLine.app"
```

`build.sh` 会按本机架构调用系统框架编译生成 `build/DeadLine.app`，完成本地临时签名，并自动执行内置自检用例。

启动后点击菜单栏沙漏图标，按提示允许 macOS 通知（也可随时在设置中检查通知权限）。如需长期使用，可将 `build/DeadLine.app` 拖入「应用程序」，并按需添加到**系统设置 → 通用 → 登录项**。

<details>
<summary><strong>源码结构、命令行工具与开发</strong></summary>

### 目录与模块职责

| 路径 | 职责 |
| --- | --- |
| [`Sources/App.swift`](Sources/App.swift) | 应用入口、`NSStatusItem` 弹窗生命周期、休眠/解锁监听与命令行调试入口 |
| [`Sources/Dashboard.swift`](Sources/Dashboard.swift) | 菜单栏面板界面、会议/订阅卡片、设置页与自适应配色系统 |
| [`Sources/Views.swift`](Sources/Views.swift) | 会议与订阅编辑表单、独立管理窗口与 JSON 导出面板 |
| [`Sources/ConferenceModels.swift`](Sources/ConferenceModels.swift) | 会议数据模型、阶段解析、时间线分组、时区换算与 CCFDDL 合并逻辑 |
| [`Sources/Subscriptions.swift`](Sources/Subscriptions.swift) | 订阅周期推进、月末/闰年锚点计算与分币种月均支出统计 |
| [`Sources/Notifications.swift`](Sources/Notifications.swift) | 亮屏提醒规划、去重账本与 `UserNotifications` 推送投递 |
| [`Sources/Store.swift`](Sources/Store.swift) | 状态仓库、原子 JSON 持久化、数据校验与同步节流控制 |
| [`Sources/SelfTests.swift`](Sources/SelfTests.swift) | 内置自检用例（覆盖时区换算、跨月续费、CCFDDL 合并与亮屏提醒去重） |
| [`Resources/conferences.json`](Resources/conferences.json) | 首次启动加载的内置 CCF-A 初始会议目录 |
| [`build.sh`](build.sh) | 零依赖 `swiftc` 编译打包、临时签名与自检脚本 |

### 命令行工具与自检

```sh
# 运行内置自检用例
build/DeadLine.app/Contents/MacOS/DeadLine --self-test

# 以 JSON 查看通知权限与待发状态
build/DeadLine.app/Contents/MacOS/DeadLine --status

# 发送、检查或清理本地测试通知
build/DeadLine.app/Contents/MacOS/DeadLine --test-notification
build/DeadLine.app/Contents/MacOS/DeadLine --test-status
build/DeadLine.app/Contents/MacOS/DeadLine --test-clear

# 启动时直接打开独立窗口或菜单栏弹窗
build/DeadLine.app/Contents/MacOS/DeadLine --show
build/DeadLine.app/Contents/MacOS/DeadLine --show-popover
```

### 数据目录与旧版兼容

数据文件位于 `~/Library/Application Support/ShixuReminders/state.json`，沿用旧版「时序」目录路径以实现无感继承；如本机仍在运行旧版，请先退出后再启动 `DeadLine.app`，避免双进程同时写入。

</details>
