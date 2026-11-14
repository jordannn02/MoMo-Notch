import AppKit
import Combine
import PDFKit

struct DownloadItem: Identifiable {
  let id: UUID
  let name: String
  var progress: Double
  var state: String
  var url: URL?
}

// URLSession's temporary download disappears when its delegate returns, so the
// delegate first moves it into a private temporary directory synchronously.
private final class DownloadDelegate: NSObject, URLSessionDownloadDelegate {
  let progress: (Int, Double) -> Void
  let finished: (Int, Result<(URL, String), Error>) -> Void
  init(
    progress: @escaping (Int, Double) -> Void,
    finished: @escaping (Int, Result<(URL, String), Error>) -> Void
  ) {
    self.progress = progress
    self.finished = finished
  }
  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
  ) {
    guard totalBytesExpectedToWrite > 0 else { return }
    progress(
      downloadTask.taskIdentifier,
      min(1, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
  }
  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    do {
      if let response = downloadTask.response as? HTTPURLResponse,
        !(200...299).contains(response.statusCode)
      {
        throw NSError(
          domain: "MoMoNotch", code: response.statusCode,
          userInfo: [NSLocalizedDescriptionKey: "HTTP \(response.statusCode)"])
      }
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
        "MoMoNotch-\(UUID().uuidString)", isDirectory: true)
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      let staged = directory.appendingPathComponent("download")
      try FileManager.default.moveItem(at: location, to: staged)
      finished(
        downloadTask.taskIdentifier,
        .success((staged, downloadTask.response?.suggestedFilename ?? "download")))
    } catch { finished(downloadTask.taskIdentifier, .failure(error)) }
  }
  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    if let error { finished(task.taskIdentifier, .failure(error)) }
  }
}

