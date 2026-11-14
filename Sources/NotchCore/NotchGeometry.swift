import CoreGraphics
import Foundation

public struct NotchGeometry: Equatable, Sendable {
  public var screen: CGRect
  public var physicalWidth: CGFloat
  public var physicalHeight: CGFloat
  public var hasPhysicalNotch: Bool

  public init(
    screen: CGRect, physicalWidth: CGFloat = 190, physicalHeight: CGFloat = 32,
    hasPhysicalNotch: Bool = true
  ) {
    self.screen = screen
    self.physicalWidth = max(80, physicalWidth)
    self.physicalHeight = max(24, physicalHeight)
    self.hasPhysicalNotch = hasPhysicalNotch
  }

  public func hostFrame(scale: CGFloat = 1) -> CGRect {
    let height = 496 * max(0, scale)
    return CGRect(x: screen.minX, y: screen.maxY - height + 1, width: screen.width, height: height)
  }

  public var collapsedSize: CGSize {
    hasPhysicalNotch
      ? CGSize(width: physicalWidth, height: physicalHeight) : CGSize(width: 72, height: 6)
  }

  public static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.screen.origin.x == rhs.screen.origin.x && lhs.screen.origin.y == rhs.screen.origin.y
      && lhs.screen.width == rhs.screen.width && lhs.screen.height == rhs.screen.height
      && lhs.physicalWidth == rhs.physicalWidth && lhs.physicalHeight == rhs.physicalHeight
      && lhs.hasPhysicalNotch == rhs.hasPhysicalNotch
  }

  public func frame(expanded: Bool, width: CGFloat = 760, height: CGFloat = 355) -> CGRect {
    let size =
      expanded
      ? CGSize(width: min(max(width, 520), screen.width - 32), height: max(height, 220))
      : collapsedSize
    return CGRect(
      x: screen.midX - size.width / 2, y: screen.maxY - size.height, width: size.width,
      height: size.height)
  }
  public func frame(progress: Double, width: CGFloat = 680, height: CGFloat = 390) -> CGRect {
    let p = CGFloat(min(max(progress.isFinite ? progress : 0, 0), 1))
    let expanded = frame(expanded: true, width: width, height: height)
    let size = CGSize(
      width: collapsedSize.width + (expanded.width - collapsedSize.width) * p,
      height: collapsedSize.height + (expanded.height - collapsedSize.height) * p)
    return CGRect(
      x: screen.midX - size.width / 2, y: screen.maxY - size.height, width: size.width,
      height: size.height)
  }
}

public struct ShelfRecord: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var path: String
  public var addedAt: Date
  public init(path: String, id: UUID = UUID(), addedAt: Date = Date()) {
    self.id = id
    self.path = URL(fileURLWithPath: path).standardizedFileURL.path
    self.addedAt = addedAt
  }
  public var url: URL { URL(fileURLWithPath: path) }
}

public enum ShelfRules {
  public static func adding(_ paths: [String], to records: [ShelfRecord]) -> [ShelfRecord] {
    var result = records
    var seen = Set(records.map(\.path))
    for path in paths {
      let record = ShelfRecord(path: path)
      if seen.insert(record.path).inserted { result.append(record) }
    }
    return result
  }
}
