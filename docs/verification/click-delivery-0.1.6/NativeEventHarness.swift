import AppKit
import SwiftUI

// No physical input, frontmost activation, application data, or app-global event monitors.
final class FixturePanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}
final class Model: ObservableObject {
  @Published var expanded = false
  var actions = 0
  var animationCompleted = false
}
struct Fixture: View {
  @ObservedObject var model: Model
  var glass: Bool
  var reduced: Bool
  var style: Int
  func animation(_ spring: OriginalAnimationPolicy.Spring, delay: Double = 0) -> Animation {
    reduced ? .easeInOut(duration: OriginalAnimationPolicy.reducedMotionDuration)
      : .spring(response: spring.response, dampingFraction: spring.damping, blendDuration: spring.blend).delay(delay)
  }
  var transition: AnyTransition {
    if glass {
      return .modifier(active: GlassContentReveal(progress: 0, reduceMotion: reduced),
                       identity: GlassContentReveal(progress: 1, reduceMotion: reduced))
    }
    let effect = AnyTransition.modifier(active: NotchContentEffect(active: true), identity: NotchContentEffect(active: false))
    return .asymmetric(insertion: effect.animation(animation(OriginalAnimationPolicy.contentInsertion, delay: OriginalAnimationPolicy.contentInsertionDelay)),
                       removal: effect.animation(animation(OriginalAnimationPolicy.contentRemoval)))
  }
  var button: some View {
    Button { model.actions += 1 } label: {
      Text("Fixture").frame(width: 200, height: 100).background(.purple)
        .contentShape(Rectangle())
    }
  }
  @ViewBuilder var styledButton: some View {
    if style == 0 { button.buttonStyle(.plain) }
    else if style == 1 { button.buttonStyle(.borderless) }
    else { button }
  }
  var body: some View {
    VStack(spacing: 0) {
      ZStack(alignment: .top) {
        if model.expanded {
          VStack(spacing: 0) { styledButton.padding(.top, 30); Spacer() }
            .frame(width: 600, height: 300).transition(transition)
        } else { Color.clear }
      }
      .frame(width: model.expanded ? 600 : 190, height: model.expanded ? 300 : 32, alignment: .top)
      .clipped()
      Spacer(minLength: 0)
    }.frame(width: 700, height: 450)
  }
}
@main struct Run {
  @MainActor static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
    let panel = FixturePanel(contentRect: NSRect(x: -10000, y: -10000, width: 700, height: 450),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.isReleasedWhenClosed = false
    func wait(_ seconds: Double) { RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds)) }
    func click(_ point: NSPoint) {
      for type: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
        let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)!
        panel.sendEvent(event)
        wait(0.008)
      }
    }
    var failures = 0
    for glass in [false, true] {
      for reduced in [false, true] {
        for style in 0...2 {
          for elapsed in [0.18, 0.3, 0.6, 1.3] {
            let model = Model()
            let fixture = Fixture(model: model, glass: glass, reduced: reduced, style: style)
            let host = NotchHostingView(rootView: AnyView(fixture))
            let state = PanelState()
            let screenOrigin = panel.frame.origin
            state.hitRegions = [CGRect(x: screenOrigin.x + 255, y: screenOrigin.y + 418, width: 190, height: 32)]
            host.state = state
            NotchSettings.shared.glass = glass
            _ = host.interactiveRegions
            panel.contentView = host
            panel.orderFrontRegardless()
            wait(0.05)
            host.layoutSubtreeIfNeeded()
            state.expanded = true
            state.hitRegions = [CGRect(x: screenOrigin.x + 50, y: screenOrigin.y + 150, width: 600, height: 300),
              CGRect(x: screenOrigin.x + 100, y: screenOrigin.y + 100, width: 500, height: 40)]
            _ = host.interactiveRegions
            precondition(host.acceptsFirstMouse(for: nil))
            precondition(host.hitTest(NSPoint(x: 5, y: 5)) == nil, "transparent host outside shell rejected")
            withAnimation(fixture.animation(OriginalAnimationPolicy.shell(opening: true, glass: glass)), completionCriteria: .logicallyComplete) {
              model.expanded = true
            } completion: { model.animationCompleted = true }
            wait(elapsed)
            // The broad fixture label overlaps this point throughout its visible reveal.
            // This is a native event delivery test, not a measurement of every real control.
            let completedBeforeClick = model.animationCompleted
            click(NSPoint(x: 350, y: 390))
            let passed = model.actions == 1
            click(NSPoint(x: 5, y: 5))
            precondition(model.actions == 1, "transparent outside click must not trigger a control")
            if !passed { failures += 1 }
            print("CASE|glass=\(glass)|reduced=\(reduced)|style=\(style)|elapsed=\(elapsed)|animationCompleted=\(completedBeforeClick)|actions=\(model.actions)|\(passed ? "PASS" : "FAIL")")
          }
        }
      }
    }
    print("SUMMARY|failures=\(failures)|key=\(panel.isKeyWindow)|active=\(app.isActive)|frontUnchanged=\(front == NSWorkspace.shared.frontmostApplication?.processIdentifier)")
    panel.orderOut(nil)
    panel.close()
    if failures > 0 { exit(1) }
  }
}
