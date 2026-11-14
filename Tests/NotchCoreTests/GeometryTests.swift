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
  }
  func testDisplayWithoutNotchUsesSmallHandle() {
    let geometry = NotchGeometry(
      screen: CGRect(x: 0, y: 0, width: 1920, height: 1080), hasPhysicalNotch: false)
    XCTAssertEqual(geometry.collapsedSize.width, 72)
    XCTAssertEqual(geometry.collapsedSize.height, 6)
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
