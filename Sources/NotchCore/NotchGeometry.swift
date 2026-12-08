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
    self.hasPhysicalNotch = hasPhysicalNotch
    self.physicalWidth = hasPhysicalNotch ? Self.notchDimension(physicalWidth, fallback: 190) : 0
    self.physicalHeight = hasPhysicalNotch ? Self.notchDimension(physicalHeight, fallback: 32) : 0
  }

  public init(
    screen: CGRect, topSafeInset: CGFloat, auxiliaryTopLeft: CGRect?, auxiliaryTopRight: CGRect?
  ) {
    let hasNotch = topSafeInset.isFinite && topSafeInset > 0
    let width: CGFloat
    if let left = auxiliaryTopLeft, !left.isEmpty, let right = auxiliaryTopRight, !right.isEmpty {
      let gap = right.minX - left.maxX
      width = gap > 0 && gap <= screen.width ? gap : 190
    } else {
      width = 190
    }
    self.init(
      screen: screen, physicalWidth: width, physicalHeight: topSafeInset, hasPhysicalNotch: hasNotch)
  }

  private static func notchDimension(_ value: CGFloat, fallback: CGFloat) -> CGFloat {
    value.isFinite && value > 0 ? value : fallback
  }

  public func hostFrame(scale: CGFloat = 1) -> CGRect {
    let height = min(496 * max(0, scale), layoutScreen.height + 1)
    return OriginalLayoutPolicy.shellFrame(screen: layoutScreen, size: CGSize(width: screen.width, height: height))
  }

  public var collapsedSize: CGSize {
    if usesFloatingNotchLayout {
      // The camera itself cannot receive a physical click. Give the same capsule
      // transparent, clickable wings outside both the camera and native status pill.
      return CGSize(width: max(180, physicalWidth + 96), height: physicalHeight)
    }
    return hasPhysicalNotch
      ? CGSize(width: physicalWidth, height: physicalHeight) : CGSize(width: 72, height: 6)
  }

  public var collapsedVisualInset: CGFloat {
    usesFloatingNotchLayout ? max(0, (collapsedSize.width - physicalWidth) / 2) : 0
  }

  /// Keep the original wide-notch silhouette, but accept clicks beside the camera cutout.
  public var collapsedHitSize: CGSize {
    guard hasPhysicalNotch else { return collapsedSize }
    return CGSize(width: max(collapsedSize.width, physicalWidth + 48), height: collapsedSize.height)
  }

  public var usesFloatingNotchLayout: Bool {
    // AppKit provides the exclusion size. The narrow housing needs a different visual layout.
    hasPhysicalNotch && physicalWidth <= 100 && physicalWidth <= 2 * physicalHeight
  }

  public var layoutScreen: CGRect { screen }

  // The outer shell stays anchored to the camera. Only its content reserves
  // additional room for the system microphone / sharing status capsule.
  public var contentTopInset: CGFloat {
    usesFloatingNotchLayout ? max(56, physicalHeight + 16) : physicalHeight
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
      ? CGSize(width: min(max(width, 520), max(0, screen.width - 32)),
                height: min(max(height, 220), layoutScreen.height))
      : collapsedSize
    return CGRect(
      x: screen.midX - size.width / 2, y: layoutScreen.maxY - size.height, width: size.width,
      height: size.height)
  }
  public func frame(progress: Double, width: CGFloat = 680, height: CGFloat = 390) -> CGRect {
    let p = CGFloat(min(max(progress.isFinite ? progress : 0, 0), 1))
    let expanded = frame(expanded: true, width: width, height: height)
    let size = CGSize(
      width: collapsedSize.width + (expanded.width - collapsedSize.width) * p,
      height: collapsedSize.height + (expanded.height - collapsedSize.height) * p)
    return CGRect(
      x: screen.midX - size.width / 2, y: layoutScreen.maxY - size.height, width: size.width,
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
