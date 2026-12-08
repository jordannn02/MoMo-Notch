import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct ClipboardImage: Codable, Equatable, Sendable {
  public static let maximumInputBytes = 64 * 1_048_576
  public static let maximumStoredBytes = 8 * 1_048_576
  private static let maximumInputPixels = 32 * 1_048_576
  private static let maximumStoredEdge = 4096
  private static let acceptedTypes = [UTType.png, .tiff, .jpeg].map(\.identifier)
  private static let pngEnd: [UInt8] = [0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130]

  public let data: Data
  public let width: Int
  public let height: Int
  fileprivate let digest: SHA256.Digest

  private init(data: Data, width: Int, height: Int) {
    self.data = data
    self.width = width
    self.height = height
    digest = SHA256.hash(data: data)
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    let data = try container.decode(Data.self)
    guard data.count <= Self.maximumStoredBytes,
      data.suffix(Self.pngEnd.count).elementsEqual(Self.pngEnd),
      let source = Self.imageSource(data),
      CGImageSourceGetType(source) as String? == UTType.png.identifier,
      let (width, height) = Self.dimensions(of: source),
      max(width, height) <= Self.maximumStoredEdge
    else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid clipboard PNG") }
    self.init(data: data, width: width, height: height)
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(data)
  }

  public static func capture(_ data: Data) -> ClipboardImage? {
    guard !data.isEmpty, data.count <= maximumInputBytes,
      let source = imageSource(data), let type = CGImageSourceGetType(source) as String?,
      acceptedTypes.contains(type), let (width, height) = dimensions(of: source),
      width * height <= maximumInputPixels
    else { return nil }

    var edge = min(maximumStoredEdge, max(width, height))
    while true {
      let normalized: ClipboardImage? = autoreleasepool {
        guard let image = resizedImage(source, maximumEdge: edge) else { return nil }
        let png = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
          png as CFMutableData, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination), png.length <= maximumStoredBytes else { return nil }
        return ClipboardImage(data: png as Data, width: image.width, height: image.height)
      }
      if let normalized { return normalized }
      guard edge > 1024 else { return nil }
      edge = max(1024, edge * 3 / 4)
    }
  }

  public func thumbnail(maximumEdge: Int) -> CGImage? {
    guard maximumEdge > 0, let source = Self.imageSource(data) else { return nil }
    return Self.resizedImage(source, maximumEdge: min(maximumEdge, Self.maximumStoredEdge))
  }

  private static func imageSource(_ data: Data) -> CGImageSource? {
    CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
  }

  private static func dimensions(of source: CGImageSource) -> (Int, Int)? {
    guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
      let width = properties[kCGImagePropertyPixelWidth as String] as? Int,
      let height = properties[kCGImagePropertyPixelHeight as String] as? Int,
      (1...16_384).contains(width), (1...16_384).contains(height)
    else { return nil }
    return (width, height)
  }

  private static func resizedImage(_ source: CGImageSource, maximumEdge: Int) -> CGImage? {
    CGImageSourceCreateThumbnailAtIndex(source, 0, [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maximumEdge,
      kCGImageSourceShouldCacheImmediately: true,
    ] as CFDictionary)
  }
}

public struct ClipboardEntry: Identifiable, Codable, Equatable, Sendable {
  public enum Kind: Sendable { case text, link, image }

  fileprivate enum ContentKey: Hashable {
    case text(String)
    case image(SHA256.Digest)
  }

  public let id: UUID
  public let text: String
  public let image: ClipboardImage?
  public internal(set) var createdAt: Date
  public internal(set) var pinned: Bool
  public internal(set) var sourceApplicationName: String?

  public var imageData: Data? { image?.data }
  public var imageWidth: Int? { image?.width }
  public var imageHeight: Int? { image?.height }

  fileprivate var contentKey: ContentKey {
    if let image { return .image(image.digest) }
    return .text(text)
  }

  public var kind: Kind {
    if image != nil { return .image }
    let candidate = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard candidate.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
      let url = URLComponents(string: candidate),
      let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
      let host = url.host, !host.isEmpty
    else { return .text }
    return .link
  }

  public init(id: UUID = UUID(), text: String, createdAt: Date = Date(), pinned: Bool = false,
              sourceApplicationName: String? = nil) {
    self.id = id
    self.text = text
    image = nil
    self.createdAt = createdAt
    self.pinned = pinned
    self.sourceApplicationName = sourceApplicationName
  }

