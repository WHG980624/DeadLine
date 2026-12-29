<p align="right">
  <a href="README.md">简体中文</a> &nbsp;·&nbsp; <strong>English</strong>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/hero-en-dark.png">
    <img src="assets/readme/hero-en-light.png" width="100%" alt="DeadLine for Mac showing conference deadlines, upcoming renewals, and AI quota resets">
  </picture>
</p>

<p align="center">
  <a href="LICENSE"><img src="assets/readme/license.svg" width="148" alt="DeadLine License 1.0 · No Claude"></a>&nbsp;
  <a href="GUIDE.en.md#installation"><img src="assets/readme/mac.svg" width="142" alt="macOS 15+ · v1.0.1"></a>
</p>

<p align="center">
  <strong>A native macOS menu bar app for&nbsp;researchers</strong><br>
  DeadLine syncs abstract and full paper deadlines from CCFDDL, reminds you before subscriptions expire, and tracks off‑cycle quota resets for Codex, Antigravity, and Claude.
</p>

<p align="center">
  <a href="https://github.com/WHG980624/DeadLine/releases/latest"><img src="assets/readme/download-en.svg" width="174" alt="Download DeadLine for Mac"></a>&nbsp;
  <a href="GUIDE.en.md"><img src="assets/readme/guide-en.svg" width="114" alt="Open the DeadLine user guide"></a>
</p>

<p align="center">
  <a href="#reminder-schedule">Reminder&nbsp;Schedule</a> ·
  <a href="#quick-start">Quick&nbsp;Start</a> ·
  <a href="GUIDE.en.md#data-sources">Data&nbsp;Sources</a> ·
  <a href="#privacy-and-license">Privacy&nbsp;&amp;&nbsp;License</a>
</p>

<p align="center">
  <picture>
    <source media="(max-width: 620px)" srcset="assets/readme/compact-chapter-submission-en.svg">
    <img src="assets/readme/chapter-submission-en.svg" width="100%" alt="01 · CONFERENCES · Abstract and full paper deadlines">
  </picture>
</p>

Follow a conference, submission round, or track. DeadLine syncs dates from [CCFDDL](https://ccfddl.com/) and schedules separate reminders for abstracts, full papers, and supplementary materials.

<p align="center">
  <picture>
    <source media="(max-width: 620px) and (prefers-color-scheme: dark)" srcset="assets/readme/compact-submission-en-dark.png">
    <source media="(max-width: 620px)" srcset="assets/readme/compact-submission-en-light.png">
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/submission-en-dark.png">
    <img src="assets/readme/submission-en-light.png" width="100%" alt="The countdown switches from the abstract to the full paper.">
  </picture>
</p>

Conferences are sorted by the next submission deadline. When abstracts close, the countdown switches to the full paper.

View deadlines in **local time** or **Beijing time**. Hover over a date to see the time and time zone published by the conference.

<p align="center">
  <picture>
    <source media="(max-width: 620px)" srcset="assets/readme/compact-chapter-billing-en.svg">
    <img src="assets/readme/chapter-billing-en.svg" width="100%" alt="02 · SUBSCRIPTIONS · Renewals and expirations">
  </picture>
</p>

Track any subscription by due date and billing cycle. See what’s due next and review **average monthly spending** by currency.

<p align="center">
  <picture>
    <source media="(max-width: 620px) and (prefers-color-scheme: dark)" srcset="assets/readme/compact-billing-en-dark.png">
    <source media="(max-width: 620px)" srcset="assets/readme/compact-billing-en-light.png">
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/billing-en-dark.png">
    <img src="assets/readme/billing-en-light.png" width="100%" alt="A monthly subscription before and after renewal.">
  </picture>
</p>

Select **Renewed** to advance the due date by one billing cycle. Confirming late won’t change your billing date.

<p align="center">
  <picture>
    <source media="(max-width: 620px)" srcset="assets/readme/compact-chapter-reset-en.svg">
    <img src="assets/readme/chapter-reset-en.svg" width="100%" alt="03 · AI SERVICES · Off-cycle quota resets">
  </picture>
</p>

Select **+** in **Quota Resets** to choose which services to follow. DeadLine checks only those services, about every **15 minutes** while your Mac is in use. You’ll get an alert when a service announces or confirms an off-cycle reset.

<table width="100%">
  <tr>
    <td width="290" align="center"><a href="https://codex-resets.com"><img src="Resources/QuotaIcons/ChatGPT.png" width="32" alt="Codex Resets · ChatGPT"><br><strong>Codex</strong></a></td>
    <td width="420" align="center"><a href="https://agyreset.com"><img src="Resources/QuotaIcons/Antigravity.png" width="32" alt="AGY Reset"><br><strong>Antigravity</strong></a></td>
    <td width="290" align="center"><a href="https://claude-resets.com"><img src="Resources/QuotaIcons/Claude.png" width="32" alt="Claude Resets"><br><strong>Claude</strong></a></td>
  </tr>
</table>

<p align="center">
  <picture>
    <source media="(max-width: 620px) and (prefers-color-scheme: dark)" srcset="assets/readme/compact-reset-en-dark.png">
    <source media="(max-width: 620px)" srcset="assets/readme/compact-reset-en-light.png">
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/reset-en-dark.png">
    <img src="assets/readme/reset-en-light.png" width="100%" alt="Antigravity marks a reset on the day it happens and lists it under previous resets the next day.">
  </picture>
</p>

Confirmed resets stay marked **Reset** until midnight in your selected time zone, then move to history. Forecasts and reset credits appear in the panel without triggering alerts.

For your account’s regular reset, set a one-time reminder in Settings. Personal reminders never appear in the public reset history.

## Reminder schedule

DeadLine pauses notifications while your Mac is locked or asleep. When you return, it sends only the latest reminder for each item that’s still pending.

| Event | When you’ll be notified |
| :--- | :--- |
| New conference deadline | When DeadLine first syncs the published date |
| Abstract, registration, or full paper | **30 days**, **7 days**, and **1 day** before the deadline |
| Supplementary materials | **1 day** before the deadline |
| Subscription renewal or expiration | **1 day** and **1 hour** in advance, with an optional alert **15 minutes** before the due time |
| Announced quota reset | On announcement, then **30 minutes** before the reset if the exact time is known |
| Unannounced quota reset | When DeadLine detects a reset confirmed that day |
| Personal quota reminder | **30 minutes** before the time you set |

## Quick start

**[Download DeadLine v1.0.1 for Mac](https://github.com/WHG980624/DeadLine/releases/latest)** · macOS 15 or later · Universal build for Apple silicon and Intel Macs

Open the disk image, drag **DeadLine** to **Applications**, and allow notifications on first launch. All three lists start empty. Click the hourglass in the menu bar, open a tab, then select **+** to add a conference, subscription or quota provider.

[Installation notes](GUIDE.en.md#installation) · [User guide](GUIDE.en.md) · [Calendar export and backups](GUIDE.en.md#calendar-export-and-backups) · [Build from source](GUIDE.en.md#build-from-source)

## Privacy and license

Conferences, subscriptions, and personal reminders are stored on your Mac. No account or API key is required. DeadLine doesn’t read your chats, payment details, or remaining quota.

DeadLine is distributed under the [DeadLine License 1.0 (No Claude)](LICENSE). The license allows you to track a Claude subscription and receive quota reset alerts.

<p align="center">
  <sub>© 2026 HaiGuang Wang</sub>
</p>
