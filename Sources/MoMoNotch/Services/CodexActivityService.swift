import AppKit
import Combine
import Foundation

struct CodexActivityItem: Identifiable, Sendable, Equatable {
  let id: String
  let text: String
  var completed: Bool
  let isMessage: Bool
}
struct CodexActivitySnapshot: Sendable, Equatable {
  var project = "本機工作階段"
  var provider = "Codex"
  var items: [CodexActivityItem] = []
  var message = ""
  var inputTokens = 0
  var outputTokens = 0
  var primaryUsage: Double?
  var secondaryUsage: Double?
  var active = false
  var foundSession = false
}

// Serial queue only. Never opens credentials, displays reasoning, or writes logs.
final class CodexActivityReader: @unchecked Sendable {
  private let directory: URL
  private var lastURL: URL?
  private var lastSize: Int64 = -1
  private var lastDate = Date.distantPast
  private var cached = CodexActivitySnapshot()
  private var cachedActive = false
  private var cachedMetadata: Metadata?
  init(directory: URL? = nil) {
    let base = ProcessInfo.processInfo.environment["CODEX_HOME"].map {
      URL(fileURLWithPath: $0, isDirectory: true)
    } ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex", isDirectory: true)
    self.directory = directory ?? base.appendingPathComponent("sessions", isDirectory: true)
  }
  func read(now: Date = Date()) -> CodexActivitySnapshot {
    let manager = FileManager.default
    var candidates: [(url: URL, date: Date, size: Int64)] = []
    for offset in 0...1 {
      guard let date = Calendar.current.date(byAdding: .day, value: -offset, to: now) else { continue }
      let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
      guard let year = c.year, let month = c.month, let day = c.day else { continue }
      let folder = directory.appendingPathComponent(String(format: "%04d/%02d/%02d", year, month, day), isDirectory: true)
      let urls = (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey], options: [.skipsHiddenFiles])) ?? []
      for url in urls where url.pathExtension == "jsonl" {
        guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
              let modified = values.contentModificationDate else { continue }
        candidates.append((url, modified, Int64(values.fileSize ?? 0)))
      }
    }
    candidates.sort { $0.date > $1.date }
    var selected: (url: URL, date: Date, size: Int64, metadata: Metadata)?
    var fallback: (url: URL, date: Date, size: Int64, metadata: Metadata)?
    for candidate in candidates.prefix(200) {
      // Previously identified parent: avoid repeatedly parsing its potentially large metadata.
      let unchanged = candidate.url == lastURL && candidate.date == lastDate && candidate.size == lastSize
      if unchanged, let metadata = cachedMetadata, !metadata.isSubagent {
        var result = cached
        result.active = cachedActive && now.timeIntervalSince(candidate.date) < 300
        return result
      }
      guard let metadata = (unchanged ? cachedMetadata : Self.metadata(at: candidate.url)) else { continue }
      let value = (candidate.url, candidate.date, candidate.size, metadata)
      if metadata.isSubagent { if fallback == nil { fallback = value } }
      else { selected = value; break }
    }
    guard let latest = selected ?? fallback else { return CodexActivitySnapshot() }
    if latest.url == lastURL && latest.date == lastDate && latest.size == lastSize {
      var result = cached; result.active = cachedActive && now.timeIntervalSince(latest.date) < 300
      return result
    }
    guard let handle = try? FileHandle(forReadingFrom: latest.url) else { return CodexActivitySnapshot() }
    defer { try? handle.close() }
    let start = UInt64(max(0, latest.size - 384 * 1024))
    do { try handle.seek(toOffset: start) } catch { return CodexActivitySnapshot() }
    guard let data = try? handle.read(upToCount: 384 * 1024) else { return CodexActivitySnapshot() }
    let parsed = Self.parse(data: data, startsMidFile: start > 0)
    lastURL = latest.url; lastDate = latest.date; lastSize = latest.size
    cached = parsed; cachedActive = parsed.active; cachedMetadata = latest.metadata
    var result = parsed
    result.active = parsed.active && now.timeIntervalSince(latest.date) < 300
    return result
  }
  private struct Metadata {
    let isSubagent: Bool
  }
  private static func metadata(at url: URL) -> Metadata? {
    guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
    defer { try? handle.close() }
    var line = Data()
    // Instructions can make the first line much larger than 16 KiB. Reject oversized
    // or incomplete metadata rather than misclassify a child as a parent.
    while line.count < 16 * 1024 * 1024 {
      guard let chunk = try? handle.read(upToCount: 16 * 1024), !chunk.isEmpty else { return nil }
      if let newline = chunk.firstIndex(of: 10) {
        line.append(chunk[..<newline]); break
      }
      line.append(chunk)
    }
    guard line.count < 16 * 1024 * 1024,
          let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
          object["type"] as? String == "session_meta", let payload = object["payload"] as? [String: Any],
          let source = payload["source"] else { return nil }
    let subagent = (source as? [String: Any])?["subagent"] != nil || payload["parent_thread_id"] != nil
    return Metadata(isSubagent: subagent)
  }
  static func parse(data: Data, startsMidFile: Bool = false) -> CodexActivitySnapshot {
    var result = CodexActivitySnapshot()
    result.foundSession = true
    var indexes: [String: Int] = [:]
    var taskActive = false
    var lines = String(decoding: data, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: true)
    if startsMidFile && !lines.isEmpty { lines.removeFirst() }
    for (index, line) in lines.enumerated() {
      guard let json = line.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
            let type = object["type"] as? String,
            let payload = object["payload"] as? [String: Any],
            let kind = payload["type"] as? String else { continue }
      if type == "response_item" && (kind == "function_call" || kind == "custom_tool_call") {
        let id = payload["call_id"] as? String ?? "tool-\(index)"
        let name = toolLabel(payload["name"] as? String ?? "")
        // Never copy tool input or output into the UI model. Credentials can
        // appear without labels in command arguments.
        let summary = name
        if let existing = indexes[id] { result.items[existing] = .init(id: result.items[existing].id, text: summary, completed: false, isMessage: false) }
        else { indexes[id] = result.items.count; result.items.append(.init(id: "activity-\(index)", text: summary, completed: false, isMessage: false)) }
      } else if type == "response_item" && (kind == "function_call_output" || kind == "custom_tool_call_output") {
        if let id = payload["call_id"] as? String, let i = indexes[id] { result.items[i].completed = true }
      } else if type == "response_item" && kind == "message", payload["role"] as? String == "assistant",
                let channel = payload["channel"] as? String, ["commentary", "final"].contains(channel) {
        // Do not copy conversation text into the model, even for public phases.
        result.message = channel == "final" ? "已完成回覆" : "正在處理"
      } else if type == "event_msg" && kind == "agent_message",
                let phase = payload["phase"] as? String, ["commentary", "final"].contains(phase) {
        result.message = phase == "final" ? "已完成回覆" : "正在處理"
      } else if type == "event_msg" && kind == "task_started" { taskActive = true }
      else if type == "event_msg" && kind == "task_complete" { taskActive = false }
      else if type == "event_msg" && kind == "token_count" {
        if let info = payload["info"] as? [String: Any], let usage = info["total_token_usage"] as? [String: Any] {
          result.inputTokens = (usage["input_tokens"] as? NSNumber)?.intValue ?? 0
          result.outputTokens = (usage["output_tokens"] as? NSNumber)?.intValue ?? 0
        }
        if let limits = payload["rate_limits"] as? [String: Any] {
          result.primaryUsage = ((limits["primary"] as? [String: Any])?["used_percent"] as? NSNumber)?.doubleValue
          result.secondaryUsage = ((limits["secondary"] as? [String: Any])?["used_percent"] as? NSNumber)?.doubleValue
        }
      }
    }
    result.active = taskActive || result.items.contains { !$0.completed }
    result.items = Array(result.items.suffix(40))
    return result
  }
  private static func toolLabel(_ name: String) -> String {
    // Exact allowlist only: no raw names, arguments, paths or conversation text.
    switch name {
    case "exec", "functions.exec", "exec_command", "tools.exec_command", "write_stdin": return "執行"
    case "apply_patch", "tools.apply_patch": return "編輯"
    case "search", "web.search": return "搜尋"
    default: return "工具"
    }
  }

}

