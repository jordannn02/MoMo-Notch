import AppKit
import Combine
import Foundation
import NotchCore

enum UtilityTool: String, CaseIterable, Identifiable {
  case timer, notes, todos, mirror, prompter, shortcuts, terminal
  var id: String { rawValue }
  var title: String {
    switch self {
    case .timer: return "計時器"
    case .notes: return "筆記"
    case .todos: return "待辦事項"
    case .mirror: return "鏡子"
    case .prompter: return "提詞機"
    case .shortcuts: return "捷徑"
    case .terminal: return "指令"
    }
  }
  var icon: String {
    switch self {
    case .timer: return "timer"
    case .notes: return "note.text"
    case .todos: return "checklist"
    case .mirror: return "camera"
    case .prompter: return "text.alignleft"
    case .shortcuts: return "square.stack.3d.up"
    case .terminal: return "terminal"
    }
  }
}

enum TimerMode: String, CaseIterable, Identifiable {
  case countdown = "倒數"
  case stopwatch = "碼表"
  case pomodoro = "番茄鐘"
  var id: String { rawValue }
}

struct TodoItem: Codable, Identifiable, Sendable {
  var id = UUID()
  var title: String
  var done = false
}

@MainActor final class UtilityStore: ObservableObject {
  static let shared = UtilityStore()
  @Published var countdown = Countdown(duration: 600)
  @Published var stopwatch = Stopwatch()
  @Published var pomodoro = Pomodoro()
  @Published var timerMode: TimerMode = .countdown
  @Published private var clockNow = Date()
  @Published var timerInput = "10:00"
  @Published var timerSoundEnabled = AppPreferences.standard.object(forKey: "MoMoNotch.timerSoundEnabled") as? Bool ?? true {
    didSet { AppPreferences.standard.set(timerSoundEnabled, forKey: "MoMoNotch.timerSoundEnabled") }
  }
  @Published var timerBreakSelected = false
  @Published var timerFocusMinutes = 10
  @Published var timerBreakMinutes = 5
  @Published var timerMessage = ""
  @Published var notes = "" { didSet { if !applyingInitial { dirtyText.insert("notes.txt"); if loaded { scheduleTextSave(notes, name: "notes.txt") } } } }
  @Published var script = "" { didSet { if !applyingInitial { dirtyText.insert("prompter.txt"); if loaded { scheduleTextSave(script, name: "prompter.txt") } } } }
  @Published var todos: [TodoItem] = [] { didSet { if !applyingInitial { todosDirty = true; if loaded && !todosLoadFailed { saveTodos() } } } }
  @Published var storageError = ""
  @Published var shortcuts: [String] = []
  @Published var shortcutMessage = "按「重新整理」載入本機捷徑。"
  @Published var commandOutput = ""
  @Published var commandRunning = false
  private var tick: Timer?
  private let saveQueue = DispatchQueue(label: "MoMoNotch.utility-saves", qos: .utility)
  private var pendingSaves: [String: DispatchWorkItem] = [:]
  private var dirtyText: Set<String> = []
  private var loaded = false
  private var applyingInitial = false
  private var todosDirty = false
  private var todosLoadFailed = false
  private var process: OwnedProcessRunner?
  private var processID = UUID()
  private let directory: URL

