import XCTest

@testable import NotchCore

final class NotchCurvesTests: XCTestCase {
  func testHardwareAndExpandedCornerRadii() {
    XCTAssertEqual(NotchCurves.radius(height: 32, notchHeight: 32), 11)
    XCTAssertEqual(NotchCurves.radius(height: 132, notchHeight: 32), 40)
    XCTAssertEqual(NotchCurves.radius(height: 132, notchHeight: 32, fineTune: true), 20)
  }
  func testOvershootDecayIsContinuousAtEndpoints() {
    XCTAssertEqual(NotchCurves.radius(height: 232, notchHeight: 32), 32.75)
    XCTAssertEqual(NotchCurves.interpolate(100, from: 0, to: 100, start: 11, end: 40), 40)
    XCTAssertEqual(
      NotchCurves.interpolate(100.000001, from: 0, to: 100, start: 11, end: 40), 40,
      accuracy: 0.000001)
    XCTAssertEqual(
      NotchCurves.interpolate(-0.000001, from: 0, to: 100, start: 11, end: 40), 11,
      accuracy: 0.000001)
  }
}
