[简体中文](README.md) · **English**

<h1 align="center">DeadLine</h1>

<p align="center">
  <a href="LICENSE"><img src="assets/readme/license.svg" alt="DeadLine License 1.0 (No Claude)" height="28"></a>
</p>

<p align="center">
  <strong>Conference deadlines and subscription renewals, right in your Mac menu bar.</strong><br>
  Track every submission stage in local time, sync public CCFDDL dates automatically,<br>
  and confirm renewals once they're due. Lightweight native Swift app with zero dependencies.
</p>

<p align="center">
  <a href="https://github.com/WHG980624/DeadLine/releases/latest"><strong>Download for macOS</strong></a> ·
  <a href="#conference-deadlines">Conferences</a> ·
  <a href="#subscription-renewals">Subscriptions</a> ·
  <a href="#smart-reminders">Reminders</a> ·
  <a href="#download--install">Install</a> ·
  <a href="https://github.com/WHG980624/DeadLine/releases">Releases</a>
</p>

<p align="center">
  <img src="assets/readme/conferences.png" width="45%" alt="DeadLine Conferences panel showing real ISCA, OSDI, IJCAI, and ICML submission countdowns, three-tab bar, and search button">
  &nbsp;&nbsp;
  <img src="assets/readme/catalog.png" width="45%" alt="DeadLine inline CCFDDL conference directory with search, CCF A/B/C rank filters, domain chips, and one-click follow toggles">
</p>

<p align="center">
  <img src="assets/readme/subscriptions.png" width="45%" alt="DeadLine Subscriptions panel showing per-currency monthly spending, minute-precise due times, and due-time renewal confirmation">
  &nbsp;&nbsp;
  <img src="assets/readme/quota.png" width="45%" alt="DeadLine Quota Resets panel showing Codex and Antigravity reset status, last reset timestamps, and collapsible reset history">
</p>

<p align="center">
  <sub>Native menu bar UI preview (v1.3.0) · macOS 15+ · English &amp; Simplified Chinese interface</sub>
</p>

## Three timelines in one menu bar

You don't want to keep checking calendars, billing pages, and announcement trackers every day, yet paper deadlines, subscription renewals, and extra quota resets are easy to miss right before they hit. DeadLine puts all three behind a single hourglass icon in the macOS menu bar so you can switch between **Conferences**, **Subscriptions**, and **Quota Resets** in one click.

