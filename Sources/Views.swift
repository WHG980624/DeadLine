import SwiftUI
import AppKit

struct SubscriptionEditor: View {
  let store: ReminderStore
  let close: () -> Void
  @State var draft: Subscription
  @State var amount: String
  @State private var error = ""

  private var isExisting: Bool {
    store.data.subscriptions.contains(where: { $0.id == draft.id })
  }

  var body: some View {
    VStack(spacing: 0) {
      Form {
        Section {
          TextField("订阅名称", text: $draft.name, prompt: Text("例如 Codex"))
          TextField("金额", text: $amount, prompt: Text("0"))
            .monospacedDigit()
          Picker("币种", selection: $draft.currency) {
            ForEach(["CNY", "USD", "HKD", "EUR", "GBP", "JPY"], id: \.self) { Text($0).tag($0) }
            if !["CNY", "USD", "HKD", "EUR", "GBP", "JPY"].contains(draft.currency) {
              Text(draft.currency).tag(draft.currency)
            }
          }
        } header: {
          Text("基本信息")
        }

        Section {
          DatePicker(
            "到期日期",
            selection: $draft.nextRenewal,
            displayedComponents: .date
          )
          .environment(\.timeZone, TimeZone(identifier: draft.timeZone) ?? Shixu.beijing)

          Picker("续费周期", selection: $draft.cycle) {
            ForEach(RenewalCycle.allCases) { Text($0.title).tag($0) }
          }

          if draft.cycle == .custom {
            Stepper("自定义天数：每 \(draft.customDays) 天", value: $draft.customDays, in: 1...3650)
          }

          Picker("状态", selection: $draft.status) {
            Text("生效中").tag("active")
            Text("已过期").tag("expired")
            Text("已暂停").tag("paused")
            Text("已取消").tag("cancelled")
          }
        } header: {
          Text("周期与状态")
        } footer: {
          Text("到期前一天使用 Mac 时提醒，续费后按周期推进。")
            .font(.caption)
            .foregroundStyle(.secondary)
        }

        Section("备注") {
          TextField("备注", text: $draft.notes, prompt: Text("可选"), axis: .vertical)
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
          Button("删除", role: .destructive) {
            store.update { $0.subscriptions.removeAll { $0.id == draft.id } }
            close()
          }
          .foregroundStyle(Palette.danger)
        }

        Spacer()

        Button("取消", action: close)
          .keyboardShortcut(.cancelAction)

        Button("保存") {
          guard let value = Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")),
                value >= 0,
                !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          else {
            error = "请填写名称与有效金额"
            return
          }
          draft.amount = value
          draft.autoRenew = false
          draft.anchorDay = 0
          draft.anchorMonth = 0
          store.save(draft)
          if store.data.subscriptions.contains(draft) {
            close()
          } else {
            error = store.error ?? "保存失败"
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
  @State private var error = ""

  private var isExisting: Bool {
    store.data.catalog.conferences.contains(where: { $0.id == draft.id })
  }

  private var yearBinding: Binding<String> {
    Binding(
      get: { String(draft.year) },
      set: { raw in
        let digits = raw.filter(\.isNumber)
        if let parsed = Int(digits) {
          draft.year = parsed
        }
      }
    )
  }

  var body: some View {
    VStack(spacing: 0) {
      Form {
        Section("会议信息") {
          TextField("会议名称", text: $draft.name, prompt: Text("例如 CVPR"))
          TextField("年份", text: yearBinding, prompt: Text("2027"))
            .monospacedDigit()
          TextField("研究领域", text: $draft.field, prompt: Text("可选，例如计算机视觉"))
          TextField("官方页面", text: $draft.source, prompt: Text("https://（可选）"))
          TextField("会期与地点", text: $draft.meeting, prompt: Text("可选"))
        }

        Section {
          if draft.milestones.isEmpty {
            Text("暂无截止阶段")
              .font(.system(size: 12))
              .foregroundStyle(.secondary)
          } else {
            ForEach(Array(draft.milestones.enumerated()), id: \.element.id) { index, milestone in
              VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                  TextField(
                    "阶段名称",
                    text: Binding(
                      get: { index < draft.milestones.count ? draft.milestones[index].title : "" },
                      set: { val in
                        if let i = draft.milestones.firstIndex(where: { $0.id == milestone.id }) {
                          draft.milestones[i].title = val
                        }
                      }
                    ),
                    prompt: Text("例如全文截稿")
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
                  .help("删除该阶段")
                }

                DatePicker(
                  "北京时间",
                  selection: Binding(
                    get: {
                      draft.milestones.first(where: { $0.id == milestone.id })?.date ?? Date()
                    },
                    set: { d in
                      if let i = draft.milestones.firstIndex(where: { $0.id == milestone.id }) {
                        draft.milestones[i].due = ISO8601DateFormatter().string(from: d)
                        draft.milestones[i].original = "北京时间 UTC+8"
                      }
                    }
                  )
                )
                .environment(\.timeZone, Shixu.beijing)
              }
              .padding(.vertical, 2)
            }
          }

          Button {
            withAnimation {
              draft.milestones.append(
                .init(
                  id: UUID().uuidString,
                  title: "全文截稿",
                  due: ISO8601DateFormatter().string(from: Date().addingTimeInterval(86400)),
                  original: "北京时间 UTC+8"
                )
              )
            }
          } label: {
            Label("添加截止阶段", systemImage: "plus.circle")
          }
          .foregroundStyle(Palette.accent)
        } header: {
          Text("截止阶段（北京时间 UTC+8）")
        }

        Section("备注") {
          TextField("备注", text: $draft.note, prompt: Text("可选"), axis: .vertical)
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
          Button("删除", role: .destructive) {
            store.update { $0.catalog.conferences.removeAll { $0.id == draft.id } }
            close()
          }
          .foregroundStyle(Palette.danger)
        }

        Spacer()

        Button("取消", action: close)
          .keyboardShortcut(.cancelAction)

        Button("保存") {
          if store.save(draft, editing: original) {
            close()
          } else {
            error = store.error ?? "保存失败"
          }
        }
        .keyboardShortcut(.defaultAction)
        .buttonStyle(.borderedProminent)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
    }
    .frame(width: 450, height: 580)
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
      value.timeZone = "Asia/Shanghai"
      value.autoRenew = false
    }
    present(
      SubscriptionEditor(
        store: store,
        close: { [weak self] in self?.window?.close() },
        draft: value,
        amount: NSDecimalNumber(decimal: value.amount).stringValue
      ),
      title: item == nil ? "添加订阅" : "编辑订阅",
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
    present(
      ConferenceEditor(
        store: store,
        close: { [weak self] in self?.window?.close() },
        original: item,
        draft: value
      ),
      title: item == nil ? "添加会议" : "编辑会议",
      size: NSSize(width: 450, height: 580)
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
    panel.nameFieldStringValue = "DeadLine资料.json"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try JSONCodec.encoder.encode(store.data).write(to: url, options: .atomic)
    } catch {
      store.error = error.localizedDescription
    }
  }
}
