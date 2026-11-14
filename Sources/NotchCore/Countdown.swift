import Foundation

/// A deadline-based countdown. Pausing freezes the remaining duration.
public struct Countdown {
  public private(set) var duration: TimeInterval
  public private(set) var remaining: TimeInterval
  public private(set) var deadline: Date?

  public init(duration: TimeInterval = 300) {
    self.duration = max(0, duration)
    self.remaining = max(0, duration)
  }

  public var isRunning: Bool { deadline != nil }

  public mutating func start(at now: Date = Date()) {
    guard deadline == nil, remaining > 0 else { return }
    deadline = now.addingTimeInterval(remaining)
  }

  @discardableResult public mutating func update(at now: Date = Date()) -> Bool {
    guard let deadline else { return false }
    remaining = max(0, deadline.timeIntervalSince(now))
    if remaining == 0 {
      self.deadline = nil
      return true
    }
    return false
  }

  public mutating func pause(at now: Date = Date()) {
    _ = update(at: now)
    deadline = nil
  }

  public mutating func reset(duration: TimeInterval? = nil) {
    if let duration { self.duration = max(0, duration) }
    remaining = self.duration
    deadline = nil
  }
}

public struct Stopwatch {
  public private(set) var elapsed: TimeInterval = 0
  public private(set) var startedAt: Date?
  public init() {}
  public var isRunning: Bool { startedAt != nil }
  public func value(at now: Date = Date()) -> TimeInterval {
    elapsed + max(0, startedAt.map { now.timeIntervalSince($0) } ?? 0)
  }
  public mutating func start(at now: Date = Date()) { if startedAt == nil { startedAt = now } }
  public mutating func pause(at now: Date = Date()) {
    elapsed = value(at: now)
    startedAt = nil
  }
  public mutating func reset() {
    elapsed = 0
    startedAt = nil
  }
}

/// Alternates focus and break deadlines, including time elapsed while updates were suspended.
public struct Pomodoro {
  public enum Phase { case focus, rest }
  public let focusDuration: TimeInterval
  public let restDuration: TimeInterval
  public private(set) var phase: Phase = .focus
  public private(set) var remaining: TimeInterval
  public private(set) var deadline: Date?
  public init(focusDuration: TimeInterval = 1500, restDuration: TimeInterval = 300) {
    self.focusDuration = max(1, focusDuration)
    self.restDuration = max(1, restDuration)
    self.remaining = max(1, focusDuration)
  }
  public var isRunning: Bool { deadline != nil }
  public mutating func start(at now: Date = Date()) {
    guard deadline == nil else { return }
    deadline = now.addingTimeInterval(remaining)
  }
  @discardableResult public mutating func update(at now: Date = Date()) -> Bool {
    guard var end = deadline else { return false }
    guard now >= end else {
      remaining = end.timeIntervalSince(now)
      return false
    }
    // Skip complete focus/rest cycles without looping across long sleeps.
    let cycle = focusDuration + restDuration
    let cycles = floor(now.timeIntervalSince(end) / cycle)
    if cycles > 0 { end = end.addingTimeInterval(cycles * cycle) }
    repeat {
      phase = phase == .focus ? .rest : .focus
      end = end.addingTimeInterval(phase == .focus ? focusDuration : restDuration)
    } while now >= end
    remaining = end.timeIntervalSince(now)
    deadline = end
    return true
  }
  public mutating func pause(at now: Date = Date()) {
    _ = update(at: now)
    deadline = nil
  }
  public mutating func reset() {
    phase = .focus
    remaining = focusDuration
    deadline = nil
  }
}
