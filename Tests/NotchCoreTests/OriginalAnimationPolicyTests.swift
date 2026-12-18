import XCTest

@testable import NotchCore

final class OriginalAnimationPolicyTests: XCTestCase {
  func testShellSprings() {
    XCTAssertEqual(OriginalAnimationPolicy.shell(opening: true, glass: false), .init(0.5, 0.625))
    XCTAssertEqual(OriginalAnimationPolicy.shell(opening: false, glass: false), .init(0.4, 1))
    XCTAssertEqual(OriginalAnimationPolicy.shell(opening: true, glass: true), .init(0.45, 0.76))
    XCTAssertEqual(OriginalAnimationPolicy.shell(opening: false, glass: true), .init(0.38, 0.91))
  }
  func testSpeedAndCloseGuard() {
    XCTAssertEqual(OriginalAnimationPolicy.speed(0), 1)
    XCTAssertEqual(OriginalAnimationPolicy.speed(1), 0.8)
    XCTAssertEqual(OriginalAnimationPolicy.speed(2), 0.65)
    XCTAssertEqual(
      OriginalAnimationPolicy.closeGuard(speed: 1, reduceMotion: false), 0.75, accuracy: 0.0001)
    XCTAssertEqual(OriginalAnimationPolicy.closeGuard(speed: 2, reduceMotion: true), 0.25)
  }
  func testFixedHostUsesScreenCoordinates() {
    let geometry = NotchGeometry(screen: CGRect(x: -1920, y: 100, width: 1920, height: 1080))
    let host = geometry.hostFrame()
    XCTAssertEqual(host.minX, -1920)
    XCTAssertEqual(host.width, 1920)
    XCTAssertEqual(host.height, 496)
    XCTAssertEqual(host.maxY, 1181)
  }
  func testGlassRevealIsBoundedMonotonicAndHasNoOvershoot() {
    var previous = 0.0
    for index in -20...120 {
      let result = OriginalAnimationPolicy.glassReveal(progress: Double(index) / 100)
      XCTAssertGreaterThanOrEqual(result.opacity, previous)
      XCTAssertTrue((0...1).contains(result.opacity))
      XCTAssertTrue((0.94...1).contains(result.scale))
      XCTAssertTrue((0...8).contains(result.offsetY))
      XCTAssertEqual(result.acceptsInput, result.opacity > 0)
      previous = result.opacity
    }
    XCTAssertFalse(OriginalAnimationPolicy.glassReveal(progress: 0.3).acceptsInput)
    XCTAssertEqual(OriginalAnimationPolicy.glassReveal(progress: 0.95).opacity, 1, accuracy: 1e-12)
    XCTAssertEqual(OriginalAnimationPolicy.glassReveal(progress: 1.08).scale, 1)
  }
  func testGlassRevealReduceMotionKeepsVisibilityWithoutMovement() {
    for progress in [0.0, 0.5, 1.0] {
      let regular = OriginalAnimationPolicy.glassReveal(progress: progress)
      let reduced = OriginalAnimationPolicy.glassReveal(progress: progress, reduceMotion: true)
      XCTAssertEqual(regular.opacity, reduced.opacity)
      XCTAssertEqual(reduced.scale, 1)
      XCTAssertEqual(reduced.offsetY, 0)
    }
  }

}
