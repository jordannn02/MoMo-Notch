import Foundation

/// Geometry recovered from observed arithmetic in build 2076; implemented independently.
public enum NotchCurves {
  public static func interpolate(
    _ value: Double, from lower: Double, to upper: Double, start: Double, end: Double
  ) -> Double {
    guard upper > lower else { return start }
    let t = (value - lower) / (upper - lower)
    if t < 0 { return end + (start - end) * max(0, 1 - 0.25 * t) }
    if t > 1 { return start + (end - start) * max(0, 1 - 0.25 * (t - 1)) }
    return min(max(start + (end - start) * t, min(start, end)), max(start, end))
  }
  public static func radius(height: Double, notchHeight: Double, fineTune: Bool = false) -> Double {
    let base = notchHeight < 14 ? notchHeight * 0.65 : 11
    return interpolate(
      height, from: notchHeight, to: notchHeight + 100, start: base, end: fineTune ? 20 : 40)
  }
  public static func shoulder(
    width: Double, height: Double, notchWidth: Double, notchHeight: Double, fineTune: Bool = false
  ) -> Double {
    let radius = radius(height: height, notchHeight: notchHeight, fineTune: fineTune)
    let base = min(max(height - radius, 0), 5)
    let widthCurve = interpolate(
      max(width, notchWidth), from: notchWidth, to: notchWidth + 300, start: base, end: 24)
    let heightCurve = interpolate(
      height, from: notchHeight + 40, to: notchHeight + 120, start: 0, end: max(notchHeight - 26, 0)
    )
    return max(0, widthCurve + (widthCurve / 24) * heightCurve)
  }
}
