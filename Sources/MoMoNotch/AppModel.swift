import AppKit
import Combine
import NotchCore
import SwiftUI

enum Workspace: String, CaseIterable, Identifiable {
  case nook, tray, clipboard, music, calendar, notes, todos, timer, mirror, prompter, shortcuts,
    terminal, downloads, agents
  var id: String { rawValue }
  static let defaultDock: [Workspace] = [.nook, .clipboard, .music, .calendar, .tray, .todos, .agents]
  var title: String {
    switch self {
    case .nook: return "Nook"
    case .tray: return "抽屜"
    case .clipboard: return "剪貼簿"
    case .music: return "音樂"
    case .calendar: return "行事曆"
    case .notes: return "筆記"
    case .todos: return "待辦事項"
    case .timer: return "計時器"
    case .mirror: return "鏡子"
    case .prompter: return "提詞機"
    case .shortcuts: return "捷徑"
    case .terminal: return "終端機"
    case .downloads: return "下載與轉檔"
    case .agents: return "Agents"
    }
  }
  var icon: String {
    switch self {
    case .nook: return "square.grid.2x2"
    case .tray: return "tray.fill"
    case .clipboard: return "clipboard"
    case .music: return "play.fill"
    case .calendar: return "calendar"
    case .notes: return "note.text"
    case .todos: return "checklist"
    case .timer: return "timer"
    case .mirror: return "web.camera"
    case .prompter: return "text.alignleft"
    case .shortcuts: return "square.stack.3d.up"
    case .terminal: return "terminal"
    case .downloads: return "arrow.down.circle"
    case .agents: return "sparkles"
    }
  }
  var utility: UtilityTool? { UtilityTool(rawValue: rawValue) }
}

@MainActor
final class NotchSettings: ObservableObject {
  static let shared = NotchSettings()
  @Published var hoverOpen: Bool { didSet { save() } }
  @Published var animationSpeed: Int { didSet { save() } }
  @Published var allDisplays: Bool {
    didSet {
      save()
      NotificationCenter.default.post(name: .displayPreferencesChanged, object: nil)
    }
  }
  @Published var glass: Bool { didSet { save() } }
  @Published var width: Double { didSet { save() } }
  @Published var height: Double { didSet { save() } }
  @Published var closeDelay: Double { didSet { save() } }
  @Published var haptics: Bool { didSet { save() } }
  @Published var hideInFullscreen: Bool { didSet { save() } }
  @Published var showMedia: Bool { didSet { save() } }
  @Published var showPulse: Bool { didSet { save() } }
  @Published var showTray: Bool { didSet { save() } }
  @Published var showTimer: Bool { didSet { save() } }
  @Published var showClipboard: Bool { didSet { save() } }
  @Published var showTodos: Bool { didSet { save() } }
  @Published var showDockLabels: Bool { didSet { save() } }
  @Published var screenSharingPrivate: Bool { didSet { save() } }
  @Published var visibleWorkspaces: [Workspace] {
    didSet {
      let normalized = Self.normalizedDock(visibleWorkspaces)
      if normalized != visibleWorkspaces { visibleWorkspaces = normalized }
      save()
    }
  }
  static func normalizedDock(_ workspaces: [Workspace]) -> [Workspace] {
    var seen = Set<Workspace>()
    var result = workspaces.filter { seen.insert($0).inserted }
    if !seen.contains(.nook) { result.insert(.nook, at: 0) }
    return result
  }
  func setWorkspaceVisible(_ workspace: Workspace, visible: Bool) {
    guard workspace != .nook else { return }
    if visible {
      if !visibleWorkspaces.contains(workspace) { visibleWorkspaces.append(workspace) }
    } else {
      visibleWorkspaces.removeAll { $0 == workspace }
    }
  }
  private let defaults = AppPreferences.standard
  private init() {
    if !defaults.bool(forKey: "sourceFidelityV1") {
      defaults.set(true, forKey: "showDockLabels")
      defaults.set(true, forKey: "sourceFidelityV1")
    }
    if !defaults.bool(forKey: "compactLayoutV2") {
      if defaults.object(forKey: "width") == nil || defaults.double(forKey: "width") == 760 {
        defaults.set(680.0, forKey: "width")
      }
      defaults.set(true, forKey: "compactLayoutV2")
    }
    defaults.register(defaults: [
      "hoverOpen": false, "animationSpeed": 0, "allDisplays": false, "glass": false, "width": 680.0,
      "height": 390.0,
      "closeDelay": 0.65, "haptics": true, "hideInFullscreen": false, "showMedia": true,
      "showPulse": true, "showTray": true, "showTimer": false, "showClipboard": true, "showTodos": false, "showDockLabels": true,
      "screenSharingPrivate": true,
    ])
    hoverOpen = defaults.bool(forKey: "hoverOpen")
    animationSpeed = defaults.integer(forKey: "animationSpeed")
    allDisplays = defaults.bool(forKey: "allDisplays")
    glass = defaults.bool(forKey: "glass")
    width = defaults.double(forKey: "width")
    height = defaults.double(forKey: "height")
    closeDelay = defaults.double(forKey: "closeDelay")
    haptics = defaults.bool(forKey: "haptics")
    hideInFullscreen = defaults.bool(forKey: "hideInFullscreen")
    showMedia = defaults.bool(forKey: "showMedia")
    showPulse = defaults.bool(forKey: "showPulse")
    showTray = defaults.bool(forKey: "showTray")
    showTimer = defaults.bool(forKey: "showTimer")
    showClipboard = defaults.bool(forKey: "showClipboard")
    showTodos = defaults.bool(forKey: "showTodos")
    showDockLabels = defaults.bool(forKey: "showDockLabels")
    screenSharingPrivate = defaults.bool(forKey: "screenSharingPrivate")
    visibleWorkspaces = Self.normalizedDock(
      defaults.stringArray(forKey: "visibleWorkspaces")?.compactMap(Workspace.init(rawValue:))
        ?? Workspace.defaultDock)
  }
  private func save() {
    let values: [String: Any] = [
      "hoverOpen": hoverOpen, "animationSpeed": animationSpeed, "allDisplays": allDisplays,
      "glass": glass, "width": width,
      "height": height, "closeDelay": closeDelay, "haptics": haptics,
      "hideInFullscreen": hideInFullscreen, "showMedia": showMedia, "showPulse": showPulse,
      "showTray": showTray, "showTimer": showTimer, "showClipboard": showClipboard, "showTodos": showTodos, "showDockLabels": showDockLabels,
      "screenSharingPrivate": screenSharingPrivate,
      "visibleWorkspaces": visibleWorkspaces.map(\.rawValue),
    ]
    values.forEach { defaults.set($0.value, forKey: $0.key) }
  }
}

