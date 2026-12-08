import AppKit
import Combine
import NotchCore
import os
import UniformTypeIdentifiers

typealias ClipboardEntry = NotchCore.ClipboardEntry

private final class ClipboardTIFFProvider: NSObject, NSPasteboardItemDataProvider {
  private let png: Data
  init(png: Data) { self.png = png }

  func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem,
                  provideDataForType type: NSPasteboard.PasteboardType) {
    guard type == .tiff, let tiff = NSBitmapImageRep(data: png)?.tiffRepresentation else { return }
    item.setData(tiff, forType: .tiff)
  }
}

@MainActor
final class ClipboardService: ObservableObject {
  static let shared = ClipboardService()
  static let retentionOptions = ClipboardHistory.retentionOptions

  @Published private(set) var items: [ClipboardEntry] = []
  @Published private(set) var isEnabled = false
  @Published private(set) var isLoadingHistory = false
  @Published private(set) var persistenceError: String?
  @Published private(set) var retentionDays: Int

  private enum LoadState { case idle, loading, loaded, failed }
  private struct ImageCapture: Sendable {
    let data: Data
    let fallbackText: String?
    let sourceName: String?
    let date: Date
    let generation: Int
  }
  private final class ImageWork: Sendable {
    let capture: ImageCapture
    private let result = OSAllocatedUnfairLock<ClipboardImage?>(initialState: nil)

    init(capture: ImageCapture) { self.capture = capture }

    func decode() {
      let image = ClipboardImage.capture(capture.data)
      result.withLock { $0 = image }
    }

    var image: ClipboardImage? { result.withLock { $0 } }
  }
  private static let imageTypes: [NSPasteboard.PasteboardType] = [
    .png, .init(UTType.jpeg.identifier), .tiff,
  ]

  private let key = "MoMoNotch.clipboardEnabled"
  private static let retentionKey = "MoMoNotch.clipboardRetentionDays"
  private let store = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
    .first.map { directory in
      ClipboardHistoryStore(url: directory.appendingPathComponent("MoMo Notch", isDirectory: true)
        .appendingPathComponent("clipboard.json"))
    }
  private let persistenceQueue = DispatchQueue(label: "MoMoNotch.clipboard.persistence", qos: .utility)
  private let imageQueue = DispatchQueue(label: "MoMoNotch.clipboard.image", qos: .utility)
  private let thumbnailQueue = DispatchQueue(label: "MoMoNotch.clipboard.thumbnail", qos: .userInitiated)
  private let thumbnails: NSCache<NSUUID, NSImage> = {
    let cache = NSCache<NSUUID, NSImage>()
    cache.countLimit = 64
    cache.totalCostLimit = 24 * 1_048_576
    return cache
  }()
  private var pendingSave: DispatchWorkItem?
  private var pendingImage: ImageCapture?
  private var imageWork: ImageWork?
  private var captureGeneration = 0
  private var timer: Timer?
  private var retentionTimer: Timer?
  private var changeCount = 0
  private var history = ClipboardHistory()
  private var loadState = LoadState.idle
  private var clearedWhileLoading = false
  private var needsSave = false
  private var revision = 0

  private init() {
    let days = AppPreferences.standard.integer(forKey: Self.retentionKey)
    retentionDays = Self.retentionOptions.contains(days) ? days : 0
  }

  private var pasteboard: NSPasteboard {
    #if DEBUG
    if AppPreferences.isUIFixture {
      return NSPasteboard(name: .init("com.momo.notch.ui-fixture.clipboard"))
    }
    #endif
    return .general
  }

