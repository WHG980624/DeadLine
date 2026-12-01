**English** · [简体中文](README.zh-CN.md)

<h1 align="center">DeadLine</h1>

<p align="center">
  <strong>Conference deadlines and subscription renewals, right in your Mac menu bar.</strong><br>
  Track every submission stage in local time, sync public CCFDDL dates automatically,<br>
  and confirm renewals on the day they're due — all in a lightweight native Swift app.
</p>

<p align="center">
  <a href="https://github.com/WHG980624/DeadLine/releases/latest"><strong>Download for macOS</strong></a> ·
  <a href="#conference-deadlines">Conferences</a> ·
  <a href="#subscription-renewals">Subscriptions</a> ·
  <a href="#smart-reminders">Reminders</a> ·
  <a href="#download--install">Install</a> ·
  <a href="https://github.com/WHG980624/DeadLine/releases">Releases</a> ·
  <a href="LICENSE">MIT</a>
</p>

<p align="center">
  <img src="assets/readme/conferences.png" width="31%" alt="DeadLine Conferences panel showing upcoming CVPR, IJCAI, and ICML submission countdowns and progress bars">
  &nbsp;
  <img src="assets/readme/catalog.png" width="31%" alt="DeadLine inline CCFDDL conference directory with search, CCF A/B/C rank filters, domain chips, and one-click follow toggles">
  &nbsp;
  <img src="assets/readme/subscriptions.png" width="31%" alt="DeadLine Subscriptions panel showing per-currency monthly spending and due-date renewal confirmation">
</p>

<p align="center">
  <sub>Native menu bar UI preview (sample data) · macOS 15+ · Simplified Chinese interface</sub>
</p>

## Two timelines in one menu bar

Academic deadlines and recurring bills share the same failure mode: they stay easy to ignore until the day before they matter. DeadLine keeps both behind a single hourglass icon in the macOS menu bar so you can check what's due next in one click.

