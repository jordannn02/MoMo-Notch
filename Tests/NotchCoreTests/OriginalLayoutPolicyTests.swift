import XCTest

@testable import NotchCore

final class OriginalLayoutPolicyTests: XCTestCase {
  func testClipboardReplacesTodosWithoutGrowingNook() {
    let clipboard = OriginalLayoutPolicy.nookSize(
      screenWidth: 1512, notchWidth: 59, notchHeight: 56,
      hasNotch: true, media: true, pulse: true, timer: false, todos: false,
      tray: true, clipboard: true)
    let todos = OriginalLayoutPolicy.nookSize(
      screenWidth: 1512, notchWidth: 59, notchHeight: 56,
      hasNotch: true, media: true, pulse: true, timer: false, todos: true, tray: true)
    XCTAssertEqual(clipboard, todos)
  }
  func testDefaultNookSizeAndFallback() {
    let size = OriginalLayoutPolicy.nookSize(
      screenWidth: 1728, notchWidth: 190, notchHeight: 32,
      hasNotch: true, media: true, pulse: true, timer: true, todos: true)
    XCTAssertEqual(size.width, 1024)
    XCTAssertEqual(size.height, 170)
    XCTAssertEqual(OriginalLayoutPolicy.topBarHeight(physicalHeight: 0, hasNotch: false), 32)
    XCTAssertEqual(OriginalLayoutPolicy.topBarHeight(physicalHeight: 38, hasNotch: true), 38)
  }
  func testTrayReplacesTimerWithoutChangingFootprint() {
    let tray = OriginalLayoutPolicy.nookSize(
      screenWidth: 1512, notchWidth: 59, notchHeight: 56,
      hasNotch: true, media: true, pulse: true, timer: false, todos: true, tray: true)
    let timer = OriginalLayoutPolicy.nookSize(
      screenWidth: 1512, notchWidth: 59, notchHeight: 56,
      hasNotch: true, media: true, pulse: true, timer: true, todos: true)
    XCTAssertEqual(tray, timer)
  }
  func testExternalNookOmitsPhysicalNotchClearance() {
    let size = OriginalLayoutPolicy.nookSize(
      screenWidth: 1920, notchWidth: 190, notchHeight: 32,
      hasNotch: false, media: false, pulse: false, timer: false, todos: false)
    XCTAssertEqual(size, CGSize(width: 200, height: 170))
  }
  func testWidthsAndDockAreBoundedAndSeparate() {
    let size = OriginalLayoutPolicy.nookSize(
      screenWidth: 700, notchWidth: 190, notchHeight: 38,
      hasNotch: true, media: true, pulse: true, timer: true, todos: true)
    XCTAssertEqual(size.width, 700)
    XCTAssertEqual(size.height, 176)
    let screen = CGRect(x: -1000, y: 0, width: 1000, height: 800)
    let shell = OriginalLayoutPolicy.shellFrame(screen: screen, size: size)
    let dock = OriginalLayoutPolicy.dockFrame(shell: shell, count: 6)
    XCTAssertEqual(shell.maxY, 801)
    XCTAssertEqual(dock.width, 187)
    XCTAssertEqual(shell.minY - dock.maxY, 10)
  }
  func testUserSizedWorkspacesAndDockFitDuringSpringOvershoot() {
    let screen = CGRect(x: -1440, y: 120, width: 1440, height: 900)
    let geometry = NotchGeometry(screen: screen)
    let host = geometry.hostFrame()
    for glass in [false, true] {
      let damping = OriginalAnimationPolicy.shell(opening: true, glass: glass).damping
      let fitted = OriginalLayoutPolicy.fitExpandedShell(
        CGSize(width: 2000, height: 900), in: host.size,
        collapsedSize: geometry.collapsedSize, openingDamping: damping)
      let overshoot = exp(-Double.pi * damping / sqrt(1 - damping * damping))
      let peakSize = CGSize(
        width: fitted.width + (fitted.width - geometry.collapsedSize.width) * overshoot,
        height: fitted.height + (fitted.height - geometry.collapsedSize.height) * overshoot)
      let peakShell = OriginalLayoutPolicy.shellFrame(screen: screen, size: peakSize)
      let peakDock = OriginalLayoutPolicy.dockFrame(shell: peakShell, count: 7, labels: true)
      XCTAssertGreaterThanOrEqual(peakShell.minX, host.minX)
      XCTAssertLessThanOrEqual(peakShell.maxX, host.maxX)
      XCTAssertGreaterThanOrEqual(peakDock.minY - 8, host.minY - 0.0001)
    }
  }
  func testWorkspaceFitPreservesNormalSizeAndHandlesNonfiniteSettings() {
    let normal = CGSize(width: 680, height: 390)
    let host = CGSize(width: 1728, height: 496)
    let collapsed = CGSize(width: 190, height: 32)
    XCTAssertEqual(
      OriginalLayoutPolicy.fitExpandedShell(
        normal, in: host, collapsedSize: collapsed, openingDamping: 0.625), normal)
    let invalid = OriginalLayoutPolicy.fitExpandedShell(
      CGSize(width: CGFloat.infinity, height: CGFloat.nan), in: host,
      collapsedSize: collapsed, openingDamping: .nan)
    XCTAssertTrue(invalid.width.isFinite && invalid.height.isFinite)
    XCTAssertLessThanOrEqual(invalid.height + 42, host.height)
  }

  func testReferenceWorkspacesPreserveTopBandAndFitHost() {
    let baselines: [(OriginalLayoutPolicy.ReferenceWorkspace, CGSize)] = [
      (.calendar, CGSize(width: 584, height: 289)),
      (.emptyTray, CGSize(width: 524, height: 145)),
      (.emptyMusic, CGSize(width: 424, height: 181)),
      (.terminalMedium, CGSize(width: 704, height: 385)),
      (.prompter, CGSize(width: 664, height: 295)),
    ]
    for (workspace, expected) in baselines {
      let baseline = OriginalLayoutPolicy.workspaceSize(workspace, screenWidth: 1728,
        notchWidth: 190, notchHeight: 32, hasNotch: true)
      XCTAssertEqual(baseline, expected)
      let tallerNotch = OriginalLayoutPolicy.workspaceSize(workspace, screenWidth: 1728,
        notchWidth: 190, notchHeight: 38, hasNotch: true)
      XCTAssertEqual(tallerNotch.height - baseline.height, 6)
      let smallScreen = OriginalLayoutPolicy.workspaceSize(workspace, screenWidth: 360,
        notchWidth: 190, notchHeight: 0, hasNotch: false)
      XCTAssertEqual(smallScreen.width, 360)
      XCTAssertEqual(smallScreen.height, baseline.height)
      for glass in [false, true] {
        XCTAssertEqual(OriginalLayoutPolicy.fitExpandedShell(baseline,
          in: CGSize(width: 1728, height: 496), collapsedSize: CGSize(width: 190, height: 32),
          openingDamping: OriginalAnimationPolicy.shell(opening: true, glass: glass).damping), baseline)
      }
    }
  }

}