  fileprivate init(image: ClipboardImage, createdAt: Date, sourceApplicationName: String?) {
    id = UUID()
    text = ""
    self.image = image
    self.createdAt = createdAt
    pinned = false
    self.sourceApplicationName = sourceApplicationName
  }

  private enum CodingKeys: String, CodingKey { case id, text, image, createdAt, pinned, sourceApplicationName }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(UUID.self, forKey: .id)
    text = try container.decode(String.self, forKey: .text)
    // Skip invalid image payloads so unrelated text history remains available.
    image = try? container.decodeIfPresent(ClipboardImage.self, forKey: .image)
    createdAt = try container.decode(Date.self, forKey: .createdAt)
    pinned = try container.decode(Bool.self, forKey: .pinned)
    sourceApplicationName = try container.decodeIfPresent(String.self, forKey: .sourceApplicationName)
  }
}

public struct ClipboardHistory: Sendable {
  public static let retentionOptions = [0, 1, 7, 30, 90]
  public static let maximumEntryBytes = 1_048_576
  public static let maximumTextBytes = 10_485_760
  public static let maximumImageBytes = 40 * 1_048_576
  public static let maximumEntries = 100
  private static let maximumSourceApplicationBytes = 512
  private static let excludedTypes: Set<String> = [
    "org.nspasteboard.concealedtype",
    "org.nspasteboard.transienttype",
    "org.nspasteboard.autogeneratedtype",
    "de.petermaurer.transientpasteboardtype",
    "com.agilebits.onepassword",
    "com.1password.1password",
  ]

  public private(set) var entries: [ClipboardEntry]

  public init() { entries = [] }

  init(entries: [ClipboardEntry]) {
    self.entries = entries.sorted { $0.createdAt > $1.createdAt }
    trim()
  }

  public static func permitsCapture(types: [String]) -> Bool {
    !types.contains { excludedTypes.contains($0.lowercased()) }
  }

  @discardableResult
  public mutating func record(_ text: String, sourceApplicationName: String?, at date: Date = Date()) -> Bool {
    guard !text.isEmpty, text.utf8.count <= Self.maximumEntryBytes else { return false }
    return insert(ClipboardEntry(text: text, createdAt: date,
                                 sourceApplicationName: Self.validSourceName(sourceApplicationName)))
  }

  @discardableResult
  public mutating func record(_ image: ClipboardImage, sourceApplicationName: String?, at date: Date = Date()) -> Bool {
    insert(ClipboardEntry(image: image, createdAt: date,
                          sourceApplicationName: Self.validSourceName(sourceApplicationName)))
  }

  private mutating func insert(_ capture: ClipboardEntry) -> Bool {
    var entry = capture
    if let oldIndex = entries.firstIndex(where: { $0.contentKey == capture.contentKey }) {
      guard entries[oldIndex].createdAt <= capture.createdAt else { return false }
      entry = entries.remove(at: oldIndex)
      entry.createdAt = capture.createdAt
      entry.sourceApplicationName = capture.sourceApplicationName
    }
    let index = entries.firstIndex { $0.createdAt <= entry.createdAt } ?? entries.endIndex
    entries.insert(entry, at: index)
    trim()
    return entries.contains { $0.id == entry.id }
  }

  public mutating func mergeRecentCaptures(from captureHistory: ClipboardHistory) {
    guard !captureHistory.entries.isEmpty else { return }
    let storedContents = Dictionary(uniqueKeysWithValues: entries.map { ($0.contentKey, $0) })
    let capturedContents = Set(captureHistory.entries.map(\.contentKey))
    let updated = captureHistory.entries.map { capture in
      guard var stored = storedContents[capture.contentKey] else { return capture }
      guard stored.createdAt <= capture.createdAt else { return stored }
      stored.createdAt = capture.createdAt
      stored.sourceApplicationName = capture.sourceApplicationName
      return stored
    }
    entries = (updated + entries.filter { !capturedContents.contains($0.contentKey) })
      .sorted { $0.createdAt > $1.createdAt }
    trim()
  }

  @discardableResult
  public mutating func remove(_ id: ClipboardEntry.ID) -> Bool {
    guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
    entries.remove(at: index)
    return true
  }

  public mutating func removeAll() { entries.removeAll() }

  public func expiredCount(for days: Int, now: Date = Date()) -> Int {
    guard let cutoff = Self.expirationCutoff(for: days, now: now) else { return 0 }
    return entries.filter { $0.isExpired(at: cutoff) }.count
  }

