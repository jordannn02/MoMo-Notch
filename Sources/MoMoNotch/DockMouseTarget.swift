import AppKit
import SwiftUI

/// The native view follows the animated button. The panel owns the press so
/// changing key focus or moving the dock can't redirect its mouse-up.
struct DockMouseTarget: NSViewRepresentable {
  @Binding var pressed: Bool
  @Binding var hovered: Bool
  let action: () -> Void

  func makeNSView(context: Context) -> TargetView {
    let view = TargetView()
    view.setAccessibilityElement(false)
    return view
  }

  func updateNSView(_ view: TargetView, context: Context) {
    view.pressChanged = { pressed = $0 }
    view.hoverChanged = { hovered = $0 }
    view.action = action
  }

  final class TargetView: NSView {
    var pressChanged: ((Bool) -> Void)?
    var hoverChanged: ((Bool) -> Void)?
    var action: (() -> Void)?
    private var tracking: NSTrackingArea?

    override func viewWillMove(toWindow newWindow: NSWindow?) {
      (window?.contentView as? NotchHostingView)?.dockTargets.remove(self)
      super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      (window?.contentView as? NotchHostingView)?.dockTargets.add(self)
    }

    override func updateTrackingAreas() {
      super.updateTrackingAreas()
      if let tracking { removeTrackingArea(tracking) }
      let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
                                owner: self, userInfo: nil)
      addTrackingArea(area)
      tracking = area
    }

    // Enter/exit also fires when a button moves underneath a stationary cursor.
    override func mouseEntered(with event: NSEvent) { refreshHover() }
    override func mouseExited(with event: NSEvent) { refreshHover() }
    private func refreshHover() {
      guard let panel = window as? NotchPanel else { return }
      panel.dockPointer.updateHover(in: panel, at: panel.mouseLocationOutsideOfEventStream)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  }
}

@MainActor
final class DockPointer {
  typealias Target = DockMouseTarget.TargetView
  private(set) weak var hovered: Target?
  private weak var pressed: Target?
  private var start: CGPoint = .zero
  private var originalFrame: CGRect = .zero

  private func target(in panel: NotchPanel, at point: CGPoint) -> Target? {
    guard panel.attachedSheet == nil, let host = panel.contentView as? NotchHostingView else { return nil }
    return host.dockTarget(at: point) as? Target
  }

  private func highlight(_ next: Target?) {
    guard next !== hovered else { return }
    hovered?.hoverChanged?(false)
    hovered = next
    next?.hoverChanged?(true)
  }

  func updateHover(in panel: NotchPanel, at point: CGPoint) {
    highlight(target(in: panel, at: point))
  }

  func reset() {
    pressed?.pressChanged?(false)
    pressed = nil
    highlight(nil)
  }

  private func acceptsRelease(_ point: CGPoint) -> Bool {
    // Only allow jitter AFTER a valid down. No extra hit area outside the dock.
    originalFrame.contains(point) || hypot(point.x - start.x, point.y - start.y) <= 4
  }

  func handle(_ event: NSEvent, in panel: NotchPanel) -> Bool {
    switch event.type {
    case .mouseMoved:
      updateHover(in: panel, at: event.locationInWindow)
      return false
    case .leftMouseDown:
      pressed?.pressChanged?(false)
      pressed = nil
      let point = event.locationInWindow
      let item = target(in: panel, at: point)
      highlight(item)
      guard let item else { return false }
      pressed = item
      start = point
      originalFrame = item.convert(item.bounds, to: nil)
      if !panel.isKeyWindow { panel.makeKey() }
      item.pressChanged?(true)
      return true
    case .leftMouseDragged, .leftMouseUp:
      guard let item = pressed else { return false }
      let inside = acceptsRelease(event.locationInWindow)
      if event.type == .leftMouseDragged {
        item.pressChanged?(inside)
      } else {
        pressed = nil
        item.pressChanged?(false)
        updateHover(in: panel, at: event.locationInWindow)
        if inside, panel.navigationState?.expanded == true, panel.attachedSheet == nil,
           item.window === panel, !item.isHiddenOrHasHiddenAncestor {
          item.action?()
        }
      }
      return true
    default:
      return false
    }
  }
}
