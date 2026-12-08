import CoreGraphics
import Foundation

public enum OriginalLayoutPolicy {
  public static func topBarHeight(physicalHeight: CGFloat, hasNotch: Bool) -> CGFloat {
    let height = hasNotch ? physicalHeight : 0
    return height > 21.12 ? height : 32
  }
  public static func nookSize(
    screenWidth: CGFloat, notchWidth: CGFloat, notchHeight: CGFloat,
    hasNotch: Bool, media: Bool, pulse: Bool, timer: Bool, todos: Bool, tray: Bool = false, clipboard: Bool = false
  ) -> CGSize {
    let widgets: CGFloat =
      (media ? 250 : 0) + (pulse ? 200 : 0) + (timer ? 300 : 0) + (todos ? 250 : 0) + (tray ? 300 : 0) + (clipboard ? 250 : 0)
    let contentWidth = max(widgets, (hasNotch ? notchWidth : 0) + 176)
    return CGSize(
      width: min(max(0, screenWidth), contentWidth + 24),
      height: topBarHeight(physicalHeight: notchHeight, hasNotch: hasNotch) + 138)
  }
  public enum ReferenceWorkspace { case calendar, emptyTray, emptyMusic, terminalMedium, prompter }
  /// Baseline body sizes measured on the 32pt-notch display, with the original
  /// top band and standard 1/12/12/12 padding. The return button reuses that band.
  public static func workspaceSize(
    _ workspace: ReferenceWorkspace, screenWidth: CGFloat, notchWidth: CGFloat,
    notchHeight: CGFloat, hasNotch: Bool
  ) -> CGSize {
    let content: CGSize
    switch workspace {
    case .calendar: content = CGSize(width: 560, height: 236 + 8)
    case .emptyMusic: content = CGSize(width: 400, height: 128 + 8)
    case .terminalMedium: content = CGSize(width: 680, height: 340)
    case .prompter: content = CGSize(width: 640, height: 250)
    // Runtime empty Tray is 145pt tall. Its effective content is 100pt;
    // do not add the footprint's 8pt again without resolving its padding adjustment.
    case .emptyTray: content = CGSize(width: 500, height: 100)
    }
    return CGSize(
      width: min(max(0, screenWidth), max(content.width, (hasNotch ? notchWidth : 0) + 176) + 24),
      height: topBarHeight(physicalHeight: notchHeight, hasNotch: hasNotch) + content.height + 13)
  }
  /// MoMo's user-sized workspaces must fit the original fixed host, including the dock
  /// and the first spring overshoot. This does not alter the original Nook dimensions.
  public static func fitExpandedShell(
    _ requested: CGSize, in host: CGSize, collapsedSize: CGSize, openingDamping: Double
  ) -> CGSize {
    let damping = max(0.01, min(1, openingDamping.isFinite ? openingDamping : 1))
    let overshoot = damping >= 1 ? 0 : exp(-Double.pi * damping / sqrt(1 - damping * damping))
    let peak = CGFloat(1 + overshoot)
    func fit(_ value: CGFloat, available: CGFloat, collapsed: CGFloat) -> CGFloat {
      let maximum = max(0, (available + collapsed * (peak - 1)) / peak)
      return min(max(0, value.isFinite ? value : maximum), maximum)
    }
    // 10-point dock gap + 32-point dock + 8 points for its lower shadow.
    return CGSize(
      width: fit(requested.width, available: max(0, host.width - 32), collapsed: collapsedSize.width),
      height: fit(requested.height, available: max(0, host.height - 50), collapsed: collapsedSize.height))
  }
  public static func dockSize(count: Int, labels: Bool = false) -> CGSize {
    let n = max(0, count)
    return CGSize(
      width: n == 0 ? 0 : CGFloat(28 * n + 4 + 3 * (n - 1) + (labels ? 66 : 0)), height: 32)
  }
  public static func shellFrame(screen: CGRect, size: CGSize) -> CGRect {
    CGRect(
      x: screen.midX - size.width / 2, y: screen.maxY + 1 - size.height,
      width: size.width, height: size.height)
  }
  public static func dockFrame(shell: CGRect, count: Int, labels: Bool = false) -> CGRect {
    let size = dockSize(count: count, labels: labels)
    return CGRect(
      x: shell.midX - size.width / 2, y: shell.minY - 10 - size.height,
      width: size.width, height: size.height)
  }
}
