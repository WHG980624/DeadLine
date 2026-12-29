[← DeadLine](README.en.md) · [简体中文](GUIDE.md)

# DeadLine User Guide

<p align="center">
  <picture>
    <source media="(max-width: 680px) and (prefers-color-scheme: dark)" srcset="assets/readme/compact-guide-map-en-dark.svg">
    <source media="(max-width: 680px)" srcset="assets/readme/compact-guide-map-en-light.svg">
    <source media="(prefers-color-scheme: dark)" srcset="assets/readme/guide-map-en-dark.svg">
    <img src="assets/readme/guide-map-en-light.svg" width="100%" alt="Alerts for abstracts and full papers arrive 30 days, 7 days, and 1 day before each deadline. Subscription reminders arrive 1 day and 1 hour in advance, with an optional 15-minute alert. Off-cycle resets trigger an alert on announcement and 30 minutes before a confirmed time.">
  </picture>
</p>

## Installation

### Windows 11 x64

1. [Download DeadLine 1.0.0 for Windows](https://github.com/WHG980624/DeadLine/releases/download/v1.0.0/DeadLine-Windows-x64.zip), extract the entire ZIP and run `DeadLine.exe`. The app includes .NET and requires [Microsoft Edge WebView2 Runtime](https://developer.microsoft.com/microsoft-edge/webview2/). The Windows interface is in Simplified Chinese.
2. Click the green icon by the clock to open the panel. Check hidden icons if needed. Click again, click outside the panel or press Esc to hide it. Right-click for settings or to quit.
3. In **投稿进度** (Papers), select **+**, choose a platform, sign in on its website and select **同步投稿** (Sync). See the [Windows guide in Chinese](windows/README.md) for details.

### macOS 15 and later

1. [Download DeadLine 1.0.0 for Mac](https://github.com/WHG980624/DeadLine/releases/download/v1.0.0/DeadLine-1.0.0-macOS.dmg), open the DMG and drag DeadLine into Applications. You can also [build from source](#build-from-source).
2. Allow notifications and click the hourglass in the menu bar. On a fresh install, all four tabs start empty. Click **+** to add a conference, subscription, or quota service. In **Papers**, choose a platform.
3. Keep DeadLine running to receive reminders. To enable **Launch at Login**, move the app to **Applications** first.

The following sections describe the Mac app.

## Conference deadlines

In **Conferences**, click **+** and search by conference acronym. Filter the [CCFDDL](https://ccfddl.com/) directory by research area or CCF rank. For conferences with multiple rounds or tracks, select the one you plan to submit to. You can add unlisted conferences and journals manually.

Expand a conference to see the deadlines for the abstract, full paper, and supplementary materials. The next deadline appears first. Use `⌘F` to find a conference you already follow. Right-click its card to copy a deadline or open the call for papers.

### Dates and time zones

Display deadlines in local time or Beijing time. Hover over a date to see the time and time zone published by the conference.

- **Calendar updates.** DeadLine keeps a local copy of the calendar for 24 hours after each successful sync. To refresh it sooner, open Settings and choose **Sync CCFDDL Now**.
- **Schedule changes.** DeadLine reschedules reminders when dates change. It keeps your notes, selected round or track, and any supplementary deadlines you added. Dates marked `TBD` never replace confirmed dates.
- **Pending dates.** If the abstract deadline has passed and the full paper deadline is still unknown, the conference stays under **TBA**.
- **Past conferences.** A conference leaves the main list 30 days after its last deadline. It remains in your backup.

Always confirm the final submission deadline on the conference website.

## Submission tracking

Open **Papers** and select a platform. Use **+** to add another one later.

- **OpenReview** tracks new reviews, replies, and decisions. **IEEE Publishing Portal** tracks manuscript status, decisions, and revision requests. Sign in on the platform’s website in the window that opens.
- **Microsoft CMT, Elsevier, Springer Nature, Taylor & Francis, and Wiley** are in beta. For Elsevier, enter the manuscript number and the corresponding author’s name on the publisher’s site, then select **Sync submissions** on the results page.

DeadLine checks for changes every 24 hours while running. Select **Sync now** to check sooner. If an email specifies a response or revision deadline, expand the paper and select **Add deadline**. Alerts are scheduled for 7 days, 1 day, and 1 hour before the deadline.

**Remove from bar** pauses checks and alerts, keeping your session and records. **Disconnect** clears the local session, records, and deadlines for that platform. Neither action changes your submissions on the website.

## Subscriptions and billing

In **Subscriptions**, enter the subscription name, price, and billing cycle. Set the due date and time to the minute. DeadLine uses those details to schedule reminders. It never signs in to the service or processes payments.

At the end of each billing cycle, the subscription card offers two options.

| Option | What changes |
| --- | --- |
| **Renewed** | Advances the due date by one cycle from the previous due date, even if you confirm late. |
| **Not Renewed** | Marks the subscription as expired and keeps the due date and notes in case you resubscribe. |

### Billing cycles

Choose a monthly, quarterly, or annual plan, or set a custom billing cycle of 1 to 3,650 days. If a month is too short for the usual billing date, DeadLine uses the last day of that month. The original billing date applies again as soon as it’s available.

### Monthly spending

DeadLine calculates average monthly spending for active subscriptions. It divides quarterly charges by 3 and annual charges by 12. For custom plans, it uses the number of days in the billing cycle.

Totals are shown separately for `CNY`, `USD`, `HKD`, `EUR`, `GBP`, and `JPY`. DeadLine doesn’t convert between currencies.

Only active subscriptions trigger reminders. Marking a subscription as paused, canceled, or expired changes only your local record.

## AI quota resets

In **Resets**, click **+**, select the services to follow and click **Done**. DeadLine only checks the services you select. All icons ship with the app, including the ChatGPT icon for Codex.

Click **+** again to change your selection. Removing a service also cancels its personal reset reminder.

While you use your Mac, DeadLine checks for off-cycle quota resets about every 15 minutes. The first check loads the existing history silently. After that, DeadLine alerts you when it detects a reset confirmed that day, even if the provider gave no advance notice.

| Service | Source | Coverage |
| --- | --- | --- |
| Codex | [Codex Resets](https://codex-resets.com) | Announcements and reset history |
| Antigravity | [AGY Reset](https://agyreset.com) | Reset times and affected models |
| Claude | [Claude Resets](https://claude-resets.com) | Confirmed resets, eligible plans, and reset credits |

Confirmed resets stay marked **Reset** until midnight in the selected time zone, then move to history. Estimates and reset credits appear in the panel without triggering alerts. Right-click a service name to check the source.

### Personal reminders

Open **Settings → Quota Reset Reminders → Routine reset reminders** and enter the next reset time shown in your account. DeadLine sends one reminder 30 minutes before that time. Personal reminders never appear in the public reset history.

## Data and privacy

DeadLine stores your conferences, submission history, subscriptions, and personal reminders on your Mac. No DeadLine account or API key is required. The app doesn’t read your chats, payment details, or remaining quota.

DeadLine contacts CCFDDL for conference dates, the public trackers listed above for quota resets, and GitHub when you check for updates. Submission tracking uses the platforms you connect. Elsevier result links are kept in your Mac’s Keychain.

### Calendar export and backups

In Settings, export an `.ics` file to add deadlines to your calendar. The JSON backup includes conferences, subscriptions, and reminder settings. Submission records and sign-in sessions are stored separately.

The app stores its files in `~/Library/Application Support/ShixuReminders/`. The file `state.json` contains your conferences, subscriptions, and settings. Public reset records are cached in `quota-cache.json`. If DeadLine can’t read `state.json`, it pauses writes to protect the existing file.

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
