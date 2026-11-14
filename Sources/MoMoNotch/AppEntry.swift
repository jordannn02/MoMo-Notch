import AppKit
import Darwin
import Foundation

@main
struct AppEntry {
  @MainActor static func main() {
    let arguments = CommandLine.arguments
    if arguments.count > 1 && arguments[1] == "--run-child" {
      guard arguments.count > 2, arguments[2].hasPrefix("/") else { exit(125) }
      // Every external command owns its process group, including descendants.
      if setsid() < 0 && getpgrp() != getpid() { exit(125) }
      guard getpgrp() == getpid() else { exit(125) }
      var ready: UInt8 = 0x1e
      guard Darwin.write(STDERR_FILENO, &ready, 1) == 1 else { exit(125) }
      let childArguments = Array(arguments.dropFirst(2))
      var pointers = childArguments.map { strdup($0) }
      pointers.append(nil)
      childArguments[0].withCString { executable in
        pointers.withUnsafeMutableBufferPointer { buffer in
          _ = execv(executable, buffer.baseAddress!)
        }
      }
      pointers.compactMap { $0 }.forEach { free($0) }
      exit(126)
    }
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate
    withExtendedLifetime(delegate) { application.run() }
  }
}