@MainActor
final class FileToolsService: ObservableObject {
  static let shared = FileToolsService()
  @Published private(set) var downloads: [DownloadItem] = []
  @Published var error: String?
  @Published private(set) var isBusy = false
  @Published private(set) var conversionMessage: String?
  private let conversionQueue = DispatchQueue(
    label: "MoMoNotch.image-conversion", qos: .userInitiated)
  private var tasks: [UUID: URLSessionDownloadTask] = [:]
  private var taskIDs: [Int: UUID] = [:]
  private var processes: [UUID: OwnedProcessRunner] = [:]
  private var cancellingVideos: Set<UUID> = []
  private var processDirectories: [UUID: URL] = [:]
  private var converting = false
  private lazy var delegate = DownloadDelegate(
    progress: { [weak self] task, value in
      Task { @MainActor in self?.updateProgress(task, value) }
    },
    finished: { [weak self] task, result in
      Task { @MainActor in self?.finishDownload(task, result) }
    })
  private lazy var session = URLSession(
    configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
  private init() {}

  var availableVideoTools: Bool { videoToolURL() != nil }
  func download(_ input: String) {
    error = nil
    guard let url = URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
      let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
      let host = url.host, !host.isEmpty
    else {
      error = "請輸入有效的 HTTP 或 HTTPS 網址。"
      return
    }
    let id = UUID()
    if isYouTube(host) {
      startVideo(url, id: id)
      return
    }
    let name = url.lastPathComponent.isEmpty ? host : url.lastPathComponent
    downloads.insert(DownloadItem(id: id, name: name, progress: 0, state: "下載中", url: nil), at: 0)
    let task = session.downloadTask(with: url)
    tasks[id] = task
    taskIDs[task.taskIdentifier] = id
    refreshBusy()
    task.resume()
  }
  func cancelDownload(_ id: UUID) {
    guard tasks[id] != nil || processes[id] != nil else { return }
    if let task = tasks.removeValue(forKey: id) {
      taskIDs.removeValue(forKey: task.taskIdentifier)
      task.cancel()
    }
    if let process = processes[id] {
      cancellingVideos.insert(id)
      setState(id, "正在取消", nil)
      process.cancel()
    } else {
      setState(id, "已取消", nil)
    }
    refreshBusy()
  }
  func clearConversionMessage() { conversionMessage = nil }
  func convertImages(_ urls: [URL], format: String) {
    guard !converting else { return }
    error = nil
    conversionMessage = nil
    let normalized = format.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    guard ["png", "jpeg", "jpg", "pdf"].contains(normalized) else {
      error = "支援 PNG、JPEG 或 PDF 格式。"
      return
    }
    guard !urls.isEmpty else {
      error = "請選擇要轉換的圖片。"
      return
    }
    converting = true
    refreshBusy()
    conversionQueue.async { [weak self] in
      let failures = Self.performConversion(urls, format: normalized)
      Task { @MainActor in
        guard let self else { return }
        self.converting = false
        self.refreshBusy()
        if failures.isEmpty {
          self.conversionMessage = "已轉換 \(urls.count) 張圖片。"
        } else {
          self.error = failures.joined(separator: "\n")
        }
      }
    }
  }
  nonisolated private static func performConversion(_ urls: [URL], format normalized: String)
    -> [String]
  {
    var failures: [String] = []
    for url in urls {
      let allowed = url.startAccessingSecurityScopedResource()
      defer { if allowed { url.stopAccessingSecurityScopedResource() } }
      do {
        guard let image = NSImage(contentsOf: url) else { throw Self.message("無法讀取圖片") }
        let ext = normalized == "jpg" ? "jpeg" : normalized
        let data: Data
        if ext == "pdf" {
          guard let page = PDFPage(image: image) else { throw Self.message("無法建立 PDF 頁面") }
          let document = PDFDocument()
          document.insert(page, at: 0)
          guard let encoded = document.dataRepresentation() else { throw Self.message("無法產生 PDF") }
          data = encoded
        } else {
          var rect = CGRect(origin: .zero, size: image.size)
          guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            throw Self.message("無法解碼圖片")
          }
          let bitmap = NSBitmapImageRep(cgImage: cg)
          guard
            let encoded = bitmap.representation(
              using: ext == "png" ? .png : .jpeg,
              properties: ext == "jpeg" ? [.compressionFactor: 0.9] : [:])
          else { throw Self.message("無法編碼圖片") }
          data = encoded
        }
        let destination = try Self.uniqueDestination(
          name: url.deletingPathExtension().lastPathComponent + "." + ext)
        try data.write(to: destination, options: .withoutOverwriting)
      } catch { failures.append("\(url.lastPathComponent)：\(error.localizedDescription)") }
    }
    return failures
  }
  private func updateProgress(_ task: Int, _ value: Double) {
    guard let id = taskIDs[task], let index = downloads.firstIndex(where: { $0.id == id }) else {
      return
    }
    downloads[index].progress = value
  }
  private func finishDownload(_ task: Int, _ result: Result<(URL, String), Error>) {
    guard let id = taskIDs.removeValue(forKey: task) else {
      if case .success((let file, _)) = result {
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
      }
      return
    }
    tasks.removeValue(forKey: id)
    switch result {
    case .success(let (file, name)):
      defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
      do {
        let target = try Self.uniqueDestination(name: name)
        try FileManager.default.moveItem(at: file, to: target)
        setState(id, "已完成", target)
      } catch {
        setState(id, "失敗", nil)
        self.error = error.localizedDescription
      }
    case .failure(let failure):
      setState(id, "失敗", nil)
      error = failure.localizedDescription
    }
    refreshBusy()
  }
  private func startVideo(_ url: URL, id: UUID) {
    guard let tool = videoToolURL() else {
      error = "下載 YouTube 影片需要先安裝 yt-dlp，安裝後重新開啟應用程式。"
      return
    }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
      "MoMoNotch-video-\(id.uuidString)", isDirectory: true)
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      let arguments = [
        "--ignore-config", "--no-playlist", "--no-progress", "--no-part", "-o",
        directory.appendingPathComponent("%(title).150B.%(ext)s").path, "--", url.absoluteString,
      ]
      let process = OwnedProcessRunner(
        executable: tool, arguments: arguments, onOutput: { _ in },
        onExit: { [weak self] status in
          Task { @MainActor in self?.finishVideo(id, directory: directory, status: status) }
        })
      downloads.insert(
        DownloadItem(id: id, name: url.host ?? "YouTube", progress: 0, state: "下載中", url: nil),
        at: 0)
      processes[id] = process
      processDirectories[id] = directory
      try process.run()
      refreshBusy()
    } catch {
      processes.removeValue(forKey: id)
      processDirectories.removeValue(forKey: id)
      try? FileManager.default.removeItem(at: directory)
      setState(id, "失敗", nil)
      self.error = error.localizedDescription
      refreshBusy()
    }
  }
  private func finishVideo(_ id: UUID, directory: URL, status: Int32) {
    defer {
      try? FileManager.default.removeItem(at: directory)
      processDirectories.removeValue(forKey: id)
      refreshBusy()
    }
    guard processes.removeValue(forKey: id) != nil else { return }
    if cancellingVideos.remove(id) != nil {
      setState(id, "已取消", nil)
      return
    }
    guard status == 0 else {
      setState(id, "失敗", nil)
      error = "yt-dlp 下載失敗（退出碼 \(status)）。請確認影片可存取，並檢查 yt-dlp 設定。"
      return
    }
    do {
      let files = try FileManager.default.contentsOfDirectory(
        at: directory, includingPropertiesForKeys: [.isRegularFileKey])
      guard
        let file = files.first(where: {
          (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        })
      else { throw Self.message("yt-dlp 沒有產生下載檔案。") }
      let target = try Self.uniqueDestination(name: file.lastPathComponent)
      try FileManager.default.moveItem(at: file, to: target)
      setState(id, "已完成", target)
    } catch {
      setState(id, "失敗", nil)
      self.error = error.localizedDescription
    }
  }
  private func setState(_ id: UUID, _ state: String, _ url: URL?) {
    guard let index = downloads.firstIndex(where: { $0.id == id }) else { return }
    downloads[index].state = state
    downloads[index].url = url
    if url != nil { downloads[index].progress = 1 }
  }
  private func refreshBusy() { isBusy = converting || !tasks.isEmpty || !processes.isEmpty }
  private func isYouTube(_ host: String) -> Bool {
    let h = host.lowercased()
    return h == "youtube.com" || h.hasSuffix(".youtube.com") || h == "youtu.be"
      || h.hasSuffix(".youtu.be")
  }
  private func videoToolURL() -> URL? {
    let dirs =
      (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init) + [
        "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin",
      ]
    return dirs.map { URL(fileURLWithPath: $0).appendingPathComponent("yt-dlp") }.first {
      FileManager.default.isExecutableFile(atPath: $0.path)
    }
  }
  nonisolated private static func uniqueDestination(name: String) throws -> URL {
    let base =
      FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
      ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Downloads", isDirectory: true)
    let directory = base.appendingPathComponent("MoMo Notch", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let clean = URL(fileURLWithPath: name).lastPathComponent
    let safe = clean.isEmpty || clean == "." || clean == ".." ? "download" : clean
    let candidate = directory.appendingPathComponent(safe)
    if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
    let ext = candidate.pathExtension
    let stem = candidate.deletingPathExtension().lastPathComponent
    for index in 1...100_000 {
      let name = "\(stem) \(index)" + (ext.isEmpty ? "" : ".\(ext)")
      let next = directory.appendingPathComponent(name)
      if !FileManager.default.fileExists(atPath: next.path) { return next }
    }
    throw Self.message("無法建立不重複的檔名。")
  }
  nonisolated private static func message(_ text: String) -> NSError {
    NSError(domain: "MoMoNotch", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
  }
}
