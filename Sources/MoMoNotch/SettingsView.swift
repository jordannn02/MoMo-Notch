import AppKit
import SwiftUI

private enum SettingsPage: String, CaseIterable, Identifiable {
  case general, appearance, displays, behavior, permissions
  case nook, music, tray, clipboard, prompter, calendar, agents, terminal
  case files, about
  var id: String { rawValue }
  static let application: [Self] = [.general, .appearance, .displays, .behavior, .permissions]
  static let workspaces: [Self] = [.nook, .music, .tray, .clipboard, .prompter, .calendar, .agents, .terminal]
  static let additional: [Self] = [.files, .about]
  var title: String {
    switch self {
    case .general: return "一般"
    case .appearance: return "外觀"
    case .displays: return "顯示器"
    case .behavior: return "操作方式"
    case .permissions: return "權限與隱私"
    case .nook: return "Nook"
    case .music: return "音樂"
    case .tray: return "抽屜"
    case .clipboard: return "剪貼簿"
    case .prompter: return "提詞機"
    case .calendar: return "行事曆"
    case .agents: return "Agents"
    case .terminal: return "終端機"
    case .files: return "下載與轉檔"
    case .about: return "關於 MoMo Notch"
    }
  }
  var symbol: String {
    switch self {
    case .general: return "gearshape.fill"
    case .appearance: return "paintbrush.fill"
    case .displays: return "display"
    case .behavior: return "hand.point.up.left.fill"
    case .permissions: return "checkmark.shield.fill"
    case .nook: return "square.grid.2x2.fill"
    case .music: return "music.note"
    case .tray: return "tray.fill"
    case .clipboard: return "doc.on.clipboard.fill"
    case .prompter: return "text.quote"
    case .calendar: return "calendar"
    case .agents: return "sparkles"
    case .terminal: return "terminal.fill"
    case .files: return "arrow.down.circle.fill"
    case .about: return "info.circle.fill"
    }
  }
  var color: Color {
    switch self {
    case .general, .terminal, .about: return .gray
    case .appearance, .tray: return .purple
    case .displays, .files: return .blue
    case .behavior: return .orange
    case .permissions: return .green
    case .nook, .clipboard: return .cyan
    case .music: return .pink
    case .prompter, .calendar: return .red
    case .agents: return .purple
    }
  }
  var subtitle: String {
    switch self {
    case .general: return "設定登入啟動，查看快速鍵，或直接開啟 MoMo Notch。"
    case .appearance: return "調整瀏海背景、工作區大小，以及下方工具列。"
    case .displays: return "選擇顯示 MoMo Notch 的螢幕，並設定全螢幕時的顯示方式。"
    case .behavior: return "設定滑鼠展開、收合延遲與觸覺回饋。"
    case .permissions: return "管理相機、行事曆與音樂 App 的系統授權。"
    case .nook: return "選擇首頁顯示的小工具，快速查看常用資訊。"
    case .music: return "連接 Apple Music 或 Spotify，查看歌曲並控制播放。"
    case .tray: return "把檔案放進抽屜，方便稍後開啟、拖放或分享。"
    case .clipboard: return "保留複製過的文字、連結與圖片，並設定自動清除期限。"
    case .prompter: return "開啟稿件與提詞工具，並管理螢幕分享時的顯示。"
    case .calendar: return "在工作區查看每月行程與會議連結。"
    case .agents: return "查看這台 Mac 上的 Codex 工作進度與用量。"
    case .terminal: return "在工作區使用互動式終端機。"
    case .files: return "下載檔案與轉換圖片，並查看輸出位置。"
    case .about: return "將常用工具集中在螢幕上方。"
    }
  }
  var workspace: Workspace? {
    switch self {
    case .nook: return .nook
    case .music: return .music
    case .tray: return .tray
    case .clipboard: return .clipboard
    case .prompter: return .prompter
    case .calendar: return .calendar
    case .agents: return .agents
    case .terminal: return .terminal
    case .files: return .downloads
    default: return nil
    }
  }
  var keywords: String {
    switch self {
    case .general: return "啟動 登入 快捷鍵 快速鍵 open startup login shortcut"
    case .appearance: return "背景 半透明 玻璃 寬度 高度 工具列 dock glass size labels"
    case .displays: return "螢幕 全螢幕 display fullscreen"
    case .behavior: return "滑鼠 點擊 自動 動畫 速度 觸覺 hover animation haptics"
    case .permissions: return "相機 授權 隱私 camera privacy permissions"
    default: return workspace?.rawValue ?? ""
    }
  }
  func matches(_ search: String) -> Bool {
    search.isEmpty || "\(title) \(subtitle) \(keywords)".localizedStandardContains(search)
  }
}