extension Notification.Name {
  static let displayPreferencesChanged = Notification.Name("MoMoNotch.displayPreferencesChanged")
  static let showWorkspace = Notification.Name("MoMoNotch.showWorkspace")
}

@MainActor
final class ShelfStore: ObservableObject {
  static let shared = ShelfStore()
  @Published private(set) var items: [ShelfRecord] = []
  @Published var message: String?
  private var sharingService: NSSharingService?
  private let file: URL
  init(directory: URL? = nil) {
    let base =
      directory
      ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("MoMo Notch", isDirectory: true)
    file = base.appendingPathComponent("shelf.json")
    if let data = try? Data(contentsOf: file),
      let stored = try? JSONDecoder().decode([ShelfRecord].self, from: data)
    {
      items = stored
    }
  }
  func add(_ urls: [URL]) {
    let valid = urls.filter { $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) }
    items = ShelfRules.adding(valid.map(\.path), to: items)
    save()
    if valid.count != urls.count { message = "部分檔案已移動或無法讀取。" }
  }
  func remove(_ id: UUID) {
    items.removeAll { $0.id == id }
    save()
  }
  func clear() {
    items = []
    save()
  }
  func pickFiles() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = true
    panel.allowsMultipleSelection = true
    panel.message = "加入檔案或資料夾到抽屜"
    NSApp.activate(ignoringOtherApps: true)
    panel.begin { [weak self] response in
      if response == .OK { self?.add(panel.urls) }
    }
  }
  func paste() {
    let board = NSPasteboard.general
    if let urls = board.readObjects(
      forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty
    {
      add(urls)
      return
    }
    guard let text = board.string(forType: .string), !text.isEmpty else {
      message = "剪貼簿內沒有可加入的檔案或文字。"
      return
    }
    let folder = file.deletingLastPathComponent().appendingPathComponent(
      "Clippings", isDirectory: true)
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let target = folder.appendingPathComponent("文字-\(UUID().uuidString.prefix(8)).txt")
      try text.write(to: target, atomically: true, encoding: .utf8)
      add([target])
    } catch { message = error.localizedDescription }
  }
  func share(_ urls: [URL], service: NSSharingService.Name) {
    let available = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
    guard !available.isEmpty else {
      message = "沒有可傳送的檔案，請確認原檔案仍在原位置。"
      return
    }
    guard let share = NSSharingService(named: service), share.canPerform(withItems: available)
    else {
      message = "這台 Mac 目前無法使用 AirDrop。"
      return
    }
    sharingService = share
    NSApp.activate(ignoringOtherApps: true)
    share.perform(withItems: available)
  }
  private func save() {
    do {
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(items).write(to: file, options: .atomic)
    } catch { message = "抽屜儲存失敗：\(error.localizedDescription)" }
  }
}