@MainActor
final class CodexActivityService: ObservableObject {
  static let shared = CodexActivityService()
  @Published private(set) var snapshot = CodexActivitySnapshot()
  private let reader: CodexActivityReader
  private let queue = DispatchQueue(label: "MoMoNotch.codexActivity", qos: .utility)
  private var timer: Timer?
  private var generation = 0
  private var querying = false
  private var consumers = 0
  init(reader: CodexActivityReader = CodexActivityReader()) { self.reader = reader }
  func acquire() {
    consumers += 1
    guard timer == nil else { return }
    generation += 1
    refresh()
    let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in Task { @MainActor in self?.refresh() } }
    RunLoop.main.add(timer, forMode: .common); self.timer = timer
  }
  func release() {
    consumers = max(0, consumers - 1)
    guard consumers == 0 else { return }
    timer?.invalidate(); timer = nil; generation += 1
  }
  private func refresh() {
    #if DEBUG
    if ClickTestFixtures.enabled {
      var fixture = CodexActivitySnapshot()
      fixture.foundSession = true
      fixture.items = [CodexActivityItem(id: "fixture", text: "Synthetic tool completed", completed: true, isMessage: false)]
      fixture.inputTokens = 120
      fixture.outputTokens = 40
      fixture.primaryUsage = 12
      fixture.secondaryUsage = 8
      snapshot = fixture
      return
    }
    #endif
    guard consumers > 0, !querying else { return }
    querying = true
    let token = generation, reader = self.reader
    queue.async { [weak self] in
      let result = reader.read()
      Task { @MainActor in
        guard let self else { return }
        self.querying = false
        guard token == self.generation, self.consumers > 0 else {
          // A new consumer may have arrived while the old request was running.
          if self.consumers > 0 { self.refresh() }
          return
        }
        if self.snapshot != result { self.snapshot = result }
      }
    }
  }
}
