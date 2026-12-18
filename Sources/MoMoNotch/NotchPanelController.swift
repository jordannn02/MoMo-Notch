import AppKit
import Carbon
import Combine
import NotchCore
import SwiftUI
import SwiftTerm

final class NotchPanel: NSPanel {
  weak var navigationState: PanelState?
  let dockPointer = DockPointer()
  static func handlesBackShortcut(_ event: NSEvent, expanded: Bool, canGoBack: Bool) -> Bool {
    let modifiers = event.modifierFlags.intersection([.command, .shift, .control, .option, .function])
    return event.type == .keyDown && modifiers == .command
      && event.charactersIgnoringModifiers == "[" && expanded && canGoBack
  }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if let state = navigationState,
      Self.handlesBackShortcut(event, expanded: state.expanded, canGoBack: state.canGoBack)
    {
      state.goBack()
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
  override func sendEvent(_ event: NSEvent) {
    if dockPointer.handle(event, in: self) { return }
    // A nonactivating panel can be visible while another app owns keyboard focus.
    // Establish key focus before SwiftUI handles this same mouse-down, rather
    // than spending the user's first click only on the focus change.
    if event.type == .leftMouseDown, !isKeyWindow, let contentView {
      // NSView.hitTest takes its superview's coordinates, not its own. Hosting
      // views are flipped; converting to the content view here would flip Y twice.
      let point = contentView.superview?.convert(event.locationInWindow, from: nil)
        ?? event.locationInWindow
      if contentView.hitTest(point) != nil { makeKey() }
    }
    super.sendEvent(event)
  }
}

// Conservative, short-lived admission bounds. SwiftUI still decides which control
// receives the event; the native host must not reject its moving presentation first.
struct PanelHitRegionTracker {
  private var previous: [CGRect] = []
  private var wasExpanded = false
  private var swept: [CGRect] = []
  private var validUntil: TimeInterval = 0
  mutating func regions(final: [CGRect], expanded: Bool, now: TimeInterval,
                        duration: TimeInterval, damping: Double) -> [CGRect] {
    if now >= validUntil { swept = [] }
    if final != previous || expanded != wasExpanded {
      if expanded, let oldShell = previous.first, let shell = final.first,
        final.count > 1 {
        let ratio = max(0.01, min(1, damping))
        let overshoot = ratio >= 1 ? 0 : CGFloat(exp(-Double.pi * ratio / sqrt(1 - ratio * ratio)))
        let width = max(oldShell.width, shell.width + max(0, shell.width - oldShell.width) * overshoot)
        let height = max(oldShell.height, shell.height + max(0, shell.height - oldShell.height) * overshoot)
        let body = CGRect(x: shell.midX - width / 2, y: shell.maxY - height, width: width, height: height)
        let dock = final[1]
        let oldDock = previous.count > 1 ? previous[1]
          : CGRect(x: dock.minX, y: oldShell.minY - 10 - dock.height, width: dock.width, height: dock.height)
        let dockSweep = oldDock.union(dock).insetBy(
          dx: -abs(dock.width - oldDock.width) * overshoot / 2,
          dy: -abs(shell.height - oldShell.height) * overshoot)
        let next = [oldShell.union(body), dockSweep]
        swept = swept.count == 2 ? zip(swept, next).map { $0.union($1) } : next
        validUntil = now + max(0, duration)
      } else { swept = [] }
      previous = final
      wasExpanded = expanded
    }
    return final + (expanded && now < validUntil ? swept : [])
  }
}

@MainActor
final class NotchHostingView: NSHostingView<AnyView> {
  weak var state: PanelState?
  private var hitTracker = PanelHitRegionTracker()
  // SwiftUI can reject a visible, moving button in the gap between its final
  // position and the shell. Keep a weak per-window list of actual dock views.
  let dockTargets = NSHashTable<NSView>.weakObjects()

  func dockTarget(at windowPoint: NSPoint) -> NSView? {
    guard state?.expanded == true else { return nil }
    return dockTargets.allObjects.first { target in
      target.window === window && !target.isHiddenOrHasHiddenAncestor
        && target.bounds.contains(target.convert(windowPoint, from: nil))
    }
  }
  var interactiveRegions: [CGRect] {
    guard let state else { return [] }
    let settings = NotchSettings.shared
    let spring = OriginalAnimationPolicy.shell(opening: true, glass: settings.glass)
    let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let duration = reduced ? OriginalAnimationPolicy.reducedMotionDuration
      : spring.response * 2.5 / OriginalAnimationPolicy.speed(settings.animationSpeed)
    return hitTracker.regions(final: state.hitRegions, expanded: state.expanded,
      now: ProcessInfo.processInfo.systemUptime, duration: duration, damping: reduced ? 1 : spring.damping)
  }
  required init(rootView: AnyView) { super.init(rootView: rootView) }
  @available(*, unavailable) required init?(coder: NSCoder) {
    fatalError("init(coder:) is unavailable")
  }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let window, state != nil else { return nil }
    let inView = convert(point, from: superview)
    let windowPoint = convert(inView, to: nil)
    if let target = dockTarget(at: windowPoint) { return target }
    let screenPoint = window.convertPoint(toScreen: windowPoint)
    guard interactiveRegions.contains(where: { $0.contains(screenPoint) }) else { return nil }
    return super.hitTest(point)
  }
}