@MainActor
final class PanelState: ObservableObject {
  @Published private(set) var expanded = false
  private(set) var isClosing = false
  @Published var pinned = false
  var dropTarget = false
  var manuallyOpened = false
  @Published private(set) var workspace: Workspace = .nook {
    didSet { if workspace != oldValue { change?() } }
  }
  var geometry: NotchGeometry
  var change: (() -> Void)?
  private var workspaceHistory: [Workspace] = []
  private var trayIsEmpty = true
  private var mediaIsEmpty = true
  private var sizeSubscriptions = Set<AnyCancellable>()
  private var sizeRefreshScheduled = false
  var backDestination: Workspace? { workspaceHistory.last ?? (workspace == .nook ? nil : .nook) }
  var canGoBack: Bool { backDestination != nil }
  private var generation = 0
  var transitionRevision: Int { generation }
  private var guardUntil: TimeInterval = 0
  var hoverMayOpen: Bool { !isClosing && ProcessInfo.processInfo.systemUptime >= guardUntil }
  var expandedSize: CGSize {
    let settings = NotchSettings.shared
    if workspace == .nook {
      let requested = OriginalLayoutPolicy.nookSize(
        screenWidth: geometry.screen.width,
        notchWidth: geometry.physicalWidth, notchHeight: geometry.contentTopInset,
        hasNotch: geometry.hasPhysicalNotch, media: settings.showMedia, pulse: settings.showPulse,
        timer: settings.showTimer, todos: settings.showTodos, tray: settings.showTray, clipboard: settings.showClipboard)
      return OriginalLayoutPolicy.fitExpandedShell(
        requested, in: geometry.hostFrame().size, collapsedSize: geometry.collapsedSize,
        openingDamping: OriginalAnimationPolicy.shell(opening: true, glass: settings.glass).damping)
    }
    if workspace == .clipboard {
      return OriginalLayoutPolicy.fitExpandedShell(
        CGSize(width: min(760, geometry.screen.width - 32), height: 340 + OriginalLayoutPolicy.topBarHeight(physicalHeight: geometry.contentTopInset, hasNotch: geometry.hasPhysicalNotch)),
        in: geometry.hostFrame().size, collapsedSize: geometry.collapsedSize,
        openingDamping: OriginalAnimationPolicy.shell(opening: true, glass: settings.glass).damping)
    }
    let reference: OriginalLayoutPolicy.ReferenceWorkspace?
    switch workspace {
    case .calendar: reference = .calendar
    case .terminal: reference = .terminalMedium
    case .prompter: reference = .prompter
    case .tray where trayIsEmpty: reference = .emptyTray
    case .music where mediaIsEmpty: reference = .emptyMusic
    default: reference = nil
    }
    let requested = reference.map {
      OriginalLayoutPolicy.workspaceSize($0, screenWidth: geometry.screen.width,
        notchWidth: geometry.physicalWidth, notchHeight: geometry.contentTopInset,
        hasNotch: geometry.hasPhysicalNotch)
    } ?? geometry.frame(expanded: true, width: settings.width, height: settings.height).size
    return OriginalLayoutPolicy.fitExpandedShell(
      requested, in: geometry.hostFrame().size, collapsedSize: geometry.collapsedSize,
      openingDamping: OriginalAnimationPolicy.shell(opening: true, glass: settings.glass).damping)
  }
  var workspaceTopSpacing: CGFloat {
    switch workspace {
    case .calendar, .terminal: return 8
    case .music where mediaIsEmpty: return 8
    default: return 0
    }
  }
  var dockShowsLabel: Bool {
    let settings = NotchSettings.shared
    return settings.showDockLabels && settings.visibleWorkspaces.contains(workspace)
  }
  var dockSize: CGSize {
    OriginalLayoutPolicy.dockSize(
      count: NotchSettings.shared.visibleWorkspaces.count, labels: dockShowsLabel)
  }
  var hitRegions: [CGRect] {
    if !expanded && !isClosing {
      return [
        OriginalLayoutPolicy.shellFrame(screen: geometry.layoutScreen, size: geometry.collapsedHitSize)
      ]
    }
    let shell = OriginalLayoutPolicy.shellFrame(screen: geometry.layoutScreen, size: expandedSize)
    return [
      shell,
      OriginalLayoutPolicy.dockFrame(
        shell: shell, count: NotchSettings.shared.visibleWorkspaces.count, labels: dockShowsLabel),
    ]
  }
  init(geometry: NotchGeometry) {
    self.geometry = geometry
    trayIsEmpty = ShelfStore.shared.items.isEmpty
    mediaIsEmpty = MediaService.shared.title.isEmpty
    // Only empty/nonempty changes affect the shell. File metadata, playback time,
    // artwork and individual track changes remain inside their content views.
    ShelfStore.shared.$items.map(\.isEmpty).removeDuplicates().dropFirst().sink { [weak self] _ in
      self?.scheduleWorkspaceSizeRefresh()
    }.store(in: &sizeSubscriptions)
    MediaService.shared.$title.map(\.isEmpty).removeDuplicates().dropFirst().sink { [weak self] _ in
      self?.scheduleWorkspaceSizeRefresh()
    }.store(in: &sizeSubscriptions)
  }
  private func scheduleWorkspaceSizeRefresh() {
    guard !sizeRefreshScheduled else { return }
    sizeRefreshScheduled = true
    // @Published emits in willSet. Invalidating the parent synchronously here can
    // rebuild its content using the previous items/title. Wait for the model commit
    // and read current values instead of retaining a possibly stale emitted value.
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.sizeRefreshScheduled = false
      let trayEmpty = ShelfStore.shared.items.isEmpty
      let mediaEmpty = MediaService.shared.title.isEmpty
      let affectsWorkspace = (self.workspace == .tray && self.trayIsEmpty != trayEmpty)
        || (self.workspace == .music && self.mediaIsEmpty != mediaEmpty)
      guard self.trayIsEmpty != trayEmpty || self.mediaIsEmpty != mediaEmpty else { return }
      withAnimation(self.animation(opening: true)) {
        if affectsWorkspace { self.objectWillChange.send() }
        self.trayIsEmpty = trayEmpty
        self.mediaIsEmpty = mediaEmpty
      }
      if affectsWorkspace { self.change?() }
    }
  }
  private func animation(opening: Bool) -> Animation {
    let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    if reduce { return .easeInOut(duration: OriginalAnimationPolicy.reducedMotionDuration) }
    let spring = OriginalAnimationPolicy.shell(opening: opening, glass: NotchSettings.shared.glass)
    return .spring(
      response: spring.response, dampingFraction: spring.damping, blendDuration: spring.blend
    )
    .speed(OriginalAnimationPolicy.speed(NotchSettings.shared.animationSpeed))
  }
  private func setWorkspace(_ workspace: Workspace) {
    guard self.workspace != workspace else { return }
    workspaceHistory.append(self.workspace)
    if workspaceHistory.count > 20 { workspaceHistory.removeFirst(workspaceHistory.count - 20) }
    self.workspace = workspace
  }
  func selectWorkspace(_ workspace: Workspace) {
    guard self.workspace != workspace else { return }
    withAnimation(animation(opening: true)) { setWorkspace(workspace) }
  }
  func goBack() {
    guard let destination = backDestination else { return }
    withAnimation(animation(opening: true)) {
      if !workspaceHistory.isEmpty { workspaceHistory.removeLast() }
      workspace = destination
    }
  }
  func open(_ workspace: Workspace? = nil) {
    if expanded {
      if let workspace { selectWorkspace(workspace) }
      return
    }
    generation += 1
    isClosing = false
    if NotchSettings.shared.haptics {
      NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
    // Keep destination layout and shell expansion in the same transaction.
    withAnimation(animation(opening: true)) {
      if let workspace { setWorkspace(workspace) }
      expanded = true
    }
  }
  func close() {
    guard !pinned, expanded else { return }
    generation += 1
    let token = generation
    let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    guardUntil =
      ProcessInfo.processInfo.systemUptime
      + OriginalAnimationPolicy.closeGuard(
        speed: NotchSettings.shared.animationSpeed, reduceMotion: reduce)
    isClosing = true
    dropTarget = false
    manuallyOpened = false
    withAnimation(animation(opening: false), completionCriteria: .logicallyComplete) {
      expanded = false
    } completion: { [weak self] in
      guard let self, self.generation == token else { return }
      self.isClosing = false
    }
  }
  func toggle() { expanded ? close() : open() }
}
