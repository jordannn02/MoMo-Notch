from pathlib import Path
root = Path(__file__).resolve().parents[3]
view = (root / 'Sources/MoMoNotch/NotchView.swift').read_text()
policy = (root / 'Sources/NotchCore/OriginalAnimationPolicy.swift').read_text()
modifiers = view[view.index('private struct NotchContentEffect:'):view.index('struct NotchView:')]
(root / 'docs/verification/click-delivery-0.1.6/ProductionTransitions.swift').write_text('import AppKit\nimport SwiftUI\n' + policy + '\n' + modifiers.replace('private struct ', 'struct '))

controller = (root / 'Sources/MoMoNotch/NotchPanelController.swift').read_text()
host = controller[controller.index('struct PanelHitRegionTracker {'):controller.index('@MainActor\nfinal class NotchPanelController:')]
stubs = """
@MainActor final class PanelState {
  var expanded = false
  var hitRegions: [CGRect] = []
}
@MainActor final class NotchSettings {
  static let shared = NotchSettings()
  var glass = false
  var animationSpeed = 0
}
"""
(root / 'docs/verification/click-delivery-0.1.6/ProductionHosting.swift').write_text('import AppKit\nimport SwiftUI\n' + stubs + host.replace('private final class NotchHostingView', 'final class NotchHostingView'))
