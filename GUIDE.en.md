[← DeadLine](README.en.md) · [简体中文](GUIDE.md)

# DeadLine User Guide

<p align="center">
  <a href="assets/readme/guide-demo-en-light.gif"><picture><source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: dark)" srcset="assets/readme/guide-poster-en-dark.png"><source media="(prefers-reduced-motion: reduce)" srcset="assets/readme/guide-poster-en-light.png"><source media="(prefers-color-scheme: dark)" srcset="assets/readme/guide-demo-en-dark.gif"><img src="assets/readme/guide-demo-en-light.gif" width="100%" alt="DeadLine in the Mac menu bar shows conference deadlines, a new review on OpenReview, a subscription renewal, and quota resets. An abstract deadline reminder appears above the draft."></picture></a>
</p>

## Installation

### Windows 11 x64

1. [Download DeadLine 1.0.2 for Windows](https://github.com/WHG980624/DeadLine/releases/download/v1.0.2/DeadLine-Windows-x64.zip), extract all files from the ZIP archive, and run `DeadLine.exe`. The download includes .NET. You’ll also need the [Microsoft Edge WebView2 Runtime](https://developer.microsoft.com/microsoft-edge/webview2/). The Windows interface is in Simplified Chinese.
2. Click the green DeadLine icon in the system tray to open the panel. If you don’t see it, click the arrow next to the clock. To close the panel, press Esc, click outside it, or click the icon again. Right-click the icon for settings or to quit.
3. To track a submission, open **投稿进度** (Papers), click **+**, and choose a platform. Follow the instructions on the platform’s website, then click **同步投稿** (Sync submissions). See the [Windows guide in Chinese](windows/README.md) for details.

### macOS 15 and later

1. [Download DeadLine 1.0.2 for Mac](https://github.com/WHG980624/DeadLine/releases/download/v1.0.2/DeadLine-1.0.2-macOS.dmg), open the DMG, and drag DeadLine to the Applications folder. You can also [build from source](#build-from-source).
2. Open DeadLine, allow notifications, and click the hourglass in the menu bar. All four tabs start empty. Click **+** in **Conferences**, **Subscriptions**, or **Resets** to add an item. In **Papers**, choose a submission platform.
3. Keep DeadLine running to receive reminders. To start it automatically when you sign in, turn on **Launch at Login** in Settings.

### Updating DeadLine

Open **Settings** and select **Check for Updates**. If a new version is available, select **Update and Restart** and confirm. DeadLine downloads the installer for your platform from GitHub Releases and verifies it before installation. DeadLine only checks for new versions when you ask.

If your version has no update button or only opens the release page, install the latest version from [GitHub Releases](https://github.com/WHG980624/DeadLine/releases/latest).

The rest of this guide covers the Mac app.

## Conference deadlines

In **Conferences**, click **+** and search for a conference by its acronym. You can also filter the [CCFDDL](https://ccfddl.com/) directory by research area or CCF rank. If a conference has multiple submission rounds or tracks, choose the one you plan to submit to. You can add conferences and journals manually if they aren’t listed.

Expand a conference to see the deadlines for the abstract, full paper, and supplementary materials. The next deadline appears first. Use `⌘F` to find a conference you already follow. Right-click its card to copy a deadline or open the call for papers.

### Dates and time zones

Choose your local time zone or Beijing time. Hover over any deadline to see the original time and time zone listed by the conference.

- **Calendar updates.** After a successful sync, DeadLine uses the saved calendar for 24 hours. To check for changes sooner, open Settings and click **Sync CCFDDL Now**.
- **Schedule changes.** When a deadline changes, DeadLine updates your reminders and keeps your notes, your chosen round or track, and any deadlines you added for supplementary materials. A `TBD` entry never replaces a confirmed date.
- **Pending dates.** If the abstract deadline passes before the conference announces the full paper deadline, the conference stays under **TBA**.
- **Past conferences.** A conference leaves the main list 30 days after its last deadline. It remains in your backup.

Always confirm the final submission deadline on the conference website.

## Submission tracking

Open **Papers** and choose a submission platform. To add another platform later, click **+**. For platforms marked **Beta**, click **Sync submissions** once your submission list or search results appear.

| Platform | How to sync |
| --- | --- |
| **OpenReview** | Sign in to track reviews, replies, and decisions. If the window stays open, click **Sync submissions**. |
| **IEEE Publishing Portal** | Sign in and open **My Manuscripts**. Click **Sync submissions** to track status changes, decisions, and revision requests. |
| **Elsevier** | On Elsevier’s website, enter the manuscript number and the corresponding author’s name in English. Open the search results. |
| **Microsoft CMT** | Open **My Conferences** or the **Author Console** for a specific conference. |
| **Springer Nature** | Go to **Your research → Submitted**. |
| **Taylor & Francis** | Open **Author Dashboard**. |
| **Wiley** | Open **My dashboard**. |

While DeadLine is running, it checks your submissions every 24 hours. Click **Sync now** to check sooner.

On Mac, if IEEE sign-in takes longer than usual or the network connection drops, DeadLine keeps your last synced submissions and shows when it will try again. If IEEE requests verification, click **Open site** to complete it. You’ll still need to sign in again if your session expires.

When IEEE accepts a paper, DeadLine sends a notification and moves the paper to **History**. If you still need to submit final files, the paper stays in the active list.

If you receive a rebuttal or revision deadline by email, expand the submission and click **Add deadline**. DeadLine reminds you 7 days, 1 day, and 1 hour before the deadline.

**Remove from bar** pauses checks and notifications for that platform. You stay signed in and keep your submission history. **Disconnect** clears the sign-in session, submission history, and custom deadlines for that platform on this Mac. Neither option changes your submissions on the platform’s website.

## Subscriptions and billing

In **Subscriptions**, click **+** and enter the name, price, currency, and billing cycle. Set the date and time the subscription renews or expires. DeadLine uses this information to schedule reminders. It never signs in to your accounts or processes payments.

When a subscription is due, choose one of the two options on its card.

| Option | What happens |
| --- | --- |
| **Renewed** | DeadLine calculates the next due date from the previous one. Confirming late won’t change your billing date. |
| **Not Renewed** | DeadLine marks the subscription as expired and keeps the due date and notes in case you resubscribe. |

### Billing cycles

Choose monthly, quarterly, or yearly billing, or set a custom cycle of 1 to 3,650 days. If a month is too short for your usual billing date, DeadLine uses the last day of that month without changing your regular billing schedule.

### Monthly spending

DeadLine calculates average monthly spending for active subscriptions. It divides quarterly charges by 3 and annual charges by 12. For custom plans, it uses the number of days in the billing cycle.

Totals are shown separately for `CNY`, `USD`, `HKD`, `EUR`, `GBP`, and `JPY`. DeadLine doesn’t convert between currencies.

Only active subscriptions trigger reminders. Changing a subscription’s status in DeadLine has no effect on your account with the provider.

## AI quota resets

In **Resets**, click **+**, choose the services you want to follow, and click **Done**. All icons are included with DeadLine. Codex uses the ChatGPT icon.

Click **+** again to change your selection. Removing a service also cancels any personal reminder you set for it.

While you’re using your Mac, DeadLine checks public reports of off-cycle quota resets about every 15 minutes. It checks only the services you follow. The first check loads past resets without sending notifications.

- **Announced resets.** DeadLine alerts you when it finds an announcement. If the provider gives an exact time, you’ll get another reminder 30 minutes before the reset.
- **Unannounced resets.** You’ll get an alert as soon as DeadLine finds a new report confirming a reset for that day.

| Service | Source | Coverage |
| --- | --- | --- |
| Codex | [Codex Resets](https://codex-resets.com) | Announcements and reset history |
| Antigravity | [AGY Reset](https://agyreset.com) | Reset times and affected models |
| Claude | [Claude Resets](https://claude-resets.com) | Confirmed resets, eligible plans, and reset credits |

Confirmed resets stay marked **Reset** until midnight in your selected time zone, then move to history. Estimates and reset credits appear in the panel but don’t trigger reminders. Right-click a service name to view the source.

### Personal reminders

For your account’s regular quota reset, go to **Settings → Quota Reset Reminders → Routine reset reminders**. Enter the next reset time shown in your account. DeadLine sends a single reminder 30 minutes beforehand. These reminders stay separate from the public reset history.

## Data and privacy

DeadLine stores your conferences, submission history, subscriptions, and personal reminders on your Mac. No DeadLine account or API key is required. The app doesn’t read your chats, payment details, or remaining quota.

DeadLine contacts CCFDDL for conference dates, the public trackers listed above for quota resets, and GitHub when you check for updates. DeadLine checks for submission updates only on platforms you’ve connected and kept in the **Papers** tab. It saves links to Elsevier search results in your Mac’s keychain.

### Calendar export and backups

In Settings, export an `.ics` file to add deadlines to your calendar. The JSON backup includes conferences, subscriptions, and reminder settings. Submission records and sign-in sessions are stored separately.

The app stores its files in `~/Library/Application Support/ShixuReminders/`. The file `state.json` contains your conferences, subscriptions, and settings. Public reset records are cached in `quota-cache.json`. If DeadLine can’t read `state.json`, it stops saving changes to avoid overwriting the file.

## Build from source

Install the Xcode Command Line Tools on macOS 15 or later, then run the following commands.

```sh
git clone https://github.com/WHG980624/DeadLine.git
cd DeadLine
bash build.sh
open "build/DeadLine.app"
```

The [build script](https://github.com/WHG980624/DeadLine/blob/main/build.sh) compiles the app, applies an ad hoc signature, and runs the self-tests. To repeat the tests, run `build/DeadLine.app/Contents/MacOS/DeadLine --self-test`.

| Source | Responsibility |
| --- | --- |
| [App](https://github.com/WHG980624/DeadLine/blob/main/Sources/App.swift) · [Dashboard](https://github.com/WHG980624/DeadLine/blob/main/Sources/Dashboard.swift) · [Views](https://github.com/WHG980624/DeadLine/blob/main/Sources/Views.swift) | Menu bar window, cards, forms, and system appearance |
| [ConferenceModels](https://github.com/WHG980624/DeadLine/blob/main/Sources/ConferenceModels.swift) | Conference dates, submission stages, and time zone conversion |
| [Subscriptions](https://github.com/WHG980624/DeadLine/blob/main/Sources/Subscriptions.swift) | Billing cycles and monthly spending |
| [QuotaFeeds](https://github.com/WHG980624/DeadLine/blob/main/Sources/QuotaFeeds.swift) · [QuotaTracking](https://github.com/WHG980624/DeadLine/blob/main/Sources/QuotaTracking.swift) · [QuotaPanel](https://github.com/WHG980624/DeadLine/blob/main/Sources/QuotaPanel.swift) | Public reset reports, time estimates, history, and display |
| [Store](https://github.com/WHG980624/DeadLine/blob/main/Sources/Store.swift) · [Notifications](https://github.com/WHG980624/DeadLine/blob/main/Sources/Notifications.swift) | Local storage, sync, login items, update checks, and reminder delivery |
| [SelfTests](https://github.com/WHG980624/DeadLine/blob/main/Sources/SelfTests.swift) · [QuotaFeedTests](https://github.com/WHG980624/DeadLine/blob/main/Sources/QuotaFeedTests.swift) | Tests for time zones, billing cycles, submission rounds, and reset notifications |

## Data sources

Thanks to the [CCFDDL community](https://github.com/ccfddl/ccf-deadlines) for maintaining the conference calendar and to [Codex Resets](https://codex-resets.com), [AGY Reset](https://agyreset.com), and [Claude Resets](https://claude-resets.com) for tracking public quota resets.

## License

[DeadLine License 1.0 (No Claude)](LICENSE) · © 2026 HaiGuang Wang

The license excludes Anthropic, its affiliates, and anyone acting on their behalf. It prohibits submitting the project or a substantial part of it to Anthropic-operated services. You can still use DeadLine to track Claude subscriptions and receive public reset alerts.