  func start() {
    guard !isEnabled else { return }
    loadHistory()
    changeCount = pasteboard.changeCount
    isEnabled = true
    AppPreferences.standard.set(true, forKey: key)
    let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.checkPasteboard() }
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
  }

  func restoreIfEnabled() {
    if AppPreferences.standard.bool(forKey: key) {
      start()
    } else if retentionDays > 0 {
      loadHistory()
    }
  }

  func stop() {
    timer?.invalidate()
    timer = nil
    isEnabled = false
    AppPreferences.standard.set(false, forKey: key)
  }

  func loadHistory() {
    if loadState == .loaded || loadState == .failed {
      pruneExpired()
      return
    }
    guard loadState == .idle else { return }
    loadState = .loading
    isLoadingHistory = true
    guard let store else {
      finishLoading(nil)
      return
    }
    persistenceQueue.async { [weak self] in
      let storedHistory = try? store.load()
      Task { @MainActor in self?.finishLoading(storedHistory) }
    }
  }

  func expiredCount(for days: Int, now: Date = Date()) -> Int {
    history.expiredCount(for: days, now: now)
  }

  func setRetentionDays(_ days: Int) {
    guard Self.retentionOptions.contains(days), retentionDays != days else { return }
    retentionDays = days
    AppPreferences.standard.set(days, forKey: Self.retentionKey)
    loadHistory()
    updateRetentionTimer()
  }

  @discardableResult
  func copy(_ entry: ClipboardEntry) -> Bool {
    let board = pasteboard
    let copied: Bool
    if let png = entry.imageData {
      let item = NSPasteboardItem()
      guard item.setData(png, forType: .png) else { return false }
      item.setDataProvider(ClipboardTIFFProvider(png: png), forTypes: [.tiff])
      board.clearContents()
      copied = board.writeObjects([item])
    } else {
      board.clearContents()
      copied = board.setString(entry.text, forType: .string)
    }
    changeCount = board.changeCount
    return copied
  }

  func thumbnail(for entry: ClipboardEntry) async -> NSImage? {
    guard let image = entry.image else { return nil }
    let key = entry.id as NSUUID
    if let cached = thumbnails.object(forKey: key) { return cached }

    let raster = await withCheckedContinuation { continuation in
      thumbnailQueue.async { continuation.resume(returning: image.thumbnail(maximumEdge: 448)) }
    }
    guard !Task.isCancelled, let raster, history.entries.contains(where: { $0.id == entry.id }) else { return nil }
    let thumbnail = NSImage(cgImage: raster, size: .zero)
    thumbnails.setObject(thumbnail, forKey: key, cost: raster.bytesPerRow * raster.height)
    return thumbnail
  }

  func remove(_ id: UUID) {
    guard history.remove(id) else { return }
    thumbnails.removeObject(forKey: id as NSUUID)
    historyDidChange()
  }

  func clear() {
    if loadState == .idle { loadHistory() }
    clearedWhileLoading = loadState == .loading
    captureGeneration &+= 1
    pendingImage = nil
    history.removeAll()
    thumbnails.removeAllObjects()
    historyDidChange()
  }

  func togglePin(_ id: UUID) {
    guard history.togglePin(id) else { return }
    if !pruneExpired() { historyDidChange() }
  }

  private func checkPasteboard() {
    guard isEnabled else { return }
    let board = pasteboard
    let observedChange = board.changeCount
    guard observedChange != changeCount else { return }
    changeCount = observedChange
    pruneExpired()
    let types = board.types ?? []
    guard ClipboardHistory.permitsCapture(types: types.map(\.rawValue)) else { return }
    let date = Date()
    let image = imageData(on: board, types: types)
    let text = textData(on: board, types: types)
    guard image != nil || text != nil else { return }

    let sourceName = sourceApplicationName(on: board)
    guard board.changeCount == observedChange else { return }
    if let image {
      // A single pending slot bounds memory when the next clipboard change arrives mid-decode.
      pendingImage = ImageCapture(data: image, fallbackText: text, sourceName: sourceName,
                                  date: date, generation: captureGeneration)
      processNextImage()
    } else if let text, history.record(text, sourceApplicationName: sourceName, at: date) {
      historyDidChange()
    }
  }

  private func imageData(on board: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Data? {
    for type in Self.imageTypes where types.contains(type) {
      if let data = board.data(forType: type), !data.isEmpty, data.count <= ClipboardImage.maximumInputBytes {
        return data
      }
    }
    return nil
  }

  private func textData(on board: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> String? {
    guard types.contains(.string), let data = board.data(forType: .string),
      !data.isEmpty, data.count <= ClipboardHistory.maximumEntryBytes
    else { return nil }
    return String(data: data, encoding: .utf8)
  }

  private func processNextImage() {
    guard imageWork == nil, let capture = pendingImage else { return }
    pendingImage = nil
    let work = ImageWork(capture: capture)
    imageWork = work
    imageQueue.async { [weak self] in
      work.decode()
      Task { @MainActor in self?.finishImageCapture(work) }
    }
  }

  private func finishImageCapture(_ work: ImageWork) {
    guard imageWork === work else { return }
    imageWork = nil
    let capture = work.capture
    let image = work.image
    if capture.generation == captureGeneration {
      if let image, history.record(image, sourceApplicationName: capture.sourceName, at: capture.date) {
        historyDidChange()
      } else if image == nil, let text = capture.fallbackText,
                history.record(text, sourceApplicationName: capture.sourceName, at: capture.date) {
        historyDidChange()
      }
    }
    processNextImage()
  }

  private func sourceApplicationName(on board: NSPasteboard) -> String? {
    let sourceType = NSPasteboard.PasteboardType("org.nspasteboard.source")
    guard let bundleID = board.string(forType: sourceType),
      let applicationURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
      let bundle = Bundle(url: applicationURL)
    else { return nil }
    return (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
      ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
  }

  private func finishLoading(_ storedHistory: ClipboardHistory?) {
    guard loadState == .loading else { return }
    if var storedHistory {
      if !clearedWhileLoading {
        storedHistory.mergeRecentCaptures(from: history)
        history = storedHistory
      }
      loadState = .loaded
    } else {
      loadState = .failed
      persistenceError = "無法讀取剪貼簿紀錄。本次新增內容只會保留到關閉 App 為止。"
    }
    isLoadingHistory = false
    if !pruneExpired() {
      items = history.entries
      scheduleSave()
    }
    updateRetentionTimer()
  }

  @discardableResult
  private func pruneExpired() -> Bool {
    let removed = history.pruneExpired(for: retentionDays)
    guard !removed.isEmpty else { return false }
    for id in removed { thumbnails.removeObject(forKey: id as NSUUID) }
    historyDidChange()
    return true
  }

  private func updateRetentionTimer() {
    retentionTimer?.invalidate()
    retentionTimer = nil
    guard loadState == .loaded, retentionDays > 0 else { return }
    let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.pruneExpired() }
    }
    RunLoop.main.add(timer, forMode: .common)
    retentionTimer = timer
  }

  private func historyDidChange() {
    needsSave = true
    revision &+= 1
    if loadState != .loading { items = history.entries }
    scheduleSave()
  }

  private func scheduleSave() {
    guard loadState == .loaded, needsSave, let store else { return }
    pendingSave?.cancel()
    let snapshot = history
    let savedRevision = revision
    let work = DispatchWorkItem { [weak self] in
      let success = (try? store.save(snapshot)) != nil
      Task { @MainActor in self?.finishSaving(success: success, revision: savedRevision) }
    }
    pendingSave = work
    persistenceQueue.asyncAfter(deadline: .now() + 0.5, execute: work)
  }

  private func finishSaving(success: Bool, revision savedRevision: Int) {
    guard savedRevision == revision else { return }
    pendingSave = nil
    needsSave = !success
    persistenceError = success ? nil : "無法儲存剪貼簿紀錄。最近的變更尚未寫入這台 Mac。"
  }

  // Persist any outstanding changes on orderly app termination.
  func flush() {
    guard let store, loadState != .failed else { return }
    while let work = imageWork {
      imageQueue.sync {}
      finishImageCapture(work)
    }
    guard needsSave else { return }
    if loadState == .loading {
      let storedHistory = persistenceQueue.sync { try? store.load() }
      finishLoading(storedHistory)
    }
    guard loadState == .loaded else { return }
    pendingSave?.cancel()
    revision &+= 1
    let snapshot = history
    let success = persistenceQueue.sync { (try? store.save(snapshot)) != nil }
    finishSaving(success: success, revision: revision)
  }
}
