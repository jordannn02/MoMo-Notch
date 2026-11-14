import AppKit
import Darwin
import SwiftTerm
import SwiftUI

/// Holds no strong process reference; callbacks may arrive after the view closes.
private final class TerminalProcessAdapter: LocalProcessDelegate, @unchecked Sendable {
  private let lock = NSLock()
  private var size = winsize(ws_row: 24, ws_col: 80, ws_xpixel: 0, ws_ypixel: 0)
  @MainActor weak var view: TerminalView?
  @MainActor weak var owner: TerminalSession?
  func setSize(_ value: winsize) { lock.lock(); size = value; lock.unlock() }
  func getWindowSize() -> winsize { lock.lock(); defer { lock.unlock() }; return size }
  func dataReceived(slice: ArraySlice<UInt8>) {
    let bytes = Array(slice)
    Task { @MainActor [weak self] in self?.view?.feed(byteArray: bytes[...]) }
  }
  func processTerminated(_ source: LocalProcess, exitCode: Int32?) {
    let id = ObjectIdentifier(source)
    Task { @MainActor [weak self] in self?.owner?.didExit(id: id, code: exitCode) }
  }
  func processFailedToStart(_ source: LocalProcess, error: LocalProcessError) {
    let id = ObjectIdentifier(source)
    Task { @MainActor [weak self] in self?.owner?.didFail(id: id, error: error) }
  }
}

/// Owns the PTY separately from the NSView, allowing reliable teardown even
/// when AppKit or SwiftUI temporarily retain the terminal view.
@MainActor
final class TerminalSession: NSObject, ObservableObject, TerminalViewDelegate {
  @Published private(set) var viewID = UUID()
  @Published private(set) var status = "準備啟動"
  @Published private(set) var showingTerminal = true
  private weak var currentView: TerminalView?
  private var adapter: TerminalProcessAdapter?
  private(set) var process: LocalProcess?

  func makeView() -> TerminalView {
    let terminal = TerminalView(frame: .zero)
    terminal.autoresizingMask = [.width, .height]
    terminal.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
    terminal.nativeBackgroundColor = NSColor(white: 0.035, alpha: 1)
    terminal.nativeForegroundColor = NSColor(white: 0.9, alpha: 1)
    terminal.terminalDelegate = self
    currentView = terminal
    let adapter = TerminalProcessAdapter()
    adapter.view = terminal; adapter.owner = self
    self.adapter = adapter
    let process = LocalProcess(delegate: adapter, dispatchQueue: .main)
    self.process = process
    updateSize(terminal)
    status = "終端機啟動中"
    process.startProcess(executable: "/bin/zsh", args: ["-l"], currentDirectory: NSHomeDirectory())
    if process.running { status = "終端機執行中" }
    DispatchQueue.main.async { [weak terminal] in
      guard let terminal, let window = terminal.window else { return }
      window.makeFirstResponder(terminal)
    }
    return terminal
  }
  func stop() {
    let terminal = currentView
    currentView = nil
    if let terminal, let window = terminal.window,
       let responder = window.firstResponder as? NSView,
       responder === terminal || responder.isDescendant(of: terminal) {
      window.makeFirstResponder(nil)
    }
    terminal?.terminalDelegate = nil
    terminal?.removeFromSuperview()
    adapter?.view = nil; adapter?.owner = nil
    process?.terminate()
    // No NSView owns this process. Dropping it invokes SwiftTerm's reaper,
    // which serializes signals with waitpid to prevent PID reuse races.
    process = nil; adapter = nil
    showingTerminal = false
    status = "終端機已停止"
  }
  func restart() { stop(); viewID = UUID(); showingTerminal = true }
  func clear() {
    guard let terminal = currentView else { return }
    terminal.clearScrollback()
    terminal.feed(text: "\u{1b}[2J\u{1b}[H")
  }
  func copySelection() { currentView?.copy(self) }
  func detach(_ view: TerminalView) { if currentView === view { stop() } }
  func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) { updateSize(source) }
  private func updateSize(_ source: TerminalView) {
    let dimensions = source.terminalDimensions
    let scale = source.window?.backingScaleFactor ?? 1
    var value = winsize(ws_row: UInt16(clamping: max(1, dimensions.rows)),
      ws_col: UInt16(clamping: max(1, dimensions.cols)),
      ws_xpixel: UInt16(clamping: max(0, Int(source.bounds.width * scale))),
      ws_ypixel: UInt16(clamping: max(0, Int(source.bounds.height * scale))))
    adapter?.setSize(value)
    _ = process?.updateWindowSize(&value)
  }
  func send(source: TerminalView, data: ArraySlice<UInt8>) {
    guard currentView === source else { return }
    process?.send(data: data)
  }
  func setTerminalTitle(source: TerminalView, title: String) {}
  func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
  func scrolled(source: TerminalView, position: Double) {}
  func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
  func clipboardCopy(source: TerminalView, content: Data) {
    guard let value = String(data: content, encoding: .utf8) else { return }
    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(value, forType: .string)
  }
  func clipboardRead(source: TerminalView) -> Data? {
    NSPasteboard.general.string(forType: .string)?.data(using: .utf8)
  }
  func didExit(id: ObjectIdentifier, code: Int32?) {
    guard let process, ObjectIdentifier(process) == id else { return }
    status = code.map { "終端機已結束（\($0)）" } ?? "終端機已結束"
  }
  func didFail(id: ObjectIdentifier, error: LocalProcessError) {
    guard let process, ObjectIdentifier(process) == id else { return }
    status = "終端機啟動失敗：\(error)"
  }
}

