import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct SubscriptionEditor: View {
  let store: ReminderStore
  let close: () -> Void
  let original: Subscription?
  @State var draft: Subscription
  @State var amount: String
  @State private var error = ""

  private var lang: AppLanguage { store.lang }
  private func t(_ zh: String, _ en: String) -> String { L10n.text(zh, en, lang: lang) }

  private var isExisting: Bool {
    store.data.subscriptions.contains(where: { $0.id == draft.id })
  }

  private var editorTimeZone: TimeZone {
    store.data.timeZone(for: draft)
  }

  private var editorTimeZoneLabel: String {
    if editorTimeZone.identifier == "Asia/Shanghai" {
      return lang.isChinese ? "北京时间" : "UTC+8"
    }
    return editorTimeZone.abbreviation() ?? editorTimeZone.identifier
  }

  var body: some View {
    VStack(spacing: 0) {
      Form {
        Section {
          TextField(t("订阅名称", "Name"), text: $draft.name, prompt: Text(t("例如 Codex", "e.g. iCloud+")))
          TextField(t("金额", "Amount"), text: $amount, prompt: Text("0"))
            .monospacedDigit()
          Picker(t("币种", "Currency"), selection: $draft.currency) {
            ForEach(["CNY", "USD", "HKD", "EUR", "GBP", "JPY"], id: \.self) { Text($0).tag($0) }
            if !["CNY", "USD", "HKD", "EUR", "GBP", "JPY"].contains(draft.currency) {
              Text(draft.currency).tag(draft.currency)
            }
          }
        } header: {
          Text(t("基本信息", "Details"))
        }

        Section {
          DatePicker(
            t("到期时间", "Due Time"),
            selection: $draft.nextRenewal,
            displayedComponents: [.date, .hourAndMinute]
          )
          .environment(\.timeZone, editorTimeZone)

          Picker(t("续费周期", "Billing Cycle"), selection: $draft.cycle) {
            ForEach(RenewalCycle.allCases) { Text($0.title(lang: lang)).tag($0) }
          }

          if draft.cycle == .custom {
            Stepper(
              lang.isChinese ? "自定义天数：每 \(draft.customDays) 天" : "Every \(draft.customDays) days",
              value: $draft.customDays,
              in: 1...3650
            )
          }

          Picker(t("状态", "Status"), selection: $draft.status) {
            ForEach(["active", "expired", "paused", "cancelled"], id: \.self) { st in
              Text(L10n.statusTitle(st, lang: lang)).tag(st)
            }
          }
        } header: {
          Text(t("周期与状态", "Schedule & Status"))
        } footer: {
          Text(
            t(
              "按\(editorTimeZoneLabel)精确到分设置，续费后将保留该时刻按周期推进。",
              "Set to the exact minute (\(editorTimeZoneLabel)); renewing advances one cycle at the same time of day."
            )
          )
            .font(.caption)
            .foregroundStyle(.secondary)
        }

        Section(t("备注", "Notes")) {
          TextField(t("备注", "Notes"), text: $draft.notes, prompt: Text(t("可选", "Optional")), axis: .vertical)
            .labelsHidden()
            .lineLimit(3...5)
        }
      }
      .formStyle(.grouped)
      .scrollContentBackground(.hidden)

      if !error.isEmpty {
        HStack(spacing: 6) {
          Image(systemName: "exclamationmark.triangle.fill")
            .foregroundStyle(Palette.warning)
          Text(error)
            .font(.system(size: 11.5))
          Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
      }

      Divider()

      HStack(spacing: 8) {
        if isExisting {
          Button(t("删除", "Delete"), role: .destructive) {
            store.update { $0.subscriptions.removeAll { $0.id == draft.id } }
            close()
          }
          .foregroundStyle(Palette.danger)
        }

        Spacer()

        Button(t("取消", "Cancel"), action: close)
          .keyboardShortcut(.cancelAction)

        Button(t("保存", "Save")) {
          let trimmedAmount = amount.trimmingCharacters(in: .whitespacesAndNewlines)
          guard let value = Decimal(string: trimmedAmount, locale: Locale(identifier: "en_US_POSIX")),
                value >= 0,
                !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          else {
            error = t("请填写名称与有效金额", "Enter a valid name and amount.")
            return
          }
          draft.amount = value
          draft.autoRenew = false
          if original == nil || draft.nextRenewal != original?.nextRenewal {
            draft.nextRenewal = Subscription.normalizedToMinute(draft.nextRenewal, in: editorTimeZone)
            draft.timeZone = editorTimeZone.identifier
            draft.anchorDay = 0
            draft.anchorMonth = 0
          }
          store.save(draft)
          if store.data.subscriptions.contains(draft) {
            close()
          } else {
            error = store.error ?? t("保存失败", "Failed to save.")
          }
        }
        .keyboardShortcut(.defaultAction)
        .buttonStyle(.borderedProminent)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
    }
    .frame(width: 400, height: 540)
    .background(Palette.panelBody)
    .tint(Palette.accent)
  }
}

struct ConferenceEditor: View {
  let store: ReminderStore
  let close: () -> Void
  let original: Shixu.Conference?
  @State var draft: Shixu.Conference
  @State private var yearText: String
  @State private var error = ""

  init(store: ReminderStore, close: @escaping () -> Void, original: Shixu.Conference?, draft: Shixu.Conference) {
    self.store = store
    self.close = close
    self.original = original
    _draft = State(initialValue: draft)
    _yearText = State(initialValue: String(draft.year))
  }

  private var lang: AppLanguage { store.lang }
  private func t(_ zh: String, _ en: String) -> String { L10n.text(zh, en, lang: lang) }

  private var isExisting: Bool {
    store.data.catalog.conferences.contains(where: { $0.id == draft.id })
  }

  private var trackOptions: [CCFDDL.TrackOption] {
    CCFDDL.trackOptions(for: draft.name, year: draft.year, in: store.ccfddlFeed)
  }

  private func trackOptionTitle(_ option: CCFDDL.TrackOption) -> String {
    let base = option.label.count > 42 ? String(option.label.prefix(40)) + "…" : option.label
    if let date = option.paperDate ?? option.abstractDate {
      let d = Shixu.dateText(date, "MM.dd", timeZone: store.displayTimeZone, locale: store.displayLocale)
      return "\(base) (\(d))"
    }
    return base
  }

  private var trackBinding: Binding<String> {
    Binding(
      get: { draft.track ?? "" },
      set: { raw in
        let selected: String? = raw.isEmpty ? nil : raw
        CCFDDL.applySelectedTrack(selected, from: store.ccfddlFeed, to: &draft, now: store.now)
      }
    )
  }

  private var tzTag: String {
    store.tzPref.footerLabel(in: lang)
  }

  var body: some View {
    VStack(spacing: 0) {
      Form {
        Section(t("会议信息", "Conference Info")) {
          TextField(t("会议名称", "Name"), text: $draft.name, prompt: Text(t("例如 CVPR", "e.g. CVPR")))
          TextField(t("年份", "Year"), text: $yearText, prompt: Text("2027"))
            .monospacedDigit()
            .onChange(of: yearText) { _, newValue in
              let digits = newValue.filter(\.isNumber)
              if digits != newValue { yearText = digits }
              if let parsed = Int(digits), (2020...2100).contains(parsed) {
                draft.year = parsed
              }
            }
          TextField(t("研究领域", "Domain"), text: $draft.field, prompt: Text(t("可选，例如计算机视觉", "Optional, e.g. Computer Vision")))
          TextField(t("官方页面", "Website"), text: $draft.source, prompt: Text(t("https://（可选）", "https:// (optional)")))
          TextField(t("会期与地点", "Location & Dates"), text: $draft.meeting, prompt: Text(t("可选", "Optional")))
          if !trackOptions.isEmpty {
            Picker(t("轮次 / 赛道", "Track / Round"), selection: trackBinding) {
              Text(t("自动（最近一轮）", "Auto (Next upcoming)")).tag("")
              ForEach(trackOptions) { option in
                Text(trackOptionTitle(option)).tag(option.id)
              }
            }
          }
        }

        Section {
          if draft.milestones.isEmpty {
            Text(t("暂无截止阶段", "No submission stages yet"))
              .font(.system(size: 12))
              .foregroundStyle(.secondary)
          } else {
            ForEach(Array(draft.milestones.enumerated()), id: \.element.id) { index, milestone in
              VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                  TextField(
                    t("阶段名称", "Stage Name"),
                    text: Binding(
                      get: { index < draft.milestones.count ? draft.milestones[index].title : "" },
                      set: { val in
                        if let i = draft.milestones.firstIndex(where: { $0.id == milestone.id }) {
                          draft.milestones[i].title = val
                        }
                      }
                    ),
                    prompt: Text(t("例如全文截稿", "e.g. Full Paper"))
                  )
                  Button(role: .destructive) {
                    withAnimation {
                      draft.milestones.removeAll { $0.id == milestone.id }
                    }
                  } label: {
                    Image(systemName: "minus.circle.fill")
                      .foregroundStyle(Palette.danger)
                  }
                  .buttonStyle(.plain)
                  .help(t("删除该阶段", "Remove stage"))
                }

                DatePicker(
                  tzTag,
                  selection: Binding(
                    get: {
                      draft.milestones.first(where: { $0.id == milestone.id })?.date ?? Date()
                    },
                    set: { d in
                      if let i = draft.milestones.firstIndex(where: { $0.id == milestone.id }) {
                        draft.milestones[i].due = ISO8601DateFormatter().string(from: d)
                        draft.milestones[i].original = "\(tzTag) · Custom"
                      }
                    }
                  )
                )
                .environment(\.timeZone, store.displayTimeZone)
              }
              .padding(.vertical, 2)
            }
          }

          Button {
            withAnimation {
              draft.milestones.append(
                .init(
                  id: UUID().uuidString,
                  title: t("全文截稿", "Full Paper"),
                  due: ISO8601DateFormatter().string(from: Date().addingTimeInterval(86400)),
                  original: "\(tzTag) · Custom"
                )
              )
            }
          } label: {
            Label(t("添加截止阶段", "Add Stage"), systemImage: "plus.circle")
          }
          .foregroundStyle(Palette.accent)
        } header: {
          Text(lang.isChinese ? "截止阶段（\(tzTag)）" : "Submission Stages (\(tzTag))")
        }

        Section(t("备注", "Notes")) {
          TextField(t("备注", "Notes"), text: $draft.note, prompt: Text(t("可选", "Optional")), axis: .vertical)
            .labelsHidden()
            .lineLimit(2...4)
        }
      }
      .formStyle(.grouped)
      .scrollContentBackground(.hidden)

      if !error.isEmpty {
        HStack(spacing: 6) {
          Image(systemName: "exclamationmark.triangle.fill")
            .foregroundStyle(Palette.warning)
          Text(error)
            .font(.system(size: 11.5))
          Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
      }

      Divider()

      HStack(spacing: 8) {
        if isExisting {
          Button(t("删除", "Delete"), role: .destructive) {
            store.update { $0.catalog.conferences.removeAll { $0.id == draft.id } }
            close()
          }
          .foregroundStyle(Palette.danger)
        }

        Spacer()

        Button(t("取消", "Cancel"), action: close)
          .keyboardShortcut(.cancelAction)

        Button(t("保存", "Save")) {
          draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
          draft.source = draft.source.trimmingCharacters(in: .whitespacesAndNewlines)
          guard !draft.name.isEmpty else {
            error = t("请填写会议名称", "Please enter a conference name.")
            return
          }
          guard let parsedYear = Int(yearText), (2020...2100).contains(parsedYear) else {
            error = t("年份需在 2020–2100 之间", "Year must be between 2020 and 2100.")
            return
          }
          draft.year = parsedYear
          if store.save(draft, editing: original) {
            close()
          } else {
            error = store.error ?? t("保存失败", "Failed to save.")
          }
        }
        .keyboardShortcut(.defaultAction)
        .buttonStyle(.borderedProminent)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
    }
    .frame(width: 450, height: 590)
    .background(Palette.panelBody)
    .tint(Palette.accent)
  }
}

@MainActor final class EditorPresenter {
  static let shared = EditorPresenter()
  var window: NSWindow?
  var managementWindow: NSWindow?
  var closePopover: (() -> Void)?
  var showPopover: (() -> Void)?
  var resizePopover: ((NSSize) -> Void)?

  func present<V: View>(_ content: V, title: String, size: NSSize) {
    closePopover?()
    window?.close()
    let w = NSWindow(
      contentRect: NSRect(origin: .zero, size: size),
      styleMask: [.titled, .closable],
      backing: .buffered,
      defer: false
    )
    w.title = title
    w.isReleasedWhenClosed = false
    w.backgroundColor = .windowBackgroundColor
    w.contentView = NSHostingView(rootView: content)
    w.center()
    w.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    window = w
  }

  func subscription(store: ReminderStore, item: Subscription?) {
    var value = item ?? Subscription()
    if item == nil {
      value.timeZone = store.displayTimeZone.identifier
      value.nextRenewal = Subscription.normalizedToMinute(Date(), in: store.displayTimeZone)
      value.autoRenew = false
    }
    let title = item == nil
      ? L10n.text("添加订阅", "Add Subscription", lang: store.lang)
      : L10n.text("编辑订阅", "Edit Subscription", lang: store.lang)
    present(
      SubscriptionEditor(
        store: store,
        close: { [weak self] in self?.window?.close() },
        original: item,
        draft: value,
        amount: NSDecimalNumber(decimal: value.amount).stringValue
      ),
      title: title,
      size: NSSize(width: 400, height: 540)
    )
  }

  func conference(store: ReminderStore, item: Shixu.Conference?, initialName: String = "") {
    let value = item ?? Shixu.Conference(
      id: "custom-" + UUID().uuidString,
      name: initialName,
      year: Calendar.current.component(.year, from: Date()),
      field: "",
      meeting: "",
      source: "",
      note: "",
      milestones: []
    )
    let title = item == nil
      ? L10n.text("添加会议", "Add Conference", lang: store.lang)
      : L10n.text("编辑会议", "Edit Conference", lang: store.lang)
    present(
      ConferenceEditor(
        store: store,
        close: { [weak self] in self?.window?.close() },
        original: item,
        draft: value
      ),
      title: title,
      size: NSSize(width: 450, height: 590)
    )
  }

  func management(store: ReminderStore) {
    closePopover?()
    if managementWindow == nil {
      let w = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 390, height: 520),
        styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
      )
      w.title = "DeadLine"
      w.titlebarAppearsTransparent = true
      w.titleVisibility = .hidden
      w.isMovableByWindowBackground = true
      w.isReleasedWhenClosed = false
      w.backgroundColor = .windowBackgroundColor
      let hosting = NSHostingView(rootView: RootView(store: store, compact: false))
      hosting.sizingOptions = []
      managementWindow = w
      w.contentView = hosting
      w.center()
    }
    managementWindow?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  func resizeManagement(height: CGFloat) {
    guard let window = managementWindow,
          abs((window.contentView?.frame.height ?? 0) - height) > 0.5
    else { return }
    let top = window.frame.maxY
    window.setContentSize(NSSize(width: 390, height: ceil(height)))
    window.setFrameTopLeftPoint(NSPoint(x: window.frame.minX, y: top))
  }

  func export(store: ReminderStore) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = store.lang.isChinese ? "DeadLine备份.json" : "DeadLine-Backup.json"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try JSONCodec.encoder.encode(store.data).write(to: url, options: .atomic)
    } catch {
      store.error = error.localizedDescription
    }
  }

  func importBackup(store: ReminderStore) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    panel.message = L10n.text(
      "选择之前导出的 DeadLine JSON 备份文件",
      "Select a previously exported DeadLine JSON backup file",
      lang: store.lang
    )
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let raw = try Data(contentsOf: url)
      let imported = try ReminderStore.decodeAndValidateBackup(from: raw)
      let alert = NSAlert()
      alert.alertStyle = .warning
      alert.messageText = L10n.text("确认导入备份？", "Import Backup?", lang: store.lang)
      alert.informativeText = L10n.text(
        "将使用该文件（包含 \(imported.catalog.conferences.count) 场会议、\(imported.subscriptions.count) 项订阅）覆盖当前本地数据。",
        "This will replace your current local data with \(imported.catalog.conferences.count) conferences and \(imported.subscriptions.count) subscriptions from this backup.",
        lang: store.lang
      )
      alert.addButton(withTitle: L10n.text("导入并覆盖", "Import & Replace", lang: store.lang))
      alert.addButton(withTitle: L10n.text("取消", "Cancel", lang: store.lang))
      if alert.runModal() == .alertFirstButtonReturn {
        _ = store.applyImportedBackup(imported)
      }
    } catch {
      let prefix = store.lang.isChinese ? "备份文件无效：" : "Invalid backup file: "
      store.error = prefix + error.localizedDescription
    }
  }

  func exportCalendar(store: ReminderStore) {
    let panel = NSSavePanel()
    if let icsType = UTType(filenameExtension: "ics") {
      panel.allowedContentTypes = [icsType]
    }
    panel.nameFieldStringValue = store.lang.isChinese ? "DeadLine截稿日历.ics" : "DeadLine-Conferences.ics"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let ics = Shixu.exportICS(
      store.data.deadlines,
      now: store.now,
      lang: store.lang,
      timeZone: store.displayTimeZone,
      tzLabel: store.tzPref.footerLabel(in: store.lang)
    )
    do {
      try Data(ics.utf8).write(to: url, options: .atomic)
    } catch {
      store.error = error.localizedDescription
    }
  }
}
