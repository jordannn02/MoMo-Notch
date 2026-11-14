import Darwin
import Foundation

// Callbacks are delivered on the main queue. AppEntry emits a 0x1e handshake
// on stderr only after creating a private process group and before execv.
final class OwnedProcessRunner {
  private let process = Process()
  private let stdoutPipe = Pipe()
  private let stderrPipe = Pipe()
  private let lock = NSLock()
  private let onOutput: (String) -> Void
  private let onExit: (Int32) -> Void
  private var stdoutEOF = false
  private var stderrEOF = false
  private var handshakeComplete = false
  private var handshakeFailed = false
  private var cancellationRequested = false
  private var termSent = false
  private var exitStatus: Int32?
  private var exitDelivered = false
  private var polling = false
  private var groupID: pid_t = 0

  init(
    executable: URL, arguments: [String], directory: URL? = nil,
    onOutput: @escaping (String) -> Void, onExit: @escaping (Int32) -> Void
  ) {
    self.onOutput = onOutput
    self.onExit = onExit
    process.executableURL = Bundle.main.executableURL
    process.arguments = ["--run-child", executable.path] + arguments
    process.currentDirectoryURL = directory
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = stdoutPipe
    process.standardError = stderrPipe
  }
  func run() throws {
    guard process.executableURL != nil else {
      throw NSError(
        domain: "MoMoNotch", code: 1, userInfo: [NSLocalizedDescriptionKey: "找不到應用程式執行檔。"])
    }
    stdoutPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
      let data = handle.availableData
      guard !data.isEmpty else {
        handle.readabilityHandler = nil
        self?.lock.lock()
        self?.stdoutEOF = true
        self?.lock.unlock()
        self?.scheduleCheck()
        return
      }
      self?.emit(data)
    }
    stderrPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
      let data = handle.availableData
      guard let self else {
        handle.readabilityHandler = nil
        return
      }
      if data.isEmpty {
        handle.readabilityHandler = nil
        self.lock.lock()
        if !self.handshakeComplete { self.handshakeFailed = true }
        self.stderrEOF = true
        self.lock.unlock()
        self.scheduleCheck()
        return
      }
      self.lock.lock()
      let firstChunk = !self.handshakeComplete && !self.handshakeFailed
      var content = data
      if firstChunk {
        if content.first == 0x1e {
          self.handshakeComplete = true
          content.removeFirst()
        } else {
          self.handshakeFailed = true
        }
      }
      let shouldCancel = self.cancellationRequested && self.handshakeComplete && !self.termSent
      let pid = self.groupID
      if shouldCancel { self.termSent = true }
      self.lock.unlock()
      if !content.isEmpty { self.emit(content) }
      if shouldCancel && pid > 1 { self.terminateGroup(pid) }
      self.scheduleCheck()
    }
    process.terminationHandler = { [weak self] task in
      guard let self else { return }
      self.lock.lock()
      self.exitStatus = task.terminationStatus
      self.lock.unlock()
      self.scheduleCheck()
    }
    do {
      // Hold the lock so a fast handshake cannot observe an unset group ID.
      lock.lock()
      do {
        try process.run()
        groupID = process.processIdentifier
        lock.unlock()
      } catch {
        lock.unlock()
        throw error
      }
    } catch {
      stdoutPipe.fileHandleForReading.readabilityHandler = nil
      stderrPipe.fileHandleForReading.readabilityHandler = nil
      throw error
    }
  }
  func cancel() {
    lock.lock()
    guard !exitDelivered else {
      lock.unlock()
      return
    }
    cancellationRequested = true
    let shouldCancel = handshakeComplete && !termSent && groupID > 1
    let pid = groupID
    if shouldCancel { termSent = true }
    lock.unlock()
    if shouldCancel { terminateGroup(pid) }
    scheduleCheck()
  }
  private func terminateGroup(_ pid: pid_t) {
    // The helper's handshake proves the process group belongs to this launch.
    _ = kill(-pid, SIGTERM)
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) { [weak self] in
      guard let self else { return }
      self.lock.lock()
      let stillOwned = self.termSent && !self.exitDelivered
      self.lock.unlock()
      if stillOwned, kill(-pid, 0) == 0 || (stillOwned && errno == EPERM) {
        _ = kill(-pid, SIGKILL)
      }
      self.scheduleCheck()
    }
  }
  private func emit(_ data: Data) {
    let text = String(decoding: data, as: UTF8.self)
    DispatchQueue.main.async { [onOutput] in onOutput(text) }
  }
  private func scheduleCheck() {
    lock.lock()
    guard !polling && !exitDelivered else {
      lock.unlock()
      return
    }
    polling = true
    lock.unlock()
    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.05) { [self] in checkExit()
    }
  }
  private func checkExit() {
    lock.lock()
    polling = false
    guard let status = exitStatus, !exitDelivered else {
      lock.unlock()
      return
    }
    let ready = handshakeComplete
    let failed = handshakeFailed
    let pid = groupID
    let drained = stdoutEOF && stderrEOF
    lock.unlock()
    // Wait for both pipes to reach EOF before the final callback, so the
    // last output chunks cannot be discarded after a fast process exit.
    guard (ready || failed) && drained else {
      scheduleCheck()
      return
    }
    if ready && pid > 1 {
      errno = 0
      if kill(-pid, 0) == 0 || errno == EPERM {
        scheduleCheck()
        return
      }
    }
    lock.lock()
    guard !exitDelivered else {
      lock.unlock()
      return
    }
    exitDelivered = true
    lock.unlock()
    stdoutPipe.fileHandleForReading.readabilityHandler = nil
    stderrPipe.fileHandleForReading.readabilityHandler = nil
    DispatchQueue.main.async { [onExit] in onExit(status) }
  }
}