private struct TerminalHost: NSViewRepresentable {
  @ObservedObject var session: TerminalSession
  final class Coordinator {
    weak var session: TerminalSession?
    init(_ session: TerminalSession) { self.session = session }
  }
  func makeCoordinator() -> Coordinator { Coordinator(session) }
  func makeNSView(context: Context) -> TerminalView { session.makeView() }
  func updateNSView(_ nsView: TerminalView, context: Context) {}
  static func dismantleNSView(_ nsView: TerminalView, coordinator: Coordinator) {
    coordinator.session?.detach(nsView)
  }
}

private struct TerminalActionStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.frame(width: 26, height: 26)
      .background(.white.opacity(configuration.isPressed ? 0.12 : 0.05),
                  in: RoundedRectangle(cornerRadius: 7, style: .continuous))
      .contentShape(Rectangle())
  }
}

struct NativeTerminalWorkspace: View {
  @StateObject private var session = TerminalSession()
  var body: some View {
    VStack(spacing: 6) {
      HStack(spacing: 6) {
        Label(session.status, systemImage: "terminal")
          .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
        Spacer()
        Button { session.clear() } label: { Image(systemName: "trash") }
          .help("清除畫面").accessibilityLabel("清除畫面")
        Button { session.copySelection() } label: { Image(systemName: "doc.on.doc") }
          .help("複製選取").accessibilityLabel("複製選取")
        Button { session.stop() } label: { Image(systemName: "stop.fill") }
          .help("停止終端機").accessibilityLabel("停止終端機")
        Button { session.restart() } label: { Image(systemName: "arrow.clockwise") }
          .help("重新啟動終端機").accessibilityLabel("重新啟動終端機")
      }
      .font(.system(size: 11.5, weight: .semibold)).buttonStyle(TerminalActionStyle())
      Group {
        if session.showingTerminal {
          TerminalHost(session: session).id(session.viewID)
        } else {
          Color.black.overlay(Text("終端機已停止").font(.caption).foregroundStyle(.secondary))
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.08), lineWidth: 1))
    }
    .onAppear { if !session.showingTerminal { session.restart() } }
    .onDisappear { session.stop() }
  }
}
