import SwiftUI

struct NotchLens<S: Shape>: View {
  let shape: S
  @Environment(\.accessibilityReduceTransparency) private var opaque

  var body: some View {
    Group {
      if opaque {
        shape.fill(Color(white: 0.10))
      } else if #available(macOS 26, *) {
        Color.clear.glassEffect(.regular, in: shape)
      } else {
        shape.fill(.ultraThinMaterial)
      }
    }
    .environment(\.colorScheme, .dark)
    .overlay(shape.fill(LinearGradient(
      colors: [.black.opacity(0.17), .black.opacity(0.36), .black.opacity(0.26)],
      startPoint: .top, endPoint: .bottom)))
    .overlay(shape.stroke(LinearGradient(
      colors: [.white.opacity(0.52), .white.opacity(0.06), .white.opacity(0.28)],
      startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
    .allowsHitTesting(false).accessibilityHidden(true)
  }
}

/// Travel with the presentation value in either direction, including an interrupted close.
struct NotchCaustic: View, Animatable {
  var progress: Double
  var animatableData: Double {
    get { progress }
    set { progress = newValue }
  }
  var body: some View {
    let p = min(1, max(0, progress))
    let intensity = 4 * p * (1 - p)
    GeometryReader { proxy in
      let width = proxy.size.width
      Ellipse()
        .fill(LinearGradient(colors: [.cyan, .indigo, .pink, .orange],
                             startPoint: .leading, endPoint: .trailing))
        .frame(width: width * 0.68, height: 42)
        .blur(radius: 18)
        .position(x: width * (0.25 + p * 0.5), y: proxy.size.height + 2)
        .opacity(intensity * 0.72)
    }
    .allowsHitTesting(false).accessibilityHidden(true)
  }
}

/// Stretch only the moving highlight. Keep label metrics and button hit frames intact.
struct LensStretch: AnimatableModifier {
  var amount: Double
  var animatableData: Double {
    get { amount }
    set { amount = newValue }
  }
  func body(content: Content) -> some View {
    let p = min(1, max(0, amount))
    let stretch = 4 * p * (1 - p)
    content.scaleEffect(x: 1 + 0.22 * stretch, y: 1 - 0.10 * stretch)
      .brightness(0.10 * stretch)
  }
}

struct DockLens: View {
  @Environment(\.accessibilityReduceTransparency) private var opaque
  var body: some View {
    Capsule()
      .fill(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.10), .white.opacity(0.20)],
                           startPoint: .top, endPoint: .bottom))
      .background {
        if !opaque {
          EllipticalGradient(colors: [.cyan.opacity(0.40), .indigo.opacity(0.22), .clear],
                             center: .bottom, endRadiusFraction: 0.75)
            .clipShape(Capsule())
        }
      }
      .overlay(Capsule().strokeBorder(LinearGradient(
        colors: [.white.opacity(0.75), .white.opacity(0.10), .white.opacity(0.45)],
        startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8))
      .allowsHitTesting(false).accessibilityHidden(true)
  }
}

struct DockPress: ButtonStyle {
  let glass: Bool
  var mousePressed: Bool = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  func makeBody(configuration: Configuration) -> some View {
    let pressed = mousePressed || configuration.isPressed
    let compress = !reduceMotion && pressed
    configuration.label
      .scaleEffect(compress ? 0.91 : 1)
      .contentShape(Rectangle())
      .brightness(pressed ? 0.17 : 0)
      .animation(!reduceMotion ? .spring(response: glass ? 0.23 : 0.16, dampingFraction: 0.78) : nil,
                 value: pressed)
  }
}
