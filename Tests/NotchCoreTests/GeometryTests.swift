import CoreGraphics
import XCTest

@testable import NotchCore

final class GeometryTests: XCTestCase {
  func testCollapsedPanelFitsPhysicalNotchWithoutSideDecorations() {
    let geometry = NotchGeometry(
      screen: CGRect(x: 0, y: 0, width: 1728, height: 1117), physicalWidth: 185, physicalHeight: 38)
    XCTAssertEqual(geometry.collapsedSize.width, 185)
    XCTAssertEqual(geometry.collapsedSize.height, 38)
    XCTAssertEqual(geometry.frame(expanded: false).maxY, 1117)
    XCTAssertFalse(geometry.usesFloatingNotchLayout)
  }
  func testDisplayGeometryUsesMeasuredCameraGapAndSafeInset() {
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 993)
    let geometry = NotchGeometry(
      screen: screen, topSafeInset: 40,
      auxiliaryTopLeft: CGRect(x: 0, y: 953, width: 726.5, height: 40),
      auxiliaryTopRight: CGRect(x: 785.5, y: 953, width: 726.5, height: 40))
    XCTAssertTrue(geometry.hasPhysicalNotch)
    XCTAssertTrue(geometry.usesFloatingNotchLayout)
    XCTAssertEqual(geometry.physicalWidth, 59)
    XCTAssertEqual(geometry.physicalHeight, 40)
    XCTAssertEqual(geometry.collapsedSize, CGSize(width: 83, height: 40))
    XCTAssertEqual(geometry.frame(expanded: false), CGRect(x: 714.5, y: 953, width: 83, height: 40))
    XCTAssertEqual(geometry.layoutScreen, screen)
    XCTAssertEqual(geometry.contentTopInset, 56)
    for progress in [0.0, 0.25, 0.5, 0.75, 1.0] {
      XCTAssertEqual(geometry.frame(progress: progress).maxY, screen.maxY)
    }
    let shell = OriginalLayoutPolicy.shellFrame(screen: geometry.layoutScreen,
                                               size: CGSize(width: 760, height: 396))
    XCTAssertEqual(shell.maxY, geometry.hostFrame().maxY)
    XCTAssertLessThan(shell.maxY - geometry.contentTopInset,
                      screen.maxY - geometry.physicalHeight)

  }
  func testIslandClickTargetsExtendOutsidePhysicalCamera() {
    let geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1512, height: 993),
                                 physicalWidth: 59, physicalHeight: 40)
    let frame = geometry.frame(expanded: false)
    let leftWing = CGPoint(x: geometry.screen.midX - 35.5, y: geometry.screen.maxY - 22)
    let rightWing = CGPoint(x: geometry.screen.midX + 35.5, y: geometry.screen.maxY - 22)
    XCTAssertEqual(geometry.collapsedSize.width - 2 * geometry.collapsedVisualInset, 59)
    XCTAssertEqual(geometry.collapsedVisualInset, 12)
    XCTAssertTrue(frame.contains(leftWing))
    XCTAssertTrue(frame.contains(rightWing))
    XCTAssertGreaterThan(abs(leftWing.x - geometry.screen.midX), geometry.physicalWidth / 2)
    XCTAssertGreaterThan(abs(rightWing.x - geometry.screen.midX), geometry.physicalWidth / 2)
  }
  func testCollapsedHitRegionLeavesNearbyMenuItemsClickable() {
    for width in [59.0, 185.0, 190.0] {
      let screen = CGRect(x: -1512, y: 200, width: 1512, height: 993)
      let geometry = NotchGeometry(screen: screen, physicalWidth: width, physicalHeight: 40)
      let hit = OriginalLayoutPolicy.shellFrame(screen: screen, size: geometry.collapsedHitSize)
      for side in [-1.0, 1.0] {
        XCTAssertTrue(hit.contains(CGPoint(x: screen.midX + side * (width / 2 + 6), y: screen.maxY - 20)))
        XCTAssertFalse(hit.contains(CGPoint(x: screen.midX + side * (width / 2 + 13), y: screen.maxY - 20)))
        XCTAssertFalse(hit.contains(CGPoint(x: screen.midX + side * (width / 2 + 30), y: screen.maxY - 20)))
      }
    }
  }
  func testDisplayGeometryPreservesSafeInsetWhenOnlyWidthNeedsFallback() {
    let geometry = NotchGeometry(
      screen: CGRect(x: 0, y: 0, width: 1512, height: 993), topSafeInset: 23,
      auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
    XCTAssertTrue(geometry.hasPhysicalNotch)
    XCTAssertEqual(geometry.collapsedSize, CGSize(width: 190, height: 23))
  }
  func testDisplayWithoutNotchUsesSmallHandle() {
    let geometry = NotchGeometry(
      screen: CGRect(x: 1512, y: -87, width: 1920, height: 1080), topSafeInset: 0,
      auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
    XCTAssertFalse(geometry.hasPhysicalNotch)
    XCTAssertFalse(geometry.usesFloatingNotchLayout)
    XCTAssertEqual(geometry.physicalWidth, 0)
    XCTAssertEqual(geometry.physicalHeight, 0)
    XCTAssertEqual(geometry.collapsedSize, CGSize(width: 72, height: 6))
    XCTAssertEqual(geometry.hostFrame(), CGRect(x: 1512, y: 498, width: 1920, height: 496))
    XCTAssertEqual(geometry.frame(expanded: false).midX, 2472)
  }
  func testHostDoesNotExtendBelowShortDisplay() {
    let screen = CGRect(x: -640, y: 200, width: 640, height: 360)
    let geometry = NotchGeometry(screen: screen, hasPhysicalNotch: false)
    let host = geometry.hostFrame()
    XCTAssertEqual(host.minY, screen.minY)
    XCTAssertEqual(host.maxY, screen.maxY + 1)
    XCTAssertEqual(geometry.frame(expanded: true, height: 600).height, screen.height)
  }
  func testFrameUsesSelectedDisplayOriginAndTopEdge() {
    let geometry = NotchGeometry(screen: CGRect(x: -1920, y: 300, width: 1920, height: 1080))
    let frame = geometry.frame(expanded: true)
    XCTAssertEqual(frame.midX, -960)
    XCTAssertEqual(frame.maxY, 1380)
  }
  func testNarrowDisplayConstrainsWidth() {
    let geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 600, height: 900))
    XCTAssertEqual(geometry.frame(expanded: true, width: 1000).width, 568)
  }
  func testShelfDeduplicatesNormalizedPathsAndPreservesOrder() {
    let records = ShelfRules.adding(["/tmp/a", "/tmp/../tmp/a", "/tmp/b"], to: [])
    XCTAssertEqual(records.map(\.path), ["/tmp/a", "/tmp/b"])
    XCTAssertEqual(ShelfRules.adding(["/tmp/a"], to: records), records)
  }
}
