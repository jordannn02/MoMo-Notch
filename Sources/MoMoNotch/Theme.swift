import AppKit
import SwiftUI

enum MoMoTheme {
  static let accent = Color(red: 0.55, green: 0.72, blue: 1)
  static let lavender = Color(red: 0.74, green: 0.63, blue: 1)
  static let secondary = Color.white.opacity(0.58)
  static let surface = Color(white: 0.07)
  static let stroke = Color.white.opacity(0.085)
}

struct MoMoButtonStyle: ButtonStyle {
  var primary = false
  var compact = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: compact ? 11 : 12, weight: .medium))
      .padding(.horizontal, compact ? 10 : 13).padding(.vertical, compact ? 6 : 8)
      .foregroundStyle(primary ? Color.black.opacity(0.88) : Color.white.opacity(0.84))
      .background(
        primary ? MoMoTheme.accent : Color.white.opacity(configuration.isPressed ? 0.14 : 0.075),
        in: RoundedRectangle(cornerRadius: 9)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 9).stroke(primary ? .clear : MoMoTheme.stroke, lineWidth: 1)
      )
      .opacity(configuration.isPressed ? 0.75 : 1)
      .contentShape(Rectangle())
  }
}

@MainActor
final class FileIconCache {
  static let shared = FileIconCache()
  private let cache = NSCache<NSString, NSImage>()
  private let queue = DispatchQueue(label: "MoMoNotch.file-icons", qos: .utility)
  private var waiting: [String: [(NSImage) -> Void]] = [:]
  private init() {
    cache.countLimit = 160
    cache.totalCostLimit = 16 * 1024 * 1024
  }
  func load(_ path: String, completion: @escaping (NSImage) -> Void) {
    if let image = cache.object(forKey: path as NSString) { completion(image); return }
    if waiting[path] != nil { waiting[path]?.append(completion); return }
    waiting[path] = [completion]
    queue.async { [weak self] in
      let image = NSWorkspace.shared.icon(forFile: path)
      Task { @MainActor in
        guard let self else { return }
        self.cache.setObject(image, forKey: path as NSString, cost: 256 * 256 * 4)
        self.waiting.removeValue(forKey: path)?.forEach { $0(image) }
      }
    }
  }
  func icon(_ path: String) -> NSImage {
    if let image = cache.object(forKey: path as NSString) { return image }
    let image = NSWorkspace.shared.icon(forFile: path)
    cache.setObject(image, forKey: path as NSString, cost: 256 * 256 * 4)
    return image
  }
}