  private struct InitialData: Sendable {
    var notes = ""
    var script = ""
    var todos: [TodoItem] = []
    var error: String?
    var todosFailed = false
  }
  nonisolated private static func readInitial(_ directory: URL) -> InitialData {
    var result = InitialData()
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      result.notes = (try? String(contentsOf: directory.appendingPathComponent("notes.txt"), encoding: .utf8)) ?? ""
      result.script = (try? String(contentsOf: directory.appendingPathComponent("prompter.txt"), encoding: .utf8)) ?? ""
      let todosURL = directory.appendingPathComponent("todos.json")
      if FileManager.default.fileExists(atPath: todosURL.path) {
        do { result.todos = try JSONDecoder().decode([TodoItem].self, from: Data(contentsOf: todosURL)) }
        catch { result.todosFailed = true; result.error = error.localizedDescription }
      }
    } catch { result.todosFailed = true; result.error = error.localizedDescription }
    return result
  }
  private init() {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
    directory = base.appendingPathComponent("MoMo Notch", isDirectory: true)
    let directory = self.directory
    saveQueue.async { [weak self] in
      let result = Self.readInitial(directory)
      Task { @MainActor in self?.finishLoading(result) }
    }
  }
  private func finishLoading(_ initial: InitialData) {
    guard !loaded else { return }
    applyingInitial = true
    if !dirtyText.contains("notes.txt") { notes = initial.notes }
    if !dirtyText.contains("prompter.txt") { script = initial.script }
    if todosDirty {
      let currentIDs = Set(todos.map(\.id))
      todos = initial.todos.filter { !currentIDs.contains($0.id) } + todos
    } else { todos = initial.todos }
    applyingInitial = false; loaded = true; todosLoadFailed = initial.todosFailed
    if let error = initial.error { storageError = "無法讀取本機資料：\(error)" }
    if dirtyText.contains("notes.txt") { scheduleTextSave(notes, name: "notes.txt") }
    if dirtyText.contains("prompter.txt") { scheduleTextSave(script, name: "prompter.txt") }
    if todosDirty && !todosLoadFailed { saveTodos() }
  }
  private func scheduleTextSave(_ value: String, name: String) {
    dirtyText.insert(name)
    pendingSaves[name]?.cancel()
    let url = directory.appendingPathComponent(name)
    let queue = saveQueue
    let work = DispatchWorkItem { [weak self] in
      queue.async {
        do { try value.write(to: url, atomically: true, encoding: .utf8) } catch {
          Task { @MainActor in self?.storageError = "儲存失敗：\(error.localizedDescription)" }
        }
      }
    }
    pendingSaves[name] = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
  }
  // Call from applicationWillTerminate. Serial ordering prevents older queued saves
  // from replacing the final snapshot, even when a debounce is still pending.
  func flushPendingSaves() {
    if !loaded {
      let directory = self.directory
      let initial = saveQueue.sync { Self.readInitial(directory) }
      finishLoading(initial)
    }
    pendingSaves.values.forEach { $0.cancel() }
    pendingSaves.removeAll()
    let snapshots = [("notes.txt", notes), ("prompter.txt", script)].filter {
      dirtyText.contains($0.0)
    }
    let directory = directory
    let errorMessage: String? = saveQueue.sync {
      for (name, value) in snapshots {
        do {
          try value.write(
            to: directory.appendingPathComponent(name), atomically: true, encoding: .utf8)
        } catch { return error.localizedDescription }
      }
      return nil
    }
    if let errorMessage { storageError = "儲存失敗：\(errorMessage)" } else { dirtyText.removeAll() }
  }
  private func updateTimerScheduling() {
    let active = countdown.isRunning || stopwatch.isRunning || pomodoro.isRunning
    guard active else {
      tick?.invalidate()
      tick = nil
      return
    }
    guard tick == nil else { return }
    clockNow = Date()
    let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.timerDidTick() }
    }
    timer.tolerance = 0.1
    RunLoop.main.add(timer, forMode: .common)
    tick = timer
  }
  private func timerDidTick() {
    clockNow = Date()
    if countdown.isRunning && countdown.update(at: clockNow) {
      if timerSoundEnabled { NSSound.beep() }
      timerMessage = "倒數時間到！"
    }
    if pomodoro.isRunning && pomodoro.update(at: clockNow) {
      if timerSoundEnabled { NSSound.beep() }
      timerMessage = pomodoro.phase == .focus ? "休息結束，開始專注。" : "專注時間結束，開始休息。"
    }
    updateTimerScheduling()
  }
  private func saveTodos() {
    let values = todos, url = directory.appendingPathComponent("todos.json")
    saveQueue.async { [weak self] in
      do { try JSONEncoder().encode(values).write(to: url, options: .atomic) }
      catch { Task { @MainActor in self?.storageError = "儲存失敗：\(error.localizedDescription)" } }
    }
  }
  func addTodo(_ title: String) {
    let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !value.isEmpty else { return }
    todos.append(TodoItem(title: value))
  }
  func toggleTodo(_ id: UUID) {
    if let index = todos.firstIndex(where: { $0.id == id }) { todos[index].done.toggle() }
  }
  func deleteTodo(_ id: UUID) { todos.removeAll { $0.id == id } }
  func setTimer() {
    let parts = timerInput.trimmingCharacters(in: .whitespacesAndNewlines).split(
      separator: ":", omittingEmptySubsequences: false)
    let seconds: Int?
    if parts.count == 1, let minutes = Int(parts[0]), (0...10080).contains(minutes) {
      seconds = minutes * 60
    } else if parts.count == 2, let minutes = Int(parts[0]), let rest = Int(parts[1]),
      (0...10080).contains(minutes), (0..<60).contains(rest)
    {
      seconds = minutes * 60 + rest
    } else {
      seconds = nil
    }
    guard let seconds, seconds > 0 else {
      timerMessage = "請輸入分鐘或分:秒，例如 5 或 5:30。"
      return
    }
    countdown.reset(duration: TimeInterval(seconds))
    timerMessage = ""
    updateTimerScheduling()
  }
  func toggleTimer() {
    if countdown.isRunning {
      countdown.pause()
    } else {
      countdown.start()
      timerMessage = countdown.remaining == 0 ? "請先重設時間。" : ""
    }
    updateTimerScheduling()
  }
  func resetTimer() {
    countdown.reset()
    timerMessage = ""
    updateTimerScheduling()
  }
  func startStopwatch() {
    // Original startStopwatch resets then stores a live start timestamp immediately.
    stopwatch.reset()
    timerMode = .stopwatch
    clockNow = Date()
    stopwatch.start(at: clockNow)
    updateTimerScheduling()
  }
  func stopStopwatch() {
    stopwatch.reset()
    timerMode = .countdown
    clockNow = Date()
    updateTimerScheduling()
  }
  func toggleSelectedTimer() {
    switch timerMode {
    case .countdown: toggleTimer()
    case .stopwatch:
      if stopwatch.isRunning { stopwatch.pause() } else { stopwatch.start() }
    case .pomodoro:
      if pomodoro.isRunning { pomodoro.pause() } else { pomodoro.start() }
    }
    updateTimerScheduling()
  }
  func resetSelectedTimer() {
    switch timerMode {
    case .countdown: resetTimer()
    case .stopwatch: stopwatch.reset()
    case .pomodoro: pomodoro.reset()
    }
    timerMessage = ""
    updateTimerScheduling()
  }
  var selectedTimerRunning: Bool {
    switch timerMode {
    case .countdown: return countdown.isRunning
    case .stopwatch: return stopwatch.isRunning
    case .pomodoro: return pomodoro.isRunning
    }
  }
  var timerDisplay: String {
    let seconds: TimeInterval
    switch timerMode {
    case .countdown: seconds = countdown.remaining
    case .stopwatch: seconds = floor(stopwatch.value(at: clockNow))
    case .pomodoro: seconds = pomodoro.remaining
    }
    let total = Int(ceil(seconds))
    return String(format: "%02d:%02d", total / 60, total % 60)
  }
  func exportNotes() {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "筆記.txt"
    panel.allowedContentTypes = [.plainText]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do { try notes.write(to: url, atomically: true, encoding: .utf8) } catch {
      storageError = "匯出失敗：\(error.localizedDescription)"
    }
  }
  func refreshShortcuts() {
    #if DEBUG
    if ClickTestFixtures.enabled {
      shortcuts = ["MoMo Click Test"]
      shortcutMessage = "Synthetic shortcut ready"
      return
    }
    #endif
    shortcutMessage = "載入中…"
    DispatchQueue.global(qos: .userInitiated).async {
      let task = Process()
      task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
      task.arguments = ["list"]
      let pipe = Pipe()
      task.standardOutput = pipe
      task.standardError = pipe
      do {
        try task.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        let text = String(data: data, encoding: .utf8) ?? ""
        let status = task.terminationStatus
        Task { @MainActor in
          if status == 0 {
            self.shortcuts = text.components(separatedBy: .newlines).filter { !$0.isEmpty }
            self.shortcutMessage = self.shortcuts.isEmpty ? "找不到捷徑。" : "選擇捷徑以執行。"
          } else {
            self.shortcutMessage = "載入失敗：\(text)"
          }
        }
      } catch { Task { @MainActor in self.shortcutMessage = "載入失敗：\(error.localizedDescription)" } }
    }
  }
  func runShortcut(_ name: String) {
    #if DEBUG
    if ClickTestFixtures.enabled {
      guard name == "MoMo Click Test" else { return }
      commandRunning = false
      commandOutput = "Synthetic shortcut completed successfully."
      shortcutMessage = "Synthetic shortcut completed successfully."
      return
    }
    #endif
    guard !commandRunning else {
      shortcutMessage = "已有指令執行中。"
      return
    }
    shortcutMessage = "正在執行「\(name)」；結果顯示於指令工具。"
    run(executable: "/usr/bin/shortcuts", arguments: ["run", name])
  }
  func runCommand(_ command: String) {
    guard !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    run(executable: "/bin/zsh", arguments: ["-c", command])
  }
  private func run(executable: String, arguments: [String]) {
    guard !commandRunning else { return }
    let id = UUID()
    processID = id
    commandOutput = ""
    commandRunning = true
    let task = OwnedProcessRunner(
      executable: URL(fileURLWithPath: executable), arguments: arguments,
      onOutput: { [weak self] output in
        guard let self, self.processID == id else { return }
        let chunk = output.replacingOccurrences(
          of: "\u{001B}\\[[0-?]*[ -/]*[@-~]", with: "", options: .regularExpression)
        self.commandOutput += chunk
        if self.commandOutput.count > 200_000 {
          self.commandOutput = String(self.commandOutput.suffix(150_000))
        }
      },
      onExit: { [weak self] status in
        guard let self, self.processID == id else { return }
        self.commandRunning = false
        self.process = nil
        self.commandOutput += "\n[結束碼：\(status)]\n"
      })
    process = task
    do { try task.run() } catch {
      commandRunning = false
      process = nil
      commandOutput = "無法執行：\(error.localizedDescription)"
    }
  }
  func cancelCommand() { process?.cancel() }
}