private struct SettingsSymbol: View {
  let page: SettingsPage
  var size: CGFloat = 20
  var body: some View {
    Image(systemName: page.symbol)
      .font(.system(size: size * 0.57, weight: .semibold))
      .foregroundStyle(.white)
      .frame(width: size, height: size)
      .background(page.color.gradient, in: RoundedRectangle(cornerRadius: size * 0.24))
      .accessibilityHidden(true)
  }
}

private struct SettingsHelp: View {
  let text: String
  @State private var showing = false
  var body: some View {
    Button { showing.toggle() } label: {
      Image(systemName: "info.circle").font(.system(size: 11)).foregroundStyle(.tertiary)
    }.buttonStyle(.plain).help(text).accessibilityLabel(text)
      .popover(isPresented: $showing) {
        Text(text).font(.system(size: 12)).padding(14).frame(width: 270, alignment: .leading)
      }
  }
}

struct SettingsView: View {
  @EnvironmentObject private var settings: NotchSettings
  @ObservedObject private var clipboard = ClipboardService.shared
  @ObservedObject private var permissions = PermissionService.shared
  @ObservedObject private var login = LaunchAtLoginService.shared
  @State private var page: SettingsPage = .general
  @State private var search = ""
  @State private var back: [SettingsPage] = []
  @State private var forward: [SettingsPage] = []
  private var selection: Binding<SettingsPage?> {
    Binding(get: { page }, set: { if let value = $0 { navigate(value) } })
  }
  var body: some View {
    NavigationSplitView {
      List(selection: selection) {
        if search.isEmpty {
          HStack(spacing: 12) {
            if let icon = NSImage(named: NSImage.applicationIconName) {
              Image(nsImage: icon).resizable().scaledToFit().frame(width: 32, height: 32)
            }
            VStack(alignment: .leading, spacing: 2) {
              Text("MoMo Notch").font(.system(size: 13, weight: .semibold))
              Text("版本 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "開發版")")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            }
          }.padding(.vertical, 12).padding(.bottom, 14)
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
        sidebarSection(nil, pages: SettingsPage.application)
        sidebarSection("工作區", pages: SettingsPage.workspaces)
        sidebarSection("其他", pages: SettingsPage.additional)
      }
      .listStyle(.sidebar)
      .scrollContentBackground(.hidden)
      .background(Color(red: 0.145, green: 0.145, blue: 0.161))
      .searchable(text: $search, placement: .sidebar, prompt: "搜尋設定")
      .navigationSplitViewColumnWidth(min: 220, ideal: 230, max: 280)
    } detail: {
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          pageHeader
          content
        }
        .padding(.horizontal, 28).padding(.top, 20).padding(.bottom, 36)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .id(page)
      .background(Color(red: 0.125, green: 0.122, blue: 0.137))
      .navigationTitle(page == .general ? "MoMo Notch 設定" : page.title)
      .toolbar {
        ToolbarItemGroup(placement: .navigation) {
          ControlGroup {
            Button { navigateBack() } label: { Image(systemName: "chevron.left") }
              .disabled(back.isEmpty).help("上一頁").accessibilityLabel("上一頁")
            Button { navigateForward() } label: { Image(systemName: "chevron.right") }
              .disabled(forward.isEmpty).help("下一頁").accessibilityLabel("下一頁")
          }
        }
      }
    }
    .navigationSplitViewStyle(.balanced)
    .toolbarRole(.editor)
    .tint(.blue)
    .preferredColorScheme(.dark)
    .font(.system(size: 13))
    .onAppear { login.refresh(); permissions.refresh() }
    .onReceive(NotificationCenter.default.publisher(for: .clipboardSettingsRequested)) { _ in
      navigate(.clipboard)
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      login.refresh()
    }
    .alert("登入啟動設定", isPresented: Binding(
      get: { login.errorMessage != nil }, set: { if !$0 { login.errorMessage = nil } })
    ) {
      Button("好") { login.errorMessage = nil }
    } message: { Text(login.errorMessage ?? "") }
  }
  @ViewBuilder private func sidebarSection(_ title: String?, pages: [SettingsPage]) -> some View {
    let visible = pages.filter { $0.matches(search) }
    if !visible.isEmpty {
      Section {
        ForEach(visible) { item in
          HStack(spacing: 8) {
            SettingsSymbol(page: item)
            Text(item.title).font(.system(size: 13))
          }.padding(.vertical, 3).tag(item)
            .accessibilityIdentifier("settings.\(item.rawValue)")
        }
      } header: {
        if let title { Text(title).font(.system(size: 11, weight: .semibold)) }
      }
    }
  }
  private var pageHeader: some View {
    VStack(spacing: 9) {
      if page == .about, let icon = NSImage(named: NSImage.applicationIconName) {
        Image(nsImage: icon).resizable().scaledToFit().frame(width: 56, height: 56)
      } else {
        SettingsSymbol(page: page, size: 56)
      }
      Text(page.title).font(.system(size: 20, weight: .bold))
      Text(page.subtitle).font(.system(size: 13)).foregroundStyle(.secondary)
        .multilineTextAlignment(.center).frame(maxWidth: 500)
    }.frame(maxWidth: .infinity).padding(.bottom, 3)
  }
  @ViewBuilder private var content: some View {
    switch page {
    case .general: generalContent
    case .appearance: appearanceContent
    case .displays: displaysContent
    case .behavior: behaviorContent
    case .permissions: permissionsContent
    case .nook: nookContent
    case .clipboard: clipboardContent
    case .files: filesContent
    case .about: aboutContent
    default: workspaceContent
    }
  }
  private var generalContent: some View {
    VStack(spacing: 24) {
      settingsGroup("啟動") {
        settingsRow("登入時啟動", detail: login.detail) {
          Toggle("登入時啟動", isOn: Binding(get: { login.enabled }, set: { login.setEnabled($0) }))
            .labelsHidden().toggleStyle(.switch).disabled(login.updating)
            .accessibilityIdentifier("settings.launchAtLogin")
        }
        if login.status == .requiresApproval {
          rowDivider
          settingsRow("允許登入啟動") {
            Button("開啟系統設定") { login.openSystemSettings() }
          }
        }
      }
      settingsGroup("工具") {
        settingsRow("開啟 MoMo Notch") { Button("開啟") { open(.nook) } }
        rowDivider
        settingsRow("設定系統授權", detail: "相機、行事曆與音樂 App 的控制權限。") {
          Button("查看") { navigate(.permissions) }
        }
      }
      settingsGroup("快速鍵") {
        settingsRow("展開或收合瀏海") { shortcut("⌃⌥Space") }
        rowDivider
        settingsRow("返回上一個工作區") { shortcut("⌘[") }
        rowDivider
        settingsRow("返回；Nook 首頁則收合") { shortcut("Esc") }
      }
      settingsGroup("應用程式") {
        settingsRow("關於 MoMo Notch") { Button("查看") { navigate(.about) } }
        rowDivider
        settingsRow("結束 MoMo Notch") { Button("結束") { NSApp.terminate(nil) } }
      }
    }
  }
  private var appearanceContent: some View {
    VStack(spacing: 24) {
      settingsGroup("瀏海樣式") {
        VStack(alignment: .leading, spacing: 24) {
          HStack(spacing: 12) {
            SettingsStylePreview(glass: true, selected: settings.glass) { settings.glass = true }
            SettingsStylePreview(glass: false, selected: !settings.glass) { settings.glass = false }
          }
          VStack(alignment: .leading, spacing: 8) {
            HStack {
              Text("動畫速度").fontWeight(.semibold)
              Spacer()
              Picker("動畫速度", selection: $settings.animationSpeed) {
                Text("標準").tag(0); Text("較慢").tag(1); Text("最慢").tag(2)
              }.labelsHidden().pickerStyle(.segmented).frame(width: 220)
            }
            Text("選擇速度後，瀏海會展開與收合，讓你查看動畫。").font(.system(size: 11)).foregroundStyle(.secondary)
          }
          .onChange(of: settings.animationSpeed) { _, _ in AppDelegate.shared?.previewNotchAnimation() }
          VStack(alignment: .leading, spacing: 10) {
            Text("工具列樣式").fontWeight(.semibold)
            HStack(spacing: 12) {
              SettingsDockPreview(labels: true, selected: settings.showDockLabels) { settings.showDockLabels = true }
              SettingsDockPreview(labels: false, selected: !settings.showDockLabels) { settings.showDockLabels = false }
            }
          }
        }.padding(.vertical, 12)
      }
      settingsGroup("其他工作區大小", footer: "Nook 會依小工具配置自動調整大小。其他工作區會依螢幕可用空間調整。") {
        HStack(spacing: 24) {
          sizeSlider("寬度", value: $settings.width, range: 500...1100)
          sizeSlider("高度", value: $settings.height, range: 280...450)
        }.padding(.vertical, 12)
      }
      settingsGroup("工具列顯示的工作區", footer: "Nook 固定顯示。隱藏的工作區仍可從選單開啟。") {
        ForEach(Array(Workspace.allCases.enumerated()), id: \.element.id) { index, workspace in
          if index > 0 { rowDivider }
          settingsRow(workspace.title) {
            Toggle(workspace.title, isOn: workspaceVisibility(workspace))
              .labelsHidden().toggleStyle(.switch).disabled(workspace == .nook)
          }
        }
      }
    }
  }
  private var displaysContent: some View {
    settingsGroup("顯示器") {
      settingsRow("在所有顯示器顯示", detail: "關閉後，優先顯示在有實體瀏海的螢幕。") {
        Toggle("在所有顯示器顯示", isOn: $settings.allDisplays).labelsHidden().toggleStyle(.switch)
      }
      rowDivider
      settingsRow("進入全螢幕時隱藏") {
        Toggle("進入全螢幕時隱藏", isOn: $settings.hideInFullscreen).labelsHidden().toggleStyle(.switch)
      }
    }
  }
  private var behaviorContent: some View {
    VStack(spacing: 24) {
      settingsGroup("瀏海操作") {
        settingsRow("滑鼠移入時自動展開", detail: "關閉後，點一下瀏海或使用快速鍵才會展開。") {
          Toggle("滑鼠移入時自動展開", isOn: $settings.hoverOpen).labelsHidden().toggleStyle(.switch)
        }
        rowDivider
        settingsRow("開啟時提供觸覺回饋") {
          Toggle("開啟時提供觸覺回饋", isOn: $settings.haptics).labelsHidden().toggleStyle(.switch)
        }
      }
      settingsGroup("收合", footer: "以滑鼠自動展開後，移出會依這個延遲設定收合。") {
        settingsRow("移出後收合") {
          HStack(spacing: 10) {
            Slider(value: $settings.closeDelay, in: 0.2...3, step: 0.1).frame(width: 160)
            Text(String(format: "%.1f 秒", settings.closeDelay)).monospacedDigit().frame(width: 48, alignment: .trailing)
          }
        }
      }
    }
  }
  private var permissionStates: [String] {
    [permissions.camera, permissions.calendar]
      + (permissions.hasMusic ? [permissions.music] : [])
      + (permissions.hasSpotify ? [permissions.spotify] : [])
  }
  private var permissionsContent: some View {
    VStack(spacing: 24) {
      HStack(spacing: 16) {
        Image(systemName: "lock.shield.fill").font(.system(size: 28, weight: .semibold))
          .frame(width: 52, height: 52).background(.green.gradient, in: RoundedRectangle(cornerRadius: 14))
        VStack(alignment: .leading, spacing: 5) {
          Text("依功能管理系統授權").font(.system(size: 17, weight: .semibold))
          Text("選擇需要的功能，再決定要允許哪些存取。")
            .font(.system(size: 12)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
        VStack(alignment: .trailing, spacing: 7) {
          Text("已允許 \(permissionStates.filter { $0 == "已允許" }.count)／\(permissionStates.count) 項")
            .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
          ProgressView(value: Double(permissionStates.filter { $0 == "已允許" }.count), total: Double(permissionStates.count))
            .frame(width: 120).tint(.green)
        }
        Button { permissions.refresh() } label: { Image(systemName: "arrow.clockwise") }
          .buttonStyle(.borderless).help("重新檢查授權").accessibilityLabel("重新檢查授權")
      }.padding(18)
        .background(LinearGradient(colors: [.green.opacity(0.10), .white.opacity(0.025)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.08), lineWidth: 1))
      settingsGroup("系統授權") {
        settingsRow("要求所有必要授權", detail: "依序要求相機、行事曆及已安裝音樂 App 的控制權限。") {
          Button(permissions.requesting ? "等待授權…" : "要求授權") { permissions.requestAll() }
            .disabled(permissions.requesting).buttonStyle(.borderedProminent)
            .accessibilityIdentifier("permissions.requestAll")
        }
        if permissions.requesting {
          rowDivider
          settingsRow("正在要求：\(permissions.currentRequest)") { ProgressView().controlSize(.small) }
        }
      }
      settingsGroup("功能存取") {
        permissionFeature("行事曆", symbol: "calendar", color: .red, detail: "顯示每月行程與會議連結。", status: permissions.calendar, category: "Calendars", request: permissions.requestCalendar)
        rowDivider
        permissionFeature("相機", symbol: "camera.fill", color: .gray, detail: "供鏡子工具顯示相機預覽。", status: permissions.camera, category: "Camera", request: permissions.requestCamera)
        if permissions.hasMusic {
          rowDivider
          permissionFeature("Apple Music", symbol: "music.note", color: .pink, detail: "查看目前歌曲並控制播放。", status: permissions.music, category: "Automation", request: permissions.requestMusic)
        }
        if permissions.hasSpotify {
          rowDivider
          permissionFeature("Spotify", symbol: "play.fill", color: .green, detail: "查看目前歌曲並控制播放。", status: permissions.spotify, category: "Automation", request: permissions.requestSpotify)
        }
      }
      settingsGroup("螢幕分享") {
        settingsRow("分享時隱藏提詞機") {
          Toggle("分享時隱藏提詞機", isOn: $settings.screenSharingPrivate).labelsHidden().toggleStyle(.switch)
        }
      }
    }.onAppear { permissions.refresh() }
  }
  private var nookContent: some View {
    VStack(spacing: 24) {
      settingsGroup("首頁小工具") {
        settingsRow("音樂") { Toggle("音樂", isOn: $settings.showMedia).labelsHidden().toggleStyle(.switch) }
        rowDivider
        settingsRow("系統狀態") { Toggle("系統狀態", isOn: $settings.showPulse).labelsHidden().toggleStyle(.switch) }
        rowDivider
        settingsRow("File Tray") { Toggle("File Tray", isOn: $settings.showTray).labelsHidden().toggleStyle(.switch) }
        rowDivider
        settingsRow("計時器") { Toggle("計時器", isOn: $settings.showTimer).labelsHidden().toggleStyle(.switch) }
        rowDivider
        settingsRow("剪貼簿") { Toggle("剪貼簿", isOn: $settings.showClipboard).labelsHidden().toggleStyle(.switch) }
        rowDivider
        settingsRow("待辦事項") { Toggle("待辦事項", isOn: $settings.showTodos).labelsHidden().toggleStyle(.switch) }
      }
      workspaceGroup(.nook)
    }
  }
  private var clipboardContent: some View {
    VStack(spacing: 24) {
      settingsGroup("剪貼簿記錄", footer: "文字、連結與圖片保存在這台 Mac。暫停記錄後仍能查看歷程，到期項目仍會自動清除。") {
        settingsRow("記錄最近複製的內容") {
          Toggle("記錄最近複製的內容", isOn: Binding(get: { clipboard.isEnabled }, set: { $0 ? clipboard.start() : clipboard.stop() }))
            .labelsHidden().toggleStyle(.switch)
        }
      }
      settingsGroup("歷程保留", footer: "從最後一次收錄起計算。釘選項目不受保留期限影響；全部歷程仍受 100 筆、文字 10 MiB、圖片 40 MiB 的容量限制。關閉 App 時，到期項目會在下次啟動或開啟歷程時清除。") {
        settingsRow("保留時間") { ClipboardRetentionPicker().frame(width: 190) }
      }
      workspaceGroup(.clipboard)
    }
  }
  @ViewBuilder private var workspaceContent: some View {
    if let workspace = page.workspace {
      VStack(spacing: 24) {
        workspaceGroup(workspace)
        if page == .music {
          settingsGroup("連接音樂") {
            settingsRow("Apple Music 與 Spotify", detail: "連接已授權、正在執行的音樂 App。") {
              Button("連接") { MediaService.shared.connect() }
            }
            rowDivider
            settingsRow("自動化權限") { Button("查看") { navigate(.permissions) } }
          }
        } else if page == .calendar {
          settingsGroup("行事曆存取") {
            permissionRow("行事曆", detail: "查看每月行程與會議連結。", status: permissions.calendar, category: "Calendars", request: permissions.requestCalendar)
          }
        } else if page == .prompter {
          settingsGroup("螢幕分享") {
            settingsRow("分享時隱藏提詞機") {
              Toggle("分享時隱藏提詞機", isOn: $settings.screenSharingPrivate).labelsHidden().toggleStyle(.switch)
            }
          }
        }
      }
    }
  }
  private var filesContent: some View {
    VStack(spacing: 24) {
      workspaceGroup(.downloads)
      settingsGroup("輸出位置") {
        settingsRow("下載項目／MoMo Notch", detail: "完成的下載與轉檔檔案會放在這裡。") {
          Button("打開資料夾") { openOutputFolder() }
        }
      }
    }
  }
  private var aboutContent: some View {
    settingsGroup("MoMo Notch") {
      settingsRow("版本") {
        Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "開發版")
          .foregroundStyle(.secondary)
      }
      rowDivider
      settingsRow("開啟首頁") { Button("開啟") { open(.nook) } }
    }
  }
  private func workspaceGroup(_ workspace: Workspace) -> some View {
    settingsGroup("工作區") {
      settingsRow("開啟\(workspace.title)") { Button("開啟") { open(workspace) } }
      if workspace != .nook {
        rowDivider
        settingsRow("顯示在下方工具列") {
          Toggle("顯示在下方工具列", isOn: workspaceVisibility(workspace)).labelsHidden().toggleStyle(.switch)
        }
      }
    }
  }
  private func workspaceVisibility(_ workspace: Workspace) -> Binding<Bool> {
    Binding(get: { settings.visibleWorkspaces.contains(workspace) }, set: { settings.setWorkspaceVisible(workspace, visible: $0) })
  }
  private func permissionRow(_ title: String, detail: String, status: String, category: String, available: Bool = true, request: @escaping () -> Void) -> some View {
    settingsRow(title, detail: detail) {
      Text(status).foregroundStyle(status == "已允許" ? Color.green : Color.secondary)
      if status == "已拒絕" || status == "受限制" {
        Button("系統設定") { permissions.openPrivacy(category) }
      } else {
        Button(status == "已允許" ? "系統設定" : "要求授權") {
          if status == "已允許" { permissions.openPrivacy(category) } else { request() }
        }.disabled(permissions.requesting || !available)
      }
    }
  }
  private func permissionFeature(_ title: String, symbol: String, color: Color, detail: String, status: String, category: String, request: @escaping () -> Void) -> some View {
    HStack(spacing: 14) {
      Image(systemName: symbol).font(.system(size: 19, weight: .semibold))
        .frame(width: 34, height: 34).background(color.gradient, in: RoundedRectangle(cornerRadius: 9))
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 8) {
          Text(title).font(.system(size: 14, weight: .semibold))
          Text(status).font(.system(size: 10, weight: .semibold))
            .foregroundStyle(status == "已允許" ? Color.green : .secondary)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(.white.opacity(0.04), in: Capsule())
        }
        Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
      }.frame(maxWidth: .infinity, alignment: .leading)
      Button(status == "已允許" || status == "已拒絕" || status == "受限制" ? "系統設定" : "要求授權") {
        if status == "已允許" || status == "已拒絕" || status == "受限制" { permissions.openPrivacy(category) }
        else { request() }
      }.buttonStyle(.bordered).buttonBorderShape(.capsule).tint(.blue).disabled(permissions.requesting)
    }.frame(minHeight: 58)
  }
  private func sizeSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        Text(title).fontWeight(.semibold)
        Spacer()
        Text("\(Int(value.wrappedValue)) pt").monospacedDigit().foregroundStyle(.secondary)
      }
      Slider(value: value, in: range, step: 10)
    }.frame(maxWidth: .infinity)
  }
  private func settingsGroup<Content: View>(_ title: String, footer: String? = nil, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary).padding(.horizontal, 12)
      VStack(spacing: 0, content: content).padding(.horizontal, 12)
        .background(Color.white.opacity(0.028), in: RoundedRectangle(cornerRadius: 10))
      if let footer {
        Text(footer).font(.system(size: 11)).foregroundStyle(.secondary).padding(.horizontal, 12)
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  private func settingsRow<Content: View>(_ title: String, detail: String? = nil, @ViewBuilder action: () -> Content) -> some View {
    HStack(spacing: 18) {
      HStack(spacing: 7) {
        Text(title)
        if let detail { SettingsHelp(text: detail) }
      }.frame(maxWidth: .infinity, alignment: .leading)
      action().controlSize(.regular)
    }.frame(minHeight: 46)
  }
  private var rowDivider: some View { Divider().opacity(0.55) }
  private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
    settingsRow(title) {
      HStack(spacing: 10) {
        Slider(value: value, in: range, step: 10).frame(width: 170)
        Text("\(Int(value.wrappedValue)) pt").monospacedDigit().foregroundStyle(.secondary).frame(width: 58, alignment: .trailing)
      }
    }
  }
  private func shortcut(_ value: String) -> some View {
    Text(value).font(.system(size: 12, weight: .medium, design: .monospaced))
      .padding(.horizontal, 9).padding(.vertical, 4)
      .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
  }
  private func navigate(_ destination: SettingsPage) {
    guard destination != page else { return }
    back.append(page)
    if back.count > 30 { back.removeFirst() }
    forward.removeAll()
    page = destination
  }
  private func navigateBack() {
    guard let destination = back.popLast() else { return }
    forward.append(page)
    page = destination
  }
  private func navigateForward() {
    guard let destination = forward.popLast() else { return }
    back.append(page)
    page = destination
  }
  private func open(_ workspace: Workspace) { AppDelegate.shared?.showWorkspace(workspace) }
  private func openOutputFolder() {
    guard let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.appendingPathComponent("MoMo Notch", isDirectory: true) else { return }
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      NSWorkspace.shared.open(folder)
    } catch { NSWorkspace.shared.open(folder.deletingLastPathComponent()) }
  }
}
