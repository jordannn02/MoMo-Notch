import AppKit
import NotchCore
import SwiftUI

extension Notification.Name {
  static let clipboardSettingsRequested = Notification.Name("MoMoNotch.clipboardSettingsRequested")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  static weak var shared: AppDelegate?
  private var statusItem: NSStatusItem!
  private var controller: NotchPanelController!
  private var settingsWindow: NSWindow?
  private var openedFiles = false
  func applicationDidFinishLaunching(_ notification: Notification) {
    Self.shared = self
    NSApp.setActivationPolicy(.accessory)
    if CommandLine.arguments.contains("--self-test") {
      runSelfTest()
      return
    }
    #if DEBUG
    ClickTestFixtures.prepareIfRequested()
    #endif
    ClipboardService.shared.restoreIfEnabled()
    MediaService.shared.start()
    controller = NotchPanelController()
    configureMenu()
    if !CommandLine.arguments.contains("--start-hidden") {
      controller.show(openedFiles ? .tray : .nook)
    }
    if let index = CommandLine.arguments.firstIndex(of: "--workspace"),
      CommandLine.arguments.count > index + 1,
      let workspace = Workspace(rawValue: CommandLine.arguments[index + 1])
    {
      controller.show(workspace)
    }
  }
  private func configureMenu() {
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    statusItem.button?.image = NSImage(
      systemSymbolName: "macbook.gen2", accessibilityDescription: "MoMo Notch")
    statusItem.button?.toolTip = "MoMo Notch"
    let menu = NSMenu(title: "MoMo Notch")
    let name = NSMenuItem(title: "MoMo Notch", action: nil, keyEquivalent: "")
    name.isEnabled = false
    menu.addItem(name)
    menu.addItem(.separator())
    for (index, workspace) in Workspace.allCases.enumerated() {
      let item = NSMenuItem(
        title: workspace.title, action: #selector(openWorkspace(_:)),
        keyEquivalent: index < 9 ? String(index + 1) : "")
      item.representedObject = workspace.rawValue
      item.target = self
      item.image = NSImage(systemSymbolName: workspace.icon, accessibilityDescription: nil)
      menu.addItem(item)
    }
    menu.addItem(.separator())
    let settings = NSMenuItem(title: "設定⋯", action: #selector(openSettings), keyEquivalent: ",")
    settings.target = self
    menu.addItem(settings)
    let quit = NSMenuItem(title: "結束 MoMo Notch", action: #selector(quitApp), keyEquivalent: "q")
    quit.target = self
    menu.addItem(quit)
    statusItem.menu = menu
  }
  @objc private func openWorkspace(_ sender: NSMenuItem) {
    guard let raw = sender.representedObject as? String, let workspace = Workspace(rawValue: raw)
    else { return }
    controller.show(workspace)
  }
  func showWorkspace(_ workspace: Workspace) { controller?.show(workspace) }
  func openClipboardSettings() {
    openSettings()
    DispatchQueue.main.async {
      NotificationCenter.default.post(name: .clipboardSettingsRequested, object: nil)
    }
  }
  func previewNotchAnimation() { controller?.previewAnimation() }
  @objc func openSettings() {
    if settingsWindow == nil {
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1180, height: 748),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered, defer: false)
      window.title = "MoMo Notch 設定"
      window.appearance = NSAppearance(named: .darkAqua)
      window.titlebarAppearsTransparent = true
      window.toolbarStyle = .unified
      window.isReleasedWhenClosed = false
      window.contentViewController = NSHostingController(
        rootView: SettingsView().environmentObject(NotchSettings.shared)
          .defaultAppStorage(AppPreferences.standard))
      // The reference is the outer frame, including the native toolbar.
      window.setFrame(NSRect(x: 0, y: 0, width: 1180, height: 800), display: false)
      window.minSize = NSSize(width: 900, height: 620)
      window.center()
      settingsWindow = window
    }
    settingsWindow?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  @objc private func quitApp() { NSApp.terminate(nil) }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func application(_ application: NSApplication, open urls: [URL]) {
    openedFiles = true
    ShelfStore.shared.add(urls)
    controller?.show(.tray)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    controller?.show(.nook)
    return false
  }
  func applicationWillTerminate(_ notification: Notification) {
    controller?.shutdown()
    UtilityStore.shared.flushPendingSaves()
    ClipboardService.shared.flush()
  }
  private func runSelfTest() {
    let geometry = NotchCore.NotchGeometry(
      screen: CGRect(x: -1920, y: 0, width: 1920, height: 1080))
    let frame = geometry.frame(expanded: true)
    let result: [String: Any] = [
      "application": "MoMo Notch",
      "version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        ?? "development", "screenCount": NSScreen.screens.count,
      "geometryTopAnchored": frame.maxY == 1080, "geometryCentered": frame.midX == -960,
      "workspaceCount": Workspace.allCases.count, "shelfCount": ShelfStore.shared.items.count,
      "permissionsRequested": false,
    ]
    if let data = try? JSONSerialization.data(
      withJSONObject: result, options: [.prettyPrinted, .sortedKeys]),
      let output = String(data: data, encoding: .utf8)
    {
      print(output)
    }
    NSApp.terminate(nil)
  }
}