  public mutating func pruneExpired(for days: Int, now: Date = Date()) -> [ClipboardEntry.ID] {
    guard let cutoff = Self.expirationCutoff(for: days, now: now) else { return [] }
    var removed: [ClipboardEntry.ID] = []
    entries.removeAll { entry in
      guard entry.isExpired(at: cutoff) else { return false }
      removed.append(entry.id)
      return true
    }
    return removed
  }

  @discardableResult
  public mutating func togglePin(_ id: ClipboardEntry.ID) -> Bool {
    guard let index = entries.firstIndex(where: { $0.id == id }) else { return false }
    entries[index].pinned.toggle()
    return true
  }

  private static func validSourceName(_ name: String?) -> String? {
    guard let name, !name.isEmpty, name.utf8.count <= maximumSourceApplicationBytes else { return nil }
    return name
  }

  private static func expirationCutoff(for days: Int, now: Date) -> Date? {
    guard days > 0, retentionOptions.contains(days) else { return nil }
    return now.addingTimeInterval(-TimeInterval(days) * 86_400)
  }

  private mutating func trim() {
    // Reserve space for pins before selecting the newest remaining entries.
    let prioritized = entries.indices.filter { entries[$0].pinned }
      + entries.indices.filter { !entries[$0].pinned }
    var textBytes = 0
    var imageBytes = 0
    var keptIndices: Set<Int> = []
    var keptIDs: Set<ClipboardEntry.ID> = []
    var keptContents: Set<ClipboardEntry.ContentKey> = []
    for index in prioritized {
      if keptIndices.count == Self.maximumEntries { break }
      let entry = entries[index]
      let textSize = entry.image == nil ? entry.text.utf8.count : 0
      let imageSize = entry.image?.data.count ?? 0
      guard textSize + imageSize > 0, textSize <= Self.maximumEntryBytes,
        textBytes + textSize <= Self.maximumTextBytes, imageBytes + imageSize <= Self.maximumImageBytes,
        !keptIDs.contains(entry.id), keptContents.insert(entry.contentKey).inserted
      else { continue }
      keptIndices.insert(index)
      keptIDs.insert(entry.id)
      textBytes += textSize
      imageBytes += imageSize
    }
    entries = entries.indices.compactMap { index in
      guard keptIndices.contains(index) else { return nil }
      var entry = entries[index]
      entry.sourceApplicationName = Self.validSourceName(entry.sourceApplicationName)
      return entry
    }
  }
}

private extension ClipboardEntry {
  func isExpired(at cutoff: Date) -> Bool { !pinned && createdAt <= cutoff }
}

public struct ClipboardHistoryStore: Sendable {
  private static let maximumFileBytes = 6 * ClipboardHistory.maximumTextBytes
    + (ClipboardHistory.maximumImageBytes / 3 + ClipboardHistory.maximumEntries) * 4 + 1_048_576
  public let url: URL

  public init(url: URL) { self.url = url }

  public func load() throws -> ClipboardHistory {
    let handle: FileHandle
    do {
      handle = try FileHandle(forReadingFrom: url)
    } catch let error as NSError where error.domain == NSCocoaErrorDomain
      && [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(error.code) {
      return ClipboardHistory()
    }
    defer { try? handle.close() }
    let data = try handle.read(upToCount: Self.maximumFileBytes + 1) ?? Data()
    guard data.count <= Self.maximumFileBytes else { throw CocoaError(.fileReadTooLarge) }
    let entries = try JSONDecoder().decode([ClipboardEntry].self, from: data)
    return ClipboardHistory(entries: entries)
  }

  public func save(_ history: ClipboardHistory) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.withoutEscapingSlashes]
    let data = try encoder.encode(history.entries)
    let directory = url.deletingLastPathComponent()
    let fileManager = FileManager.default
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    let temporaryURL = directory.appendingPathComponent(".clipboard-\(UUID().uuidString).tmp")
    defer { try? fileManager.removeItem(at: temporaryURL) }
    guard fileManager.createFile(atPath: temporaryURL.path, contents: nil,
                                 attributes: [.posixPermissions: 0o600])
    else { throw CocoaError(.fileWriteUnknown) }
    let handle = try FileHandle(forWritingTo: temporaryURL)
    defer { try? handle.close() }
    try handle.write(contentsOf: data)
    try handle.close()
    guard rename(temporaryURL.path, url.path) == 0 else {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
  }
}
