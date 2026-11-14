import AppKit
import Combine

private struct MediaSnapshot: Sendable {
  var source = ""
  var title = ""
  var artist = ""
  var playing = false
  var elapsed = 0.0
  var duration = 0.0
  var artworkData: Data?
  var artworkURL: URL?
}

// Only accessed on MediaService's private serial queue.
private final class MediaWorker: @unchecked Sendable {
  var denied: Set<String> = []
  func run(_ script: String, app: String) -> String? {
    guard !denied.contains(app) else { return nil }
    var error: NSDictionary?
    let result = NSAppleScript(source: script)?.executeAndReturnError(&error)
    if let number = error?[NSAppleScript.errorNumber] as? Int, number == -1743 || number == -1744 {
      denied.insert(app)
    }
    return error == nil ? result?.stringValue : nil
  }
  func activeApp(_ source: String) -> String? {
    let candidates = [("Music", "com.apple.Music"), ("Spotify", "com.spotify.client")]
      .filter {
        !NSRunningApplication.runningApplications(withBundleIdentifier: $0.1).isEmpty
          && !denied.contains($0.0)
      }
    let states = candidates.compactMap { app, _ -> (String, String)? in
      guard let state = run("tell application \"\(app)\" to get player state as text", app: app)
      else { return nil }
      return (app, state)
    }
    if let playing = states.first(where: { $0.1 == "playing" && $0.0 == source })
      ?? states.first(where: { $0.1 == "playing" })
    {
      return playing.0
    }
    return states.first(where: { $0.0 == source })?.0 ?? states.first?.0
  }
  func snapshot(source: String, artworkKey: String) -> MediaSnapshot {
    guard let app = activeApp(source) else { return MediaSnapshot() }
    var result = MediaSnapshot()
    result.source = app
    let script = """
      tell application "\(app)"
          if player state is stopped then return ""
          set d to duration of current track
          \(app == "Spotify" ? "set d to d / 1000" : "")
          return (name of current track as text) & ASCII character 30 & (artist of current track as text) & ASCII character 30 & (player state as text) & ASCII character 30 & (player position as text) & ASCII character 30 & (d as text)
      end tell
      """
    guard let output = run(script, app: app), !output.isEmpty else { return result }
    let parts = output.components(separatedBy: "\u{1e}")
    guard parts.count == 5 else { return result }
    result.title = parts[0]
    result.artist = parts[1]
    result.playing = parts[2] == "playing"
    result.elapsed = Double(parts[3]) ?? 0
    result.duration = Double(parts[4]) ?? 0
    let key = "\(app)|\(result.title)|\(result.artist)"
    guard key != artworkKey else { return result }
    if app == "Music" {
      var error: NSDictionary?
      let descriptor = NSAppleScript(
        source: "tell application \"Music\" to get raw data of artwork 1 of current track")?
        .executeAndReturnError(&error)
      if error == nil { result.artworkData = descriptor?.data }
    } else if let text = run(
      "tell application \"Spotify\" to get artwork url of current track", app: app),
      let url = URL(string: text), url.scheme == "https"
    {
      result.artworkURL = url
    }
    return result
  }
}

@MainActor
final class MediaService: ObservableObject {
  static let shared = MediaService()
  @Published var title = ""
  @Published var artist = ""
  @Published var isPlaying = false
  @Published var elapsed: Double = 0
  @Published var duration: Double = 0
  @Published var artwork: NSImage?
  @Published var source = ""
  private var timer: Timer?
  private var connected = false
  private var artworkKey = ""
  private let worker = MediaWorker()
  private let queue = DispatchQueue(label: "MoMoNotch.media", qos: .utility)
  private var refreshInFlight = false
  private var refreshPending = false

  #if DEBUG
  private var fixtureTrack = 1
  private func showFixtureTrack() {
    connected = true
    source = "Synthetic Media"
    title = "Synthetic Track \(fixtureTrack)"
    artist = "MoMo Click Test"
    duration = 180
    elapsed = 0
    artwork = nil
  }
  #endif
  func start() {
    #if DEBUG
    if ClickTestFixtures.enabled { showFixtureTrack(); return }
    #endif
    if connected { refresh() }
  }
  func connect() {
    #if DEBUG
    if ClickTestFixtures.enabled { showFixtureTrack(); return }
    #endif
    connected = true
    let worker = self.worker
    queue.async { worker.denied.removeAll() }
    refresh()
    guard timer == nil else { return }
    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.refresh() }
    }
  }
  func togglePlayback() {
    #if DEBUG
    if ClickTestFixtures.enabled { isPlaying.toggle(); return }
    #endif
    command("playpause")
  }
  func previous() {
    #if DEBUG
    if ClickTestFixtures.enabled { fixtureTrack = fixtureTrack == 1 ? 2 : fixtureTrack - 1; showFixtureTrack(); return }
    #endif
    command("previous track")
  }
  func next() {
    #if DEBUG
    if ClickTestFixtures.enabled { fixtureTrack += 1; showFixtureTrack(); return }
    #endif
    command("next track")
  }
  func seek(to seconds: Double) {
    guard seconds.isFinite else { return }
    let value = max(0, duration > 0 ? min(seconds, duration) : seconds)
    #if DEBUG
    if ClickTestFixtures.enabled { elapsed = value; return }
    #endif
    command("set player position to \(value)")
  }
  private func command(_ action: String) {
    guard connected else { return }
    let worker = self.worker
    let source = self.source
    queue.async { [weak self] in
      if let app = worker.activeApp(source) {
        _ = worker.run("tell application \"\(app)\" to \(action)", app: app)
      }
      Task { @MainActor in self?.refresh() }
    }
  }
  private func refresh() {
    guard connected else { return }
    if refreshInFlight {
      refreshPending = true
      return
    }
    refreshInFlight = true
    let worker = self.worker
    let source = self.source
    let key = self.artworkKey
    queue.async { [weak self] in
      let snapshot = worker.snapshot(source: source, artworkKey: key)
      Task { @MainActor in
        guard let self else { return }
        self.apply(snapshot)
        self.refreshInFlight = false
        if self.refreshPending {
          self.refreshPending = false
          self.refresh()
        }
      }
    }
  }
  private func apply(_ snapshot: MediaSnapshot) {
    if title != snapshot.title { title = snapshot.title }
    if artist != snapshot.artist { artist = snapshot.artist }
    if isPlaying != snapshot.playing { isPlaying = snapshot.playing }
    if elapsed != snapshot.elapsed { elapsed = snapshot.elapsed }
    if duration != snapshot.duration { duration = snapshot.duration }
    if source != snapshot.source { source = snapshot.source }
    guard !snapshot.title.isEmpty else {
      artworkKey = ""
      if artwork != nil { artwork = nil }
      return
    }
    let key = "\(snapshot.source)|\(snapshot.title)|\(snapshot.artist)"
    guard key != artworkKey else { return }
    artworkKey = key
    artwork = snapshot.artworkData.flatMap(NSImage.init(data:))
    if let url = snapshot.artworkURL {
      Task { [weak self] in
        guard let (data, _) = try? await URLSession.shared.data(from: url),
          data.count <= 10_000_000,
          let image = NSImage(data: data), let self, self.artworkKey == key
        else { return }
        self.artwork = image
      }
    }
  }
}
