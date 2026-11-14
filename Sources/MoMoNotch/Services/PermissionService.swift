import AppKit
import AVFoundation
import Carbon
import Combine
import EventKit

@MainActor
final class PermissionService: ObservableObject {
  static let shared = PermissionService()
  @Published private(set) var camera = "尚未要求"
  @Published private(set) var calendar = "尚未要求"
  @Published private(set) var music = "檢查中"
  @Published private(set) var spotify = "檢查中"
  @Published private(set) var requesting = false
  @Published private(set) var currentRequest = ""
  let hasMusic: Bool
  let hasSpotify: Bool
  private let eventStore = EKEventStore()
  private var refreshGeneration = 0
  private var observer: NSObjectProtocol?

  private init() {
    hasMusic = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Music") != nil
    hasSpotify = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") != nil
    observer = NotificationCenter.default.addObserver(
      forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in
      Task { @MainActor in self?.refresh() }
    }
    refresh()
  }

  func refresh() {
    camera = Self.videoStatus(AVCaptureDevice.authorizationStatus(for: .video))
    calendar = Self.calendarStatus(EKEventStore.authorizationStatus(for: .event))
    CalendarService.shared.refreshAuthorization()
    refreshGeneration += 1
    let generation = refreshGeneration
    let musicInstalled = hasMusic
    let spotifyInstalled = hasSpotify
    Task {
      let states = await Task.detached(priority: .utility) {
        (
          musicInstalled ? Self.automationStatus("com.apple.Music", prompt: false) : nil,
          spotifyInstalled ? Self.automationStatus("com.spotify.client", prompt: false) : nil
        )
      }.value
      guard generation == refreshGeneration else { return }
      music = states.0.map(Self.automationDescription) ?? "未安裝"
      spotify = states.1.map(Self.automationDescription) ?? "未安裝"
    }
  }

  func requestAll() { request([.camera, .calendar, .music, .spotify]) }
  func requestCamera() { request([.camera]) }
  func requestCalendar() { request([.calendar]) }
  func requestMusic() { request([.music]) }
  func requestSpotify() { request([.spotify]) }

  private enum Permission { case camera, calendar, music, spotify }
  private func request(_ permissions: [Permission]) {
    guard !requesting else { return }
    requesting = true
    Task {
      for permission in permissions {
        switch permission {
        case .camera:
          currentRequest = "相機"
          if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .video)
          }
        case .calendar:
          currentRequest = "行事曆"
          let status = EKEventStore.authorizationStatus(for: .event)
          if status == .notDetermined || status == .writeOnly {
            do { _ = try await eventStore.requestFullAccessToEvents() }
            catch { NSLog("MoMoNotch calendar permission: %@", error.localizedDescription) }
          }
        case .music:
          if hasMusic {
            currentRequest = "Apple Music 自動化"
            music = Self.automationDescription(await requestAutomation("com.apple.Music"))
          }
        case .spotify:
          if hasSpotify {
            currentRequest = "Spotify 自動化"
            spotify = Self.automationDescription(await requestAutomation("com.spotify.client"))
          }
        }
        refresh()
      }
      currentRequest = ""
      requesting = false
      refresh()
    }
  }

  private func requestAutomation(_ bundleID: String) async -> OSStatus {
    if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty,
      let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    {
      let configuration = NSWorkspace.OpenConfiguration()
      configuration.activates = false
      configuration.hides = true
      do { _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration) }
      catch { return OSStatus(procNotFound) }
    }
    return await Task.detached(priority: .userInitiated) {
      Self.automationStatus(bundleID, prompt: true)
    }.value
  }

  func openPrivacy(_ category: String) {
    guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(category)") else { return }
    NSWorkspace.shared.open(url)
  }

  private nonisolated static func automationStatus(_ bundleID: String, prompt: Bool) -> OSStatus {
    var target = AEAddressDesc()
    let result = bundleID.utf8CString.withUnsafeBytes { bytes in
      AECreateDesc(DescType(typeApplicationBundleID), bytes.baseAddress, bytes.count - 1, &target)
    }
    guard result == noErr else { return OSStatus(result) }
    defer { AEDisposeDesc(&target) }
    return AEDeterminePermissionToAutomateTarget(
      &target, AEEventClass(typeWildCard), AEEventID(typeWildCard), prompt)
  }
  private nonisolated static func automationDescription(_ status: OSStatus) -> String {
    switch status {
    case noErr: return "已允許"
    case -1743: return "已拒絕"
    case -1744: return "尚未要求"
    case -600: return "尚未啟動"
    default: return "無法確認（\(status)）"
    }
  }
  private static func videoStatus(_ status: AVAuthorizationStatus) -> String {
    switch status {
    case .authorized: return "已允許"
    case .denied: return "已拒絕"
    case .restricted: return "受限制"
    case .notDetermined: return "尚未要求"
    @unknown default: return "無法確認"
    }
  }
  private static func calendarStatus(_ status: EKAuthorizationStatus) -> String {
    switch status {
    case .fullAccess: return "已允許"
    case .denied: return "已拒絕"
    case .restricted: return "受限制"
    case .writeOnly: return "僅允許寫入"
    case .notDetermined: return "尚未要求"
    @unknown default: return "無法確認"
    }
  }
}