| View | What you see at a glance | How it stays current |
| --- | --- | --- |
| **Conferences** | Abstract, full-paper, and supplementary cutoffs sorted by urgency in Beijing time (`UTC+8`). | Ships with a CCF-A starter catalog and syncs confirmed updates from [CCFDDL](https://ccfddl.com/) automatically. |
| **Subscriptions** | Per-currency monthly spend summary, cycle progress bars, and upcoming bill dates. | Surfaces an inline **Renewed / Not Renewed** prompt on the due date and preserves your billing anchor day. |

## Conference deadlines

Academic submissions rarely boil down to a single date. DeadLine tracks each stage of a conference edition separately and highlights whichever cutoff comes next.

- **Stage-by-stage breakdown.** Expand any conference card to compare **Abstract / Registration**, **Full Paper**, and **Supplementary Material** side by side. Passed stages check off automatically, the next cutoff stays highlighted, and hovering any timestamp shows the original official timezone string (such as `2026.11.16 23:59 AoE`).
- **Automatic timezone conversion.** Parses `AoE` (`UTC-12`), `PT` (DST-aware), `UTC`/`GMT`, arbitrary `UTC±HH:MM` offsets, and IANA timezones, normalizing every countdown to Beijing time (`UTC+8`). Urgency bars shift from botanical green to amber within 14 days and red within 48 hours.
- **Smart grouping and lifecycle.** Collapsible **Upcoming**, **Pending**, and **Closed** groups sort upcoming venues by their next submission stage rather than the conference start date. If an abstract deadline passes while the full-paper date is still `TBD`, the conference stays in *Pending* instead of disappearing. Closed editions remain visible for 30 days after their final cutoff, then archive out of the main list while remaining in exports.
- **Built-in CCFDDL catalog browser.** First launch includes a starter AI/CV/ML catalog, and clicking **＋** (or **Settings → Filter & Manage Conferences**) opens an inline browser right inside the menu bar popover covering all **380+ CCFDDL conferences** across 10 CS domains. Search by abbreviation or name, filter by CCF rank (`A / B / C`) or research area, and follow/unfollow any venue in one click — or click **Manual New** for custom workshops and journals not listed in CCFDDL (website URL and domain field are both optional).

### Automatic CCFDDL sync

DeadLine reads the public [CCFDDL conference feed](https://ccfddl.com/conference/initial.json) directly from the running Mac app on launch, on wake, and periodically in the background (caching the directory locally for fast offline browsing). After a successful sync it reuses the cached dates for 24 hours; open Settings anytime to trigger an immediate refresh and inspect sync status.

- **Targeted matching.** Syncs every venue you follow (case-insensitive) and can append newer editions once a future cutoff is published.
- **Smart, conservative merging.** Automatically picks the next upcoming round for multi-round venues (preserving round notes in tooltips), ignores `TBD` entries, keeps local notes and supplementary deadlines intact, and guards against overwriting freshly synced dates while an editor is open.

## Subscription renewals

Track recurring tools, cloud services, and memberships without turning your menu bar into a spreadsheet.

- **Per-currency monthly overview.** Supports `CNY`, `USD`, `HKD`, `EUR`, `GBP`, `JPY`, and custom currencies. The summary card calculates normalized monthly spending separately for each currency — dividing quarterly bills by 3, yearly bills by 12, and custom N-day cycles proportionally — without guessing exchange rates.
- **Calendar-accurate cycles.** Supports **Monthly**, **Quarterly**, **Yearly**, and **Custom (1–3650 days)** billing intervals. Anchor days stay intact across short months and leap years: a monthly bill anchored to the 31st lands on Feb 28 and returns to Mar 31; a yearly Feb 29 renewal rolls cleanly to Feb 28.
- **Explicit due-date confirmation.** Cycle bars turn amber within 7 days and red within 1 day. On the due date, an inline confirmation banner appears right on the card:

| Choice | What happens to your local ledger |
| --- | --- |
| **Renewed** | Advances one full cycle from the recorded due date (not the day you click) while preserving the anchor day. |
| **Not Renewed** | Marks the item `expired` while keeping its date and notes so you can record a renewal later if you resume. |

You can also switch any subscription between **Active**, **Expired**, **Paused**, and **Cancelled** in the editor. Confirmation updates your local record only and never connects to external billing or payment accounts.

## Smart reminders

| Trigger | Default timing | Behavior |
| --- | --- | --- |
| First confirmed CCFDDL cutoff | Announced once | Fires when a pending or newly added edition gets its first concrete future date |
| Full-paper deadline | **30 / 7 / 1 days** before | Each lead time can be toggled individually in Settings |
| Abstract / registration & supplement | **1 day** before | Single reminder per stage |
| Active subscription | Starting **1 day** before due | Once per billing cycle until confirmed |

**Awake-only delivery with smart catch-up.** DeadLine checks session state before posting notifications and waits while your Mac is asleep or locked. When you unlock after missing earlier thresholds — say, 5 days before a paper is due — you receive one accurate reminder (*5 days remaining*) rather than a burst of outdated 30-day and 7-day alerts. Clicking a notification opens DeadLine straight to the matching tab.

## Built for everyday macOS use

- **Quiet menu bar footprint.** Runs as an accessory app (`LSUIElement`) with a native monochrome hourglass icon and no Dock clutter. Hover the icon to see how many items need attention within 24 hours.
- **Native light and dark surfaces.** Built with SwiftUI and AppKit `.popover` vibrancy in an adaptive botanical green palette. The popover resizes automatically to fit its content, and clicking a notification opens a movable standalone window you can fold back into the menu bar in one click.
- **Focused per-conference controls.** Jump straight to a venue's official CFP page from its card, or mute a single conference when skipping a cycle without silencing other deadlines or subscriptions.
- **Local-first and resilient storage.** Everything is stored locally in one human-readable JSON file (`~/Library/Application Support/ShixuReminders/state.json`) using atomic writes and strict schema validation. If a file is ever corrupted, writes pause automatically so your existing data is never overwritten. Export a JSON backup anytime from Settings.
- **Zero third-party dependencies.** Pure Swift 5 and Apple system frameworks. Network access is limited to fetching the public CCFDDL JSON feed — no accounts, no API keys, and no telemetry.

## Download & install

Current version: **[v1.0.0](https://github.com/WHG980624/DeadLine/releases/tag/v1.0.0)**. Supports **macOS 15 (Sequoia)+** on both **Apple Silicon (M series)** and **Intel** Macs.

| Platform | Installer |
| --- | --- |
| macOS 15+ (Apple Silicon & Intel) | [Download Universal DMG](https://github.com/WHG980624/DeadLine/releases/download/v1.0.0/DeadLine-1.0.0-macOS.dmg) |

[SHA256SUMS](https://github.com/WHG980624/DeadLine/releases/download/v1.0.0/SHA256SUMS) · [All Releases](https://github.com/WHG980624/DeadLine/releases)

1. Open the DMG and drag **DeadLine.app** into **Applications**.
2. **First launch:** Because this open-source build is ad-hoc signed rather than Apple notarized, macOS Gatekeeper may block the first open. Clear the quarantine flag once in Terminal, then launch normally:

```sh
xattr -dr com.apple.quarantine /Applications/DeadLine.app
```

*(Alternatively, after dismissing the alert, open **System Settings → Privacy & Security** and click **Open Anyway**.)*

3. Click the hourglass icon in the menu bar and allow macOS notifications when prompted. To start automatically on login, add **DeadLine** under **System Settings → General → Login Items**.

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
| [`Sources/Store.swift`](Sources/Store.swift) | Observable state store, atomic JSON persistence, schema validation, sync throttling |
| [`Sources/SelfTests.swift`](Sources/SelfTests.swift) | Built-in test suite covering timezones, billing cycles, CCFDDL merges, and awake reminders |
| [`Resources/conferences.json`](Resources/conferences.json) | Starter CCF-A conference catalog loaded on first launch |
| [`build.sh`](build.sh) | Zero-dependency `swiftc` build, `.app` packaging, ad-hoc signing, and self-test runner |

Run the built-in self-test suite anytime after building:

```sh
build/DeadLine.app/Contents/MacOS/DeadLine --self-test
```

User data is stored locally at `~/Library/Application Support/ShixuReminders/state.json`.

</details>

## Acknowledgments

Conference deadline synchronization is powered by the open-source [CCFDDL (`ccfddl/ccf-deadlines`)](https://github.com/ccfddl/ccf-deadlines) project ([ccfddl.com](https://ccfddl.com/)). Thanks to its maintainers and contributors for keeping academic conference schedules accurate and openly accessible.

## License

[MIT](LICENSE) © 2026 HaiGuang Wang. Contributions welcome.
