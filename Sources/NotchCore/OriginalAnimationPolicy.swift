import Foundation

public enum OriginalAnimationPolicy {
  public struct Spring: Equatable {
    public let response: Double
    public let damping: Double
    public let blend: Double
    public init(_ response: Double, _ damping: Double, _ blend: Double = 0) {
      self.response = response
      self.damping = damping
      self.blend = blend
    }
  }
  public static func speed(_ setting: Int) -> Double {
    switch setting {
    case 1: return 0.8
    case 2: return 0.65
    default: return 1
    }
  }
  public static func shell(opening: Bool, glass: Bool) -> Spring {
    if glass { return opening ? Spring(0.45, 0.76) : Spring(0.38, 0.91) }
    return opening ? Spring(0.5, 0.625) : Spring(0.4, 1)
  }
  public struct GlassReveal: Equatable {
    public let opacity: Double
    public let scale: Double
    public let offsetY: Double
    public var acceptsInput: Bool { opacity > 0 }
  }
  /// Recovered from NotchGlassContentReveal.body at 0x1006b966c (build 2076).
  public static func glassReveal(progress: Double, reduceMotion: Bool = false) -> GlassReveal {
    let normalized = min(1, max(0, ((progress.isFinite ? progress : 0) - 0.3) / 0.65))
    let reveal = normalized * normalized * (3 - 2 * normalized)
    return GlassReveal(
      opacity: reveal, scale: reduceMotion ? 1 : 0.94 + 0.06 * reveal,
      offsetY: reduceMotion ? 0 : (1 - reveal) * 8)
  }
  public static let contentInsertion = Spring(0.35, 1)
  public static let contentRemoval = Spring(0.2, 1)
  public static let contentInsertionDelay = 0.1
  public static let reducedMotionDuration = 0.2
  public static func closeGuard(speed: Int, reduceMotion: Bool) -> Double {
    reduceMotion ? 0.25 : 0.6 / self.speed(speed)
  }
}