@MainActor
final class NotchPanelController: NSObject {
  private struct DisplayPanel {
    let panel: NotchPanel
    let state: PanelState
    let screen: NSScreen
  }
  private struct AnimationPreview {
    let token: Int
    let state: PanelState
    let workspace: Workspace
    let expanded: Bool
    let pinned: Bool
    let manuallyOpened: Bool
    var expectedRevision: Int
  }
  private var animationPreview: AnimationPreview?
  private var animationPreviewTask: Task<Void, Never>?
  private var animationPreviewGeneration = 0
  private var displays: [DisplayPanel] = []
  private var observers: [NSObjectProtocol] = []
  private var workspaceObservers: [NSObjectProtocol] = []
  private var closeTasks: [ObjectIdentifier: DispatchWorkItem] = [:]
  private var pointerTask: DispatchWorkItem?
  private var monitors: [Any] = []
  private var tokens = Set<AnyCancellable>()
  private var displayTokens = Set<AnyCancellable>()
  private var hotKey: EventHotKeyRef?
  private var eventHandler: EventHandlerRef?
  override init() {
    super.init()
    rebuild()
    for name in [NSApplication.didChangeScreenParametersNotification, .displayPreferencesChanged] {
      observers.append(
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
          [weak self] _ in Task { @MainActor in self?.rebuild() }
        })
    }
    NotchSettings.shared.$screenSharingPrivate.dropFirst().sink { [weak self] _ in
      Task { @MainActor in self?.displays.forEach { self?.updateSharing($0) } }
    }.store(in: &tokens)
    let workspaceCenter = NSWorkspace.shared.notificationCenter
    for name in [
      NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification,
    ] {
      workspaceObservers.append(
        workspaceCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
          Task { @MainActor in self?.refreshFullscreenVisibility() }
        })
    }
    NotchSettings.shared.$hideInFullscreen.dropFirst().sink { [weak self] _ in
      Task { @MainActor in self?.refreshFullscreenVisibility() }
    }.store(in: &tokens)
    let movement: NSEvent.EventTypeMask = [
      .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .leftMouseUp,
      .rightMouseUp, .otherMouseUp,
    ]
    if let monitor = NSEvent.addGlobalMonitorForEvents(
      matching: movement,
      handler: { [weak self] _ in
        Task { @MainActor in self?.schedulePointerUpdate() }
      })
    {
      monitors.append(monitor)
    }
    if let monitor = NSEvent.addLocalMonitorForEvents(
      matching: movement,
      handler: { [weak self] event in
        Task { @MainActor in self?.schedulePointerUpdate() }
        return event
      })
    {
      monitors.append(monitor)
    }
    if let monitor = NSEvent.addGlobalMonitorForEvents(
      matching: .leftMouseDown,
      handler: { [weak self] _ in
        let point = NSEvent.mouseLocation
        Task { @MainActor in self?.closeOutsideClick(at: point) }
      })
    {
      monitors.append(monitor)
    }
    if let monitor = NSEvent.addLocalMonitorForEvents(
      matching: .leftMouseDown,
      handler: { [weak self] event in
        let window = event.window
        let windowNumber = event.windowNumber
        let point = window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
        // Local monitors run before normal dispatch on the main thread. Freeze the
        // admission decision before the clicked control changes workspace geometry.
        let admitted = MainActor.assumeIsolated { () -> Bool in
          guard let self, let own = self.displays.first(where: {
            $0.panel === window || $0.panel.windowNumber == windowNumber
          }), self.isInside(own, point: point) else { return false }
          self.closeTasks.removeValue(forKey: ObjectIdentifier(own.state))?.cancel()
          return true
        }
        if !admitted {
          Task { @MainActor in self?.closeOutsideClick(at: point) }
        }
        return event
      })
    {
      monitors.append(monitor)
    }
    refreshFullscreenVisibility()
    installHotKey()
  }
  func show(_ workspace: Workspace) {
    endAnimationPreview(restore: true)
    guard let display = displayAtPointer(), display.panel.isVisible else { return }
    display.state.manuallyOpened = true
    #if DEBUG
    if AppPreferences.isUIFixture && ProcessInfo.processInfo.environment["MOMO_NOTCH_UI_PINNED"] == "1" {
      display.state.pinned = true
    }
    #endif
    display.state.open(workspace)
    display.panel.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  func goBack() {
    endAnimationPreview(restore: true)
    guard let display = displayAtPointer(), display.panel.isVisible else { return }
    display.state.goBack()
  }
  func toggle() {
    endAnimationPreview(restore: true)
    guard let display = displayAtPointer(), display.panel.isVisible else { return }
    display.state.toggle()
    if display.state.expanded { display.panel.makeKeyAndOrderFront(nil) }
  }
  func previewAnimation() {
    endAnimationPreview(restore: true)
    guard let display = displayAtPointer(), display.panel.isVisible else { return }
    let state = display.state
    closeTasks.removeValue(forKey: ObjectIdentifier(state))?.cancel()
    animationPreviewGeneration += 1
    let token = animationPreviewGeneration
    let snapshot = AnimationPreview(
      token: token, state: state, workspace: state.workspace, expanded: state.expanded,
      pinned: state.pinned, manuallyOpened: state.manuallyOpened,
      expectedRevision: state.transitionRevision)
    state.pinned = false
    state.close()
    state.manuallyOpened = true
    animationPreview = snapshot
    animationPreview?.expectedRevision = state.transitionRevision
    let settings = NotchSettings.shared
    let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let closeWait = OriginalAnimationPolicy.closeGuard(speed: settings.animationSpeed, reduceMotion: reduced)
    // Real panel animations; this dwell is intentionally not claimed as recovered original timing.
    let openWait = reduced ? 0.4 : 0.9 / OriginalAnimationPolicy.speed(settings.animationSpeed)
    animationPreviewTask = Task { [weak self] in
      do {
        try await Task.sleep(for: .seconds(snapshot.expanded ? closeWait : 0.05))
        guard let self, self.stepAnimationPreview(token: token, expanded: true) else { return }
        try await Task.sleep(for: .seconds(openWait))
        guard self.stepAnimationPreview(token: token, expanded: false) else { return }
        try await Task.sleep(for: .seconds(closeWait))
        guard self.previewIsCurrent(token) else {
          self.endAnimationPreview(restore: false, token: token)
          return
        }
        self.endAnimationPreview(restore: true, token: token)
      } catch { /* A newer preview or a user action owns the panel now. */ }
    }
  }
  private func previewIsCurrent(_ token: Int) -> Bool {
    guard let preview = animationPreview, preview.token == token else { return false }
    return displays.contains { $0.state === preview.state && $0.panel.isVisible }
      && preview.state.workspace == preview.workspace
      && preview.state.transitionRevision == preview.expectedRevision && !preview.state.pinned
  }
  private func stepAnimationPreview(token: Int, expanded: Bool) -> Bool {
    guard previewIsCurrent(token), let preview = animationPreview else {
      endAnimationPreview(restore: false, token: token)
      return false
    }
    if expanded { preview.state.open() } else { preview.state.close() }
    preview.state.manuallyOpened = true
    animationPreview?.expectedRevision = preview.state.transitionRevision
    return true
  }
  private func endAnimationPreview(restore: Bool, token: Int? = nil) {
    guard let preview = animationPreview, token == nil || preview.token == token else { return }
    animationPreviewTask?.cancel()
    animationPreviewTask = nil
    animationPreview = nil
    let state = preview.state
    let unchanged = state.workspace == preview.workspace && state.transitionRevision == preview.expectedRevision
    if restore && unchanged {
      state.pinned = false
      if preview.expanded { state.open() } else { state.close() }
      state.pinned = preview.pinned
      state.manuallyOpened = preview.manuallyOpened
    } else {
      // Never navigate away from or close a workspace the user selected during the preview.
      if !state.pinned { state.pinned = preview.pinned }
      if unchanged { state.manuallyOpened = preview.manuallyOpened }
    }
  }
  private func displayAtPointer() -> DisplayPanel? {
    displays.first { $0.screen.frame.contains(NSEvent.mouseLocation) } ?? displays.first
  }
  private func rebuild() {
    endAnimationPreview(restore: true)
    displayTokens.removeAll()
    closeTasks.values.forEach { $0.cancel() }
    closeTasks.removeAll()
    displays.forEach {
      $0.panel.contentView = nil
      $0.panel.close()
    }
    displays = []
    let screens = NSScreen.screens
    let selected: [NSScreen]
    if NotchSettings.shared.allDisplays {
      selected = screens
    } else {
      selected = [screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? screens.first]
        .compactMap { $0 }
    }
    for screen in selected {
      var geometry = NotchGeometry(
        screen: screen.frame, topSafeInset: screen.safeAreaInsets.top,
        auxiliaryTopLeft: screen.auxiliaryTopLeftArea, auxiliaryTopRight: screen.auxiliaryTopRightArea)
      #if DEBUG
      if AppPreferences.isUIFixture,
         ProcessInfo.processInfo.environment["MOMO_NOTCH_UI_WIDE_NOTCH"] == "1" {
        geometry = NotchGeometry(screen: screen.frame, physicalWidth: 185, physicalHeight: 38)
      }
      #endif
      let state = PanelState(geometry: geometry)
      let panel = NotchPanel(
        contentRect: geometry.hostFrame(),
        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
      panel.navigationState = state
      panel.title = "MoMo Notch — \(screen.localizedName)"
      panel.identifier = NSUserInterfaceItemIdentifier("MoMoNotch.panel")
      panel.isOpaque = false
      panel.backgroundColor = .clear
      panel.hasShadow = false
      panel.level = .statusBar
      panel.collectionBehavior = [
        .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
      ]
      panel.hidesOnDeactivate = false
      panel.isMovable = false
      panel.isReleasedWhenClosed = false
      panel.acceptsMouseMovedEvents = true
      panel.sharingType = .readOnly
      let hosting = NotchHostingView(
        rootView: AnyView(NotchView(state: state).environmentObject(NotchSettings.shared)))
      hosting.state = state
      _ = hosting.interactiveRegions
      state.objectWillChange.sink { [weak hosting] in
        // Follow size changes even without pointer movement. This is event-driven,
        // and reads committed geometry after @Published's willSet notification.
        DispatchQueue.main.async { [weak hosting] in _ = hosting?.interactiveRegions }
      }.store(in: &displayTokens)
      hosting.sizingOptions = []
      panel.contentView = hosting
      let display = DisplayPanel(panel: panel, state: state, screen: screen)
      state.change = { [weak self, weak panel, weak state] in
        guard let self, let panel, let state else { return }
        self.updateSharing(DisplayPanel(panel: panel, state: state, screen: screen))
      }
      state.$expanded.dropFirst().sink { [weak state, weak panel] expanded in
        guard !expanded else { return }
        panel?.dockPointer.reset()
        // @Published delivers before assignment. Recheck after the transition starts,
        // so an immediate reopen never loses keyboard focus to an old close.
        Task { @MainActor [weak state, weak panel] in
          guard let state, !state.expanded, let panel, panel.isKeyWindow else { return }
          panel.resignKey()
        }
      }.store(in: &displayTokens)
      displays.append(display)
      panel.orderFrontRegardless()
    }
    refreshFullscreenVisibility()
  }
  private func updateSharing(_ display: DisplayPanel) {
    let settings = NotchSettings.shared
    let type: NSWindow.SharingType =
      (settings.screenSharingPrivate && display.state.workspace == .prompter) ? .none : .readOnly
    if display.panel.sharingType != type { display.panel.sharingType = type }
  }
  private func schedulePointerUpdate() {
    guard pointerTask == nil else { return }
    let task = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.pointerTask = nil
      self.trackPointer()
    }
    pointerTask = task
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60.0, execute: task)
  }
  private func isInside(_ display: DisplayPanel, point: NSPoint, padding: CGFloat = 0) -> Bool {
    let host = display.panel.contentView as? NotchHostingView
    if host?.dockTarget(at: display.panel.convertPoint(fromScreen: point)) != nil { return true }
    let regions = host?.interactiveRegions ?? display.state.hitRegions
    return regions.contains { $0.insetBy(dx: -padding, dy: -padding).contains(point) }
  }
  private func closeOutsideClick(at point: NSPoint) {
    endAnimationPreview(restore: true)
    for display in displays where display.state.expanded && display.panel.attachedSheet == nil
      && !isInside(display, point: point) {
      display.state.close()
    }
    schedulePointerUpdate()
  }
  static func protectsKeyboardInput(isKeyWindow: Bool, firstResponder: NSResponder?) -> Bool {
    guard isKeyWindow else { return false }
    if let text = firstResponder as? NSTextView { return text.isEditable }
    if let field = firstResponder as? NSTextField { return field.isEditable }
    return firstResponder is TerminalView
  }
  private func protectsKeyboardInput(_ panel: NSPanel) -> Bool {
    Self.protectsKeyboardInput(isKeyWindow: panel.isKeyWindow, firstResponder: panel.firstResponder)
  }
  private func trackPointer() {
    let point = NSEvent.mouseLocation
    let dragging = NSEvent.pressedMouseButtons != 0
    for display in displays {
      let state = display.state
      let key = ObjectIdentifier(state)
      guard display.panel.isVisible, display.panel.attachedSheet == nil else {
        closeTasks.removeValue(forKey: key)?.cancel()
        continue
      }
      if animationPreview?.state === state { continue }
      if state.expanded {
        display.panel.dockPointer.updateHover(in: display.panel, at: display.panel.convertPoint(fromScreen: point))
      }
      if isInside(display, point: point, padding: 6) {
        closeTasks.removeValue(forKey: key)?.cancel()
        if !state.expanded && state.hoverMayOpen && NotchSettings.shared.hoverOpen && !dragging {
          state.open()
        }
      } else if state.expanded && !state.pinned && !state.manuallyOpened && !dragging
        && !protectsKeyboardInput(display.panel)
      {
        guard closeTasks[key] == nil else { continue }
        let task = DispatchWorkItem { [weak self, weak state, weak panel = display.panel] in
          guard let self, let state, let panel else { return }
          self.closeTasks.removeValue(forKey: key)
          guard panel.isVisible, panel.attachedSheet == nil,
            state.expanded, !state.pinned, !state.manuallyOpened,
            !self.protectsKeyboardInput(panel),
            NSEvent.pressedMouseButtons == 0,
            !self.isInside(
              DisplayPanel(panel: panel, state: state, screen: display.screen),
              point: NSEvent.mouseLocation, padding: 6)
          else { return }
          state.close()
        }
        closeTasks[key] = task
        DispatchQueue.main.asyncAfter(
          deadline: .now() + max(0, NotchSettings.shared.closeDelay), execute: task)
      } else {
        closeTasks.removeValue(forKey: key)?.cancel()
      }
    }
  }
  private func refreshFullscreenVisibility() {
    for display in displays {
      let hidden = NotchSettings.shared.hideInFullscreen && isFullscreen(on: display.screen)
      if hidden {
        closeTasks.removeValue(forKey: ObjectIdentifier(display.state))?.cancel()
        if display.panel.isVisible { display.panel.orderOut(nil) }
      } else if !display.panel.isVisible {
        display.panel.orderFrontRegardless()
      }
    }
    schedulePointerUpdate()
  }
  func shutdown() {
    endAnimationPreview(restore: false)
    displayTokens.removeAll()
    pointerTask?.cancel()
    pointerTask = nil
    closeTasks.values.forEach { $0.cancel() }
    closeTasks.removeAll()
    monitors.forEach { NSEvent.removeMonitor($0) }
    monitors.removeAll()
    observers.forEach { NotificationCenter.default.removeObserver($0) }
    observers.removeAll()
    workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
    workspaceObservers.removeAll()
    tokens.removeAll()
    if let hotKey {
      UnregisterEventHotKey(hotKey)
      self.hotKey = nil
    }
    if let eventHandler {
      RemoveEventHandler(eventHandler)
      self.eventHandler = nil
    }
    displays.forEach {
      $0.panel.contentView = nil
      $0.panel.close()
    }
    displays.removeAll()
  }
  private func isFullscreen(on screen: NSScreen) -> Bool {
    guard let app = NSWorkspace.shared.frontmostApplication,
      app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
      let windows = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
    else { return false }
    let screenBounds = CGDisplayBounds(
      (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        ?? CGMainDisplayID())
    return windows.contains { entry in
      guard entry[kCGWindowOwnerPID as String] as? Int == Int(app.processIdentifier),
        entry[kCGWindowLayer as String] as? Int == 0,
        let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
        let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary)
      else { return false }
      return abs(frame.minX - screenBounds.minX) < 2 && abs(frame.minY - screenBounds.minY) < 2
        && frame.width >= screenBounds.width - 2 && frame.height >= screenBounds.height - 2
    }
  }
  private func installHotKey() {
    var type = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let context = Unmanaged.passUnretained(self).toOpaque()
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, context in
        guard let context else { return noErr }
        let controller = Unmanaged<NotchPanelController>.fromOpaque(context).takeUnretainedValue()
        Task { @MainActor in controller.toggle() }
        return noErr
      }, 1, &type, context, &eventHandler)
    RegisterEventHotKey(
      UInt32(kVK_Space), UInt32(controlKey | optionKey),
      EventHotKeyID(signature: 0x4d4f_4d4f, id: 1), GetApplicationEventTarget(), 0, &hotKey)
  }
}
