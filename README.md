<p align="right">
  <strong>简体中文</strong> &nbsp;·&nbsp; <a href="README.en.md">English</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/hero-zh-dark.png">
    <img src="assets/readme/hero-zh-light.png" width="100%" alt="DeadLine · Mac 菜单栏中的会议、订阅和额度重置面板">
  </picture>
</p>

<p align="center">
  <a href="LICENSE"><img src="assets/readme/license.svg" width="148" alt="DeadLine License 1.0 · No Claude"></a>&nbsp;
  <a href="GUIDE.md#初次使用"><img src="assets/readme/mac.svg" width="142" alt="macOS 15+ · v1.0.0"></a>
</p>

<p align="center">
  <strong>给科研人的 Mac 菜单栏提醒工具</strong><br>
  会议截稿 &nbsp;·&nbsp; 投稿进度 &nbsp;·&nbsp; 订阅到期 &nbsp;·&nbsp; AI 额度重置
</p>

<p align="center">
  <sub>1.0.0 维护中，暂不提供安装包。</sub><br>
  <a href="GUIDE.md"><img src="assets/readme/guide-zh.svg" width="114" alt="阅读 DeadLine 使用指南"></a>
</p>

<p align="center">
  <picture>
    <source media="(max-width: 620px)" srcset="assets/readme/compact-chapter-submission-zh.svg">
    <img src="assets/readme/chapter-submission-zh.svg" width="100%" alt="01 · 学术会议 · 摘要与全文截稿提醒">
  </picture>
</p>

关注会议后，DeadLine 会按摘要和全文各自的截止时间提前提醒你。

<p align="center">
  <picture>
    <source media="(max-width: 620px) and (prefers-color-scheme: dark)" srcset="assets/readme/compact-submission-zh-dark.png">
    <source media="(max-width: 620px)" srcset="assets/readme/compact-submission-zh-light.png">
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/submission-zh-dark.png">
    <img src="assets/readme/submission-zh-light.png" width="100%" alt="会议卡片从摘要倒计时切换到全文倒计时。">
  </picture>
</p>

离截稿最近的会议排在最前面。摘要截止后，卡片自动切换到全文倒计时。

会议日程与 [CCFDDL](https://ccfddl.com/) 同步。你可以只关注特定的投稿轮次或 Track。截稿时间可按本地时间或北京时间显示，同时保留会议公布的原始时区。

**投稿后**，在[投稿进度](GUIDE.md#投稿进度)里连接 OpenReview 或 IEEE。DeadLine 每天检查一次，有新评审、讨论回复或审稿决定时会提醒你。邮件里收到的回复或返修期限，也可以直接补到稿件上。

<p align="center">
  <picture>
    <source media="(max-width: 620px)" srcset="assets/readme/compact-chapter-billing-zh.svg">
    <img src="assets/readme/chapter-billing-zh.svg" width="100%" alt="02 · 订阅管理 · 订阅到期提醒">
  </picture>
</p>

各类订阅都可以设置到期提醒。面板列出即将到期的订阅，并按币种汇总月均支出。

<p align="center">
  <picture>
    <source media="(max-width: 620px) and (prefers-color-scheme: dark)" srcset="assets/readme/compact-billing-zh-dark.png">
    <source media="(max-width: 620px)" srcset="assets/readme/compact-billing-zh-light.png">
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/billing-zh-dark.png">
    <img src="assets/readme/billing-zh-light.png" width="100%" alt="月付订阅到期与确认续费后的卡片对照。">
  </picture>
</p>

确认续费后，订阅按原账期顺延一个周期，账单日不受确认时间影响。

<p align="center">
  <picture>
    <source media="(max-width: 620px)" srcset="assets/readme/compact-chapter-reset-zh.svg">
    <img src="assets/readme/chapter-reset-zh.svg" width="100%" alt="03 · AI 服务 · 额外额度重置提醒">
  </picture>
</p>

在「额度重置」点「＋」选择平台。DeadLine 只检查已选平台的公开重置公告，使用 Mac 期间约每 15 分钟更新一次。

<table width="100%">
  <tr>
    <td width="290" align="center"><a href="https://codex-resets.com"><img src="Resources/QuotaIcons/ChatGPT.png" width="32" alt="Codex Resets · ChatGPT"><br><strong>Codex</strong></a></td>
    <td width="420" align="center"><a href="https://agyreset.com"><img src="Resources/QuotaIcons/Antigravity.png" width="32" alt="AGY Reset"><br><strong>Antigravity</strong></a></td>
    <td width="290" align="center"><a href="https://claude-resets.com"><img src="Resources/QuotaIcons/Claude.png" width="32" alt="Claude Resets"><br><strong>Claude</strong></a></td>
  </tr>
</table>

<p align="center">
  <picture>
    <source media="(max-width: 620px) and (prefers-color-scheme: dark)" srcset="assets/readme/compact-reset-zh-dark.png">
    <source media="(max-width: 620px)" srcset="assets/readme/compact-reset-zh-light.png">
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/reset-zh-dark.png">
    <img src="assets/readme/reset-zh-light.png" width="100%" alt="Antigravity 的额外重置当天显示已重置，次日移入上次重置。">
  </picture>
</p>

「已重置」状态保留到当天结束，次日再将这次重置归入历史记录。预测时间和重置券只在面板中显示，不发送通知。

个人账号的自然重置时间可单独设置。提醒只发一次，不计入额外重置记录。

## 提醒时间

Mac 锁屏或休眠时暂停通知。解锁后，同一事项只补发最近一条仍然有效的提醒。

| 事项 | 提醒时间 |
| :--- | :--- |
| 会议公布截稿日期 | 首次同步到该会议公布的截稿日期时 |
| 摘要、注册、全文 | 截止前 **30 天、7 天、1 天** |
| 补充材料 | 截止前 **1 天** |
| 投稿进度 | 同步时发现新评审、讨论回复、审稿决定或稿件状态变化 |
| 回复或返修 | 截止前 **7 天、1 天、1 小时** |
| 订阅到期 | 默认在到期前 **1 天** 和 **1 小时** 各提醒一次，可加选 **15 分钟** |
| 额外重置（有预告） | 收到预告时提醒。若已公布确切时间，重置前 **30 分钟** 再提醒一次 |
| 额外重置（无预告） | 当天检测到新确认的额外重置时 |
| 自然重置 | 按设定时间提前 **30 分钟** 提醒一次 |

## 开始使用

[从源码构建](GUIDE.md#从源码构建) · macOS 15 或更高版本 · 支持 Apple 芯片和 Intel 芯片

首次使用时，四个页面都没有预设内容。点击菜单栏的沙漏，在「会议」「订阅」或「额度重置」里点「＋」添加。打开「投稿进度」可直接选择平台。图中内容仅作演示。

[使用指南](GUIDE.md) · [导出日历与备份](GUIDE.md#隐私与备份)

## 隐私与许可

会议、投稿记录、订阅和个人提醒都保存在这台 Mac 上。仅在跟踪投稿时需要登录对应平台或在官网查稿。DeadLine 不读取个人用量、聊天记录或支付信息。

项目采用 [DeadLine License 1.0（No Claude）](LICENSE)。你仍可以记录 Claude 订阅，接收额度重置提醒。

<p align="center">
  <sub>© 2026 HaiGuang Wang</sub>
</p>