| View | What you see at a glance | How it stays current |
| --- | --- | --- |
| **Conferences** | Abstract, full-paper, and supplementary cutoffs sorted by urgency in your **Local** or **Beijing (`UTC+8`)** timezone, with quick inline list filtering. | Ships with a starter AI/CV/ML conference catalog and syncs confirmed updates from [CCFDDL](https://ccfddl.com/) automatically, including track/round selection. |
| **Subscriptions** | Per-currency monthly spend summary, cycle progress bars, and exact due-time (`HH:mm`) countdowns. | Reminds ahead of the exact due minute (**1d / 1h / 15m**), surfaces **Renewed / Not Renewed** once due, and preserves your billing anchor day and time. |
| **Quota Resets** | Next reset timing (confirmed time, approximate date/time, or not announced), last reset time, and a collapsible history list for Codex and Antigravity. | Checks [Codex Resets](https://codex-resets.com) and [AGY Reset](https://agyreset.com) on launch, on wake, and about every 15 minutes while in use; toggle alerts in Settings. |

## Conference deadlines

Academic submissions rarely boil down to a single date. DeadLine tracks each stage of a conference edition separately and highlights whichever cutoff comes next.

- **Stage-by-stage breakdown & original timezone preview.** Expand any conference card to compare **Abstract / Registration**, **Full Paper**, and **Supplementary Material** side by side. Passed stages check off automatically, the next cutoff stays highlighted, and hovering any timestamp shows the original official timezone string (such as `2026.11.16 23:59 AoE`).
- **Quick filter & context menu actions.** Click the magnifying glass button (or press `⌘F`) to filter tracked venues by name, domain, or track, with matching groups expanding automatically. Right-clicking any card lets you copy a formatted deadline, open its official CFP page, mute a single conference, edit details, or unfollow it.
- **Automatic timezone conversion.** Parses `AoE` (`UTC-12`), `PT` (DST-aware), `UTC`/`GMT`, arbitrary `UTC±HH:MM` offsets, and IANA timezones, displaying every countdown in either your **Mac's local timezone** or **Beijing Time (`UTC+8`)**. Urgency bars shift to amber within 14 days and red within 48 hours.
- **Smart grouping and lifecycle.** Collapsible **Upcoming**, **Pending**, and **Closed** groups sort upcoming venues by their next submission stage rather than the conference start date. If an abstract deadline passes while the full-paper date is still `TBD`, the conference stays in *Pending* instead of being archived as closed. Closed editions remain visible for 30 days after their final cutoff, then leave the main list while staying in exports.
- **Built-in CCFDDL catalog browser & custom entries.** First launch preloads common AI/CV/ML venues (CVPR, ICCV, ECCV, ICML, NeurIPS, ICLR, AAAI, IJCAI). Clicking **＋** (or **Settings → Browse & Manage Conferences**) opens an inline browser right inside the menu bar popover covering all **380+ CCFDDL conferences** across 10 CS domains. Search by abbreviation or name, filter by CCF rank (`A / B / C`) or research area, and follow or unfollow any venue in one click. For workshops and journals not listed in CCFDDL, click **Custom** to add them manually (website URL and domain are both optional).

### Automatic CCFDDL sync

DeadLine reads the public [CCFDDL conference feed](https://ccfddl.com/conference/initial.json) directly from the running Mac app on launch, on wake, and periodically in the background, caching the directory locally for fast offline browsing. After a successful sync it reuses cached dates for 24 hours, and you can trigger an immediate refresh or inspect sync status anytime in Settings.

- **Targeted matching.** Syncs every venue you follow (case-insensitive) and appends newer editions once a future cutoff is published.
- **Multi-track / multi-round support.** For multi-round or multi-track venues (such as OOPSLA or VLDB), DeadLine defaults to the next upcoming round automatically. You can pick a specific round or track inside the conference editor, and future CCFDDL syncs preserve that selection.
- **Conservative merging.** `TBD` entries never overwrite existing dates, and local notes or supplementary deadlines stay intact. If a background sync updates dates while the editor is open, saving notes or other fields will not overwrite the newly synced dates; if both sides changed deadlines, DeadLine asks you to reopen the editor before saving.

## Subscription renewals

Track recurring tools, cloud services, and memberships in a lightweight local ledger without turning your menu bar into a spreadsheet.

- **Per-currency monthly overview.** Supports `CNY`, `USD`, `HKD`, `EUR`, `GBP`, `JPY`, and custom currencies. The summary card calculates normalized monthly spending separately for each currency (dividing quarterly bills by 3, yearly bills by 12, and custom N-day cycles proportionally) without converting across currencies with guessed exchange rates.
- **Calendar-accurate cycles down to the minute.** Supports **Monthly**, **Quarterly**, **Yearly**, and **Custom (1–3650 days)** billing intervals with exact hour & minute (`HH:mm`) due times. Anchor days and times stay intact across short months and leap years: a monthly bill anchored to the 31st at `14:35` lands on Feb 28 `14:35` and returns to Mar 31 `14:35`; a yearly Feb 29 renewal rolls cleanly to Feb 28 at the same time.
- **Explicit due-time confirmation.** Cycle bars turn amber within 7 days and red within 24 hours, switching to an hour/minute countdown under 48 hours. Once the exact due time arrives, an inline confirmation banner appears right on the card:

| Choice | What happens to your local ledger |
| --- | --- |
| **Renewed** | Advances one full cycle from the recorded due time (not the moment you click) while preserving the anchor day and `HH:mm`. |
| **Not Renewed** | Marks the item `expired` while keeping its timestamp and notes so you can record a renewal later if you resume. |

You can also switch any subscription between **Active**, **Expired**, **Paused**, and **Cancelled** in the editor. Confirmation updates your local record only and never connects to external billing or payment accounts.

## Smart reminders

| Trigger | Default timing | Behavior |
| --- | --- | --- |
| First confirmed CCFDDL cutoff | Announced once | Fires when a pending or newly added edition gets its first concrete future date |
| Abstract / registration & full-paper deadline | **30 / 7 / 1 days** before | Each lead time can be toggled individually in Settings |
| Supplementary material | **1 day** before | Single reminder per stage |
| Active subscription | **1 day / 1 hour** before exact due time (optional **15 min**) | Each lead window can be toggled in Settings; shows exact `HH:mm` in the alert |
| Announced automatic quota reset | Once on announcement; again **30 min** before a confirmed time | Toggle in **Settings → Quota Reset Reminders**; estimates and credits are display-only |

**Awake-only delivery with smart catch-up.** DeadLine checks session state before posting notifications and waits while your Mac is asleep or locked. When you unlock after missing earlier thresholds (say, 5 days before a paper is due), you receive one accurate reminder (*5 days remaining*) rather than a burst of outdated 30-day and 7-day alerts. Clicking a notification opens the standalone management window straight to the matching **Conferences**, **Subscriptions**, or **Quota Resets** tab.

## Built for everyday macOS use

- **Quiet menu bar footprint.** Runs as an accessory app (`LSUIElement`) with a native monochrome hourglass icon and no Dock clutter. Hover the icon to see the nearest upcoming conference countdown and how many items need attention within 24 hours.
- **Native light and dark UI.** Built with SwiftUI and AppKit `.popover` materials, adapting automatically to system light/dark mode. The popover resizes to fit its content, and the standalone window opened from notifications can fold back into the menu bar in one click.
- **Bilingual UI, login toggle & update check.** Automatically follows macOS language preferences (**System**, **English**, or **简体中文**) and lets you switch anytime in Settings alongside a native **Launch at Login** switch (`SMAppService`) and manual GitHub Releases update checks.
- **Local-first storage & corruption guard.** Everything is stored locally in one human-readable JSON file (`~/Library/Application Support/ShixuReminders/state.json`, keeping the legacy folder name) using atomic writes and strict schema validation. If the file is ever corrupted, writes pause automatically so existing data is never overwritten.
- **Calendar export & backup restore.** Export deadlines as a standard **`.ics` calendar**, or **export and import JSON backups** right from Settings.
- **Zero third-party dependencies.** Pure Swift 5 and Apple system frameworks. Network access is limited to read-only requests for the public CCFDDL JSON feed, public quota reset trackers, and optional manual update checks via the GitHub Releases API, with no accounts, no API keys, no personal usage access, and no telemetry. Public quota records are cached separately in `quota-cache.json`.

## Download & install

Current version: **[v1.3.0](https://github.com/WHG980624/DeadLine/releases/tag/v1.3.0)**. Supports **macOS 15 (Sequoia)+** on both **Apple Silicon (M series)** and **Intel** Macs.

| Platform | Installer |
| --- | --- |
| macOS 15+ (Apple Silicon & Intel) | [Download Latest Universal DMG](https://github.com/WHG980624/DeadLine/releases/latest) |

[All Releases](https://github.com/WHG980624/DeadLine/releases)

1. Open the DMG and drag **DeadLine.app** into **Applications**.
2. **First launch:** Because this open-source build is ad-hoc signed rather than Apple Developer signed and notarized, macOS Gatekeeper may block the first open with an "unverified developer" or "damaged" warning. Clear the quarantine flag once in Terminal, then launch normally:

```sh
xattr -dr com.apple.quarantine /Applications/DeadLine.app
```

*(If macOS only reports an unverified developer, you can alternatively open **System Settings → Privacy & Security** after dismissing the dialog and click **Open Anyway**. If it says the app is damaged, run the Terminal command above.)*

3. Click the hourglass icon in the menu bar, allow macOS notifications when prompted, and configure **Launch at Login**, **Language**, or **Display Time Zone** inside **Settings**.

<details>
<summary><strong>Build from source &amp; development</strong></summary>

Requires **macOS 15+** and Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/WHG980624/DeadLine.git
cd DeadLine
bash build.sh
open "build/DeadLine.app"
```

`build.sh` compiles directly against system frameworks, ad-hoc signs `build/DeadLine.app`, and runs the built-in self-test suite automatically.

| Path | Responsibility |
| --- | --- |
| [`Sources/App.swift`](Sources/App.swift) | App entry point, `NSStatusItem` popover lifecycle, and wake/unlock observers |
| [`Sources/Dashboard.swift`](Sources/Dashboard.swift) | Menu bar popover UI, conference and subscription cards, Settings screen, adaptive palette |
| [`Sources/Views.swift`](Sources/Views.swift) | Conference and subscription editors, standalone management window, JSON export panel |
| [`Sources/ConferenceModels.swift`](Sources/ConferenceModels.swift) | Conference schema, stage resolution, timeline grouping, timezone parsing, CCFDDL merge |
| [`Sources/Subscriptions.swift`](Sources/Subscriptions.swift) | Billing cycle rollover, month-end/leap-year anchor math, per-currency monthly totals |
| [`Sources/Notifications.swift`](Sources/Notifications.swift) | Awake-only reminder planner, deduplication ledger, `UserNotifications` delivery |
| [`Sources/QuotaTracking.swift`](Sources/QuotaTracking.swift) / [`QuotaFeeds.swift`](Sources/QuotaFeeds.swift) / [`QuotaPanel.swift`](Sources/QuotaPanel.swift) | Public quota reset feeds, timing precision parser, history merging, and UI cards |
| [`Sources/Store.swift`](Sources/Store.swift) | Observable state store, atomic JSON persistence, login item control, update check, sync throttling |
| [`Sources/Localization.swift`](Sources/Localization.swift) | English &amp; Simplified Chinese localization tables and system/Beijing timezone preference |
| [`Sources/SelfTests.swift`](Sources/SelfTests.swift) | Built-in test suite covering timezones, billing cycles, multi-track sync, localization, and awake reminders |
| [`Resources/conferences.json`](Resources/conferences.json) | Starter AI/CV/ML conference catalog loaded on first launch |
| [`build.sh`](build.sh) | Zero-dependency `swiftc` build, `.app` packaging, ad-hoc signing, and self-test runner |

Run the built-in self-test suite anytime after building:

```sh
build/DeadLine.app/Contents/MacOS/DeadLine --self-test
```

</details>

## Acknowledgments

Conference deadline synchronization is powered by the open-source [CCFDDL (`ccfddl/ccf-deadlines`)](https://github.com/ccfddl/ccf-deadlines) project ([ccfddl.com](https://ccfddl.com/)). Thanks to its maintainers and contributors for keeping academic conference schedules accurate and openly accessible.

## License

[DeadLine License 1.0 (No Claude)](LICENSE) © 2026 HaiGuang Wang. Contributions welcome.
