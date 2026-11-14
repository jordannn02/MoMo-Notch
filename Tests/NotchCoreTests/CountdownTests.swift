import XCTest

@testable import NotchCore

final class CountdownTests: XCTestCase {
  func testDeadlineSurvivesDelayedUpdatesAndCompletesOnce() {
    let start = Date(timeIntervalSince1970: 1000)
    var clock = Countdown(duration: 60)
    clock.start(at: start)
    XCTAssertFalse(clock.update(at: start.addingTimeInterval(40)))
    XCTAssertEqual(clock.remaining, 20, accuracy: 0.001)
    XCTAssertTrue(clock.update(at: start.addingTimeInterval(90)))
    XCTAssertEqual(clock.remaining, 0)
    XCTAssertFalse(clock.update(at: start.addingTimeInterval(91)))
  }

  func testPauseResumeAndReset() {
    let start = Date(timeIntervalSince1970: 1000)
    var clock = Countdown(duration: 60)
    clock.start(at: start)
    clock.pause(at: start.addingTimeInterval(15))
    XCTAssertEqual(clock.remaining, 45, accuracy: 0.001)
    clock.start(at: start.addingTimeInterval(115))
    XCTAssertFalse(clock.update(at: start.addingTimeInterval(135)))
    XCTAssertEqual(clock.remaining, 25, accuracy: 0.001)
    clock.reset(duration: 120)
    XCTAssertEqual(clock.remaining, 120)
    XCTAssertFalse(clock.isRunning)
  }
  func testPomodoroAdvancesAcrossSleepAndPauseResume() {
    let start = Date(timeIntervalSince1970: 1000)
    var clock = Pomodoro(focusDuration: 60, restDuration: 20)
    clock.start(at: start)
    XCTAssertTrue(clock.update(at: start.addingTimeInterval(90)))
    XCTAssertEqual(clock.phase, .focus)
    XCTAssertEqual(clock.remaining, 50, accuracy: 0.001)
    clock.pause(at: start.addingTimeInterval(100))
    clock.start(at: start.addingTimeInterval(200))
    XCTAssertTrue(clock.update(at: start.addingTimeInterval(240)))
    XCTAssertEqual(clock.phase, .rest)
    XCTAssertEqual(clock.remaining, 20, accuracy: 0.001)
    clock.reset()
    XCTAssertEqual(clock.phase, .focus)
    XCTAssertEqual(clock.remaining, 60)
  }

  func testStopwatchUsesElapsedTimeAcrossPause() {
    let start = Date(timeIntervalSince1970: 1000)
    var watch = Stopwatch()
    watch.start(at: start)
    watch.pause(at: start.addingTimeInterval(10))
    watch.start(at: start.addingTimeInterval(100))
    XCTAssertEqual(watch.value(at: start.addingTimeInterval(105)), 15, accuracy: 0.001)
    watch.reset()
    XCTAssertEqual(watch.value(at: start), 0)
  }
}