// BEGIN PROMPTER PLAYBACK: independently testable monotonic countdown and scroll lifecycle.
@MainActor
final class PrompterPlaybackController: ObservableObject {
  enum Phase: Equatable { case idle, countingDown, reading, paused, finished }
  @Published private(set) var phase: Phase = .idle
  @Published private(set) var countdown = 0
  @Published private(set) var offset = 0.0
  var speedMultiplier = 1.0
  private(set) var maximumOffset = 0.0
  private let now: () -> TimeInterval
  private let automaticTicks: Bool
  private var countdownDeadline = 0.0
  private var lastTick = 0.0
  private var ticker: Timer?
  var isTicking: Bool { ticker != nil }
  var progress: Double { maximumOffset > 0 ? min(1, offset / maximumOffset) : 0 }

  init(now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }, automaticTicks: Bool = true) {
    self.now = now
    self.automaticTicks = automaticTicks
  }
  deinit { ticker?.invalidate() }

  func configure(contentHeight: Double, viewportHeight: Double) {
    maximumOffset = max(0, contentHeight + viewportHeight * 0.35)
  }
  func start(hasScript: Bool) {
    guard hasScript else { return }
    let instant = now()
    if phase == .paused {
      phase = .reading
      lastTick = instant
    } else {
      offset = 0
      countdown = 3
      countdownDeadline = instant + 3
      phase = .countingDown
    }
    installTicker()
  }
  func pause() {
    if phase == .countingDown { reset(); return }
    guard phase == .reading else { return }
    phase = .paused
    stopTicker()
  }
  func reset() {
    stopTicker()
    phase = .idle
    countdown = 0
    countdownDeadline = 0
    lastTick = 0
    offset = 0
  }
  // Leaving the workspace fully cancels a countdown; no delayed callback can restart reading.
  func release() { reset() }

  func advance() {
    let instant = now()
    if phase == .countingDown {
      countdown = max(0, Int(ceil(countdownDeadline - instant)))
      if instant >= countdownDeadline {
        countdown = 0
        phase = .reading
        lastTick = instant
      }
      return
    }
    guard phase == .reading else { return }
    let elapsed = min(0.2, max(0, instant - lastTick))
    lastTick = instant
    offset += elapsed * 30 * min(3, max(0.25, speedMultiplier))
    if maximumOffset > 0 && offset >= maximumOffset {
      offset = maximumOffset
      phase = .finished
      stopTicker()
    }
  }
  private func installTicker() {
    guard automaticTicks, ticker == nil else { return }
    let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
      Task { @MainActor [weak self] in self?.advance() }
    }
    timer.tolerance = 0.005
    RunLoop.main.add(timer, forMode: .common)
    ticker = timer
  }
  private func stopTicker() {
    ticker?.invalidate()
    ticker = nil
  }
}
// END PROMPTER PLAYBACK
