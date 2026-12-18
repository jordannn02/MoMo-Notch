import AppKit
import NotchCore
import SwiftUI
import UniformTypeIdentifiers

private struct ActivationClickThrough: ViewModifier {
  @ViewBuilder func body(content: Content) -> some View {
    if #available(macOS 15, *) {
      content.allowsWindowActivationEvents(true)
    } else {
      content
    }
  }
}

struct NotchSilhouette: Shape {
  var notchWidth: CGFloat = 190
  var notchHeight: CGFloat = 32
  var floatingIsland = false
  var horizontalVisualInset: CGFloat = 0
  var interactionOnly = false
  var liquidProgress: CGFloat = 0
  var animatableData: AnimatablePair<CGFloat, CGFloat> {
    get { .init(horizontalVisualInset, liquidProgress) }
    set { horizontalVisualInset = newValue.first; liquidProgress = newValue.second }
  }
  @Environment(\.displayScale) private var displayScale

  func path(in rect: CGRect) -> Path {
    if interactionOnly { return Path(rect) }
    let phase = min(1, max(0, liquidProgress))
    let flex = 4 * phase * (1 - phase)
    if floatingIsland {
      // A single top-anchored surface grows from the camera capsule.
      let inset = min(7, notchHeight * 0.2)
      let sideInset = min(max(0, horizontalVisualInset), rect.width / 2)
      let body = CGRect(x: rect.minX + sideInset, y: rect.minY + inset,
                        width: max(0, rect.width - sideInset * 2), height: max(0, rect.height - inset))
      return RoundedRectangle(cornerRadius: min(26 + 24 * flex, body.height / 2), style: .continuous)
        .path(in: body)
    }
    let shoulder = CGFloat(
      NotchCurves.shoulder(
        width: rect.width, height: rect.height,
        notchWidth: notchWidth, notchHeight: notchHeight))
    let radius = CGFloat(NotchCurves.radius(height: rect.height, notchHeight: notchHeight)) + 15 * flex
    var path = UnevenRoundedRectangle(
      topLeadingRadius: 0, bottomLeadingRadius: radius,
      bottomTrailingRadius: radius, topTrailingRadius: 0, style: .continuous
    ).path(in: rect)

    // The shoulders extend beyond the full-width body; they do not inset its sides.
    let diameter = shoulder * 2
    let leftRect = CGRect(x: -diameter, y: 0, width: diameter, height: diameter)
    let rightRect = CGRect(x: rect.maxX, y: 0, width: diameter, height: diameter)
    let leftCutout = UnevenRoundedRectangle(
      topLeadingRadius: 0, bottomLeadingRadius: 0,
      bottomTrailingRadius: 0, topTrailingRadius: shoulder, style: .continuous
    ).path(in: leftRect)
    let rightCutout = UnevenRoundedRectangle(
      topLeadingRadius: shoulder, bottomLeadingRadius: 0,
      bottomTrailingRadius: 0, topTrailingRadius: 0, style: .continuous
    ).path(in: rightRect)
    path.addPath(Rectangle().path(in: leftRect).subtracting(leftCutout).offsetBy(dx: 0, dy: 1))
    path.addPath(Rectangle().path(in: rightRect).subtracting(rightCutout).offsetBy(dx: 0, dy: 1))

    guard displayScale > 0 else { return path }
    func snapped(_ point: CGPoint) -> CGPoint {
      CGPoint(
        x: (point.x * displayScale).rounded(.toNearestOrAwayFromZero) / displayScale,
        y: (point.y * displayScale).rounded(.toNearestOrAwayFromZero) / displayScale)
    }
    var result = Path()
    path.forEach { element in
      switch element {
      case .move(let point): result.move(to: snapped(point))
      case .line(let point): result.addLine(to: snapped(point))
      case .quadCurve(let point, let control):
        result.addQuadCurve(to: snapped(point), control: snapped(control))
      case .curve(let point, let control1, let control2):
        result.addCurve(
          to: snapped(point), control1: snapped(control1), control2: snapped(control2))
      case .closeSubpath: result.closeSubpath()
      }
    }
    return result
  }
}

// Independently drawn from the observed dock lamp silhouette; no bundled app asset.
private struct NookLampIcon: Shape {
  func path(in rect: CGRect) -> Path {
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
      CGPoint(x: rect.minX + x / 125 * rect.width, y: rect.minY + y / 136 * rect.height)
    }
    var path = Path()
    // The triangular shade is an outlined ring, with a separate articulated stem.
    path.move(to: point(0, 17))
    path.addLine(to: point(58, 1))
    path.addQuadCurve(to: point(78, 14), control: point(72, -3))
    path.addLine(to: point(68, 90))
    path.closeSubpath()
    path.move(to: point(24, 24))
    path.addLine(to: point(58, 61))
    path.addLine(to: point(65, 14))
    path.closeSubpath()
    path.move(to: point(76, 10))
    path.addLine(to: point(125, 68))
    path.addLine(to: point(75, 119))
    path.addLine(to: point(67, 109))
    path.addLine(to: point(112, 67))
    path.addLine(to: point(73, 22))
    path.closeSubpath()
    path.addRect(CGRect(x: point(8, 116).x, y: point(8, 116).y,
                        width: rect.width * 112 / 125, height: rect.height * 20 / 136))
    return path
  }
}

private struct NotchContentEffect: ViewModifier {
  let active: Bool
  func body(content: Content) -> some View {
    content.scaleEffect(active ? 0.75 : 1, anchor: UnitPoint(x: 0.5, y: -0.25))
      .opacity(active ? 0 : 1).blur(radius: active ? 30 : 0).zIndex(active ? -1 : 0)
  }
}

private struct GlassContentReveal: AnimatableModifier {
  var progress: Double
  let reduceMotion: Bool
  var animatableData: Double {
    get { progress }
    set { progress = newValue }
  }
  func body(content: Content) -> some View {
    let reveal = OriginalAnimationPolicy.glassReveal(
      progress: progress, reduceMotion: reduceMotion)
    content.opacity(reveal.opacity)
      .scaleEffect(reveal.scale, anchor: .top)
      .offset(y: reveal.offsetY)
      .allowsHitTesting(reveal.acceptsInput)
      .accessibilityHidden(reveal.opacity == 0)
  }
}

struct NotchView: View {
  @ObservedObject var state: PanelState
  @EnvironmentObject var settings: NotchSettings
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private let shelf = ShelfStore.shared
  @State private var targeted = false
  @Namespace private var dockSelection
  private var shellSize: CGSize {
    state.expanded ? state.expandedSize : state.geometry.collapsedSize
  }
  private var expandedSize: CGSize {
    state.expandedSize
  }
  private var silhouette: NotchSilhouette {
    NotchSilhouette(
      notchWidth: state.geometry.collapsedSize.width, notchHeight: state.geometry.collapsedSize.height,
      floatingIsland: state.geometry.usesFloatingNotchLayout,
      horizontalVisualInset: state.expanded ? 0 : state.geometry.collapsedVisualInset,
      liquidProgress: settings.glass && state.expanded && !reduceMotion ? 1 : 0)
  }
  private var interactionShape: NotchSilhouette {
    var shape = silhouette
    shape.interactionOnly = !state.expanded
    return shape
  }
  private func contentAnimation(_ spring: OriginalAnimationPolicy.Spring, delay: Double = 0)
    -> Animation
  {
    if reduceMotion { return .easeInOut(duration: OriginalAnimationPolicy.reducedMotionDuration) }
    return .spring(
      response: spring.response, dampingFraction: spring.damping, blendDuration: spring.blend
    )
      .delay(delay)
  }
  private var contentTransition: AnyTransition {
    if settings.glass {
      return .modifier(
        active: GlassContentReveal(progress: 0, reduceMotion: reduceMotion),
        identity: GlassContentReveal(progress: 1, reduceMotion: reduceMotion))
    }
    let effect = AnyTransition.modifier(
      active: NotchContentEffect(active: true), identity: NotchContentEffect(active: false))
    return .asymmetric(
      insertion: effect.animation(
        contentAnimation(
          OriginalAnimationPolicy.contentInsertion,
          delay: OriginalAnimationPolicy.contentInsertionDelay)),
      removal: effect.animation(contentAnimation(OriginalAnimationPolicy.contentRemoval)))
  }
  var body: some View {
    VStack(spacing: 0) {
      ZStack(alignment: .top) {
        if state.expanded {
          VStack(spacing: 0) {
            topBar
            workspaceContent.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
              .padding(.top, state.workspaceTopSpacing)
          }
          .padding(.horizontal, 12).padding(.top, 1).padding(.bottom, 12)
          .frame(width: expandedSize.width, height: expandedSize.height, alignment: .top)
          .transition(contentTransition)
        } else {
          Color.clear
        }
      }
      .frame(width: shellSize.width, height: shellSize.height, alignment: .top)
      .background {
        if settings.glass {
          NotchLens(shape: silhouette)
            .overlay {
              if !reduceMotion {
                NotchCaustic(progress: state.expanded ? 1 : 0)
              }
            }
            .opacity(state.expanded ? 1 : 0)
            .background(silhouette.fill(.black.opacity(state.expanded ? 0 : 1)))
        }
      }
      .background(silhouette.fill(.black.opacity(0.001)))
      .clipShape(silhouette)
      .background {
        if !settings.glass {
          // ShadowedNotchShapeView.body, build 2076: a shape-style shadow, outside the content mask.
          silhouette.fill(.black.shadow(.drop(
            color: .black.opacity(state.expanded ? 0.75 : 0),
            radius: state.expanded ? 20 : 0, x: 0, y: state.expanded ? 8 : 0)))
        }
      }
      .contentShape(interactionShape)
      .overlay {
        if targeted {
          silhouette.stroke(.white.opacity(0.5), lineWidth: 1).allowsHitTesting(false)
        }
      }
      .onDrop(of: [UTType.fileURL.identifier], isTargeted: $targeted, perform: acceptDrop)
      .onChange(of: targeted) { _, value in
        if value {
          state.dropTarget = true
          if !(state.expanded && state.workspace == .nook && settings.showTray) {
            state.open(.tray)
          }
        }
      }
      if state.expanded {
        Color.clear.frame(
          width: state.dockSize.width,
          height: 10)
        navigation.transition(settings.glass && !reduceMotion
          ? .scale(scale: 0.82, anchor: .top).combined(with: .opacity) : .opacity)
      }
    }
    .foregroundStyle(.white).preferredColorScheme(.dark)
    .defaultAppStorage(AppPreferences.standard)
    .accessibilityElement(children: .contain)
    .accessibilityLabel("MoMo Notch \(state.expanded ? state.workspace.title:"已收合")")
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .overlay(alignment: .top) {
      if !state.expanded {
        collapsed.frame(width: state.geometry.collapsedHitSize.width,
                        height: state.geometry.collapsedHitSize.height)
      }
    }
    .modifier(ActivationClickThrough())
    .contextMenu {
      Button(state.pinned ? "取消固定" : "固定展開") { state.pinned.toggle() }
      Button("收合") {
        state.pinned = false
        state.close()
      }
      Button("剪貼簿歷程") { state.open(.clipboard) }
      Button("加入檔案⋯") { shelf.pickFiles() }
      Menu("更多工具") {
        ForEach([Workspace.notes, .todos, .timer, .mirror, .shortcuts, .downloads]) { workspace in
          Button {
            state.open(workspace)
          } label: {
            Label(workspace.title, systemImage: workspace.icon)
          }
        }
      }
      Divider()
      Button("設定⋯") { AppDelegate.shared?.openSettings() }
    }
    .onExitCommand {
      if state.workspace != .nook && state.canGoBack {
        state.goBack()
      } else {
        state.pinned = false
        state.close()
      }
    }
  }
  private var topBar: some View {
    HStack(spacing: 8) {
      if state.workspace != .nook {
        Button {
          state.goBack()
        } label: {
          Label("返回 \(state.backDestination?.title ?? Workspace.nook.title)", systemImage: "chevron.left")
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(.white.opacity(0.08), in: Capsule())
        }.buttonStyle(.plain).keyboardShortcut("[", modifiers: .command)
          .accessibilityIdentifier("workspace.back")
        Spacer(minLength: state.geometry.physicalWidth)
        Menu {
          Button("回到 Nook") { state.selectWorkspace(.nook) }
          Divider()
          ForEach(Workspace.allCases) { workspace in
            Button { state.selectWorkspace(workspace) } label: {
              Label(workspace.title, systemImage: workspace.icon)
            }
          }
        } label: {
          Image(systemName: "square.grid.2x2").font(.system(size: 12, weight: .semibold))
            .padding(6)
            .contentShape(Rectangle())
        }.menuStyle(.borderlessButton).fixedSize()
          .padding(.trailing, state.workspace == .tray ? 160 : 0)
          .accessibilityLabel("切換工具").accessibilityIdentifier("workspace.switcher")
      } else {
        Button { state.selectWorkspace(.clipboard) } label: {
          Image(systemName: "clipboard")
            .font(.system(size: 12, weight: .medium)).frame(width: 28, height: 28)
            .background(.blue.opacity(0.2), in: Circle())
        }.buttonStyle(.plain).help("剪貼簿歷程")
          .accessibilityLabel("剪貼簿歷程").accessibilityIdentifier("clipboard.open")
        Spacer(minLength: state.geometry.physicalWidth)
      }
    }.frame(height: OriginalLayoutPolicy.topBarHeight(
      physicalHeight: state.geometry.contentTopInset,
      hasNotch: state.geometry.hasPhysicalNotch))
  }
  private var collapsed: some View {
    Button {
      state.manuallyOpened = true
      state.open()
    } label: {
      // A fully transparent native window region does not receive physical mouse events.
      Color.black.opacity(0.01).frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel("展開 MoMo Notch")
  }
  @ViewBuilder private var workspaceContent: some View {
    switch state.workspace {
    case .nook: DashboardView(openTray: { state.selectWorkspace(.tray) },
      openClipboard: { state.selectWorkspace(.clipboard) })
    case .tray: TrayWorkspaceView()
    case .clipboard: ClipboardWorkspaceView()
    case .music: MediaWorkspaceView()
    case .calendar: CalendarWorkspaceView()
    case .prompter: PrompterWorkspaceView(pinned: $state.pinned)
    case .terminal: NativeTerminalWorkspace()
    case .downloads: FileToolsWorkspaceView()
    case .agents: AgentsWorkspaceView()
    default:
      if let tool = state.workspace.utility { UtilityWorkspaceView(tool: tool) }
    }
  }
  private var navigation: some View {
    HStack(spacing: 0) {
      ForEach(settings.visibleWorkspaces) {
        workspace in
        if workspace == .tray {
          TrayDockItem(selected: state.workspace == .tray, labels: settings.showDockLabels,
                       glass: settings.glass, selection: dockSelection) { state.selectWorkspace(.tray) }
        } else {
          DockWorkspaceButton(workspace: workspace, selected: state.workspace == workspace,
                              labels: settings.showDockLabels, glass: settings.glass,
                              selection: dockSelection) { state.selectWorkspace(workspace) }
        }
      }
    }
    .frame(
      width: state.dockSize.width,
      height: state.dockSize.height
    )
    .background {
      if settings.glass {
        NotchLens(shape: Capsule())
      } else {
        Capsule().fill(.black).overlay(Capsule().stroke(.white.opacity(0.1), lineWidth: 1))
      }
    }
    .clipShape(Capsule())
    .shadow(color: .black.opacity(0.35), radius: 6, x: 0, y: 2)
  }
  private func acceptDrop(_ providers: [NSItemProvider]) -> Bool {
    for provider in providers {
      provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
        let url: URL?
        if let data = item as? Data {
          url = URL(dataRepresentation: data, relativeTo: nil)
        } else if let value = item as? URL {
          url = value
        } else {
          url = nil
        }
        if let url {
          Task { @MainActor in
            shelf.add([url])
            if !(state.expanded && state.workspace == .nook && settings.showTray) {
              state.open(.tray)
            }
          }
        }
      }
    }
    return !providers.isEmpty
  }
}

// Shelf changes invalidate this dock item, not the outer shell or other tabs.
private struct TrayDockItem: View {
  @ObservedObject private var shelf = ShelfStore.shared
  let selected: Bool
  let labels: Bool
  let glass: Bool
  let selection: Namespace.ID
  let action: () -> Void
  var body: some View {
    DockWorkspaceButton(workspace: .tray, selected: selected, labels: labels,
                        glass: glass, selection: selection, fileCount: shelf.items.count,
                        action: action)
  }
}

private struct DockWorkspaceButton: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @EnvironmentObject private var settings: NotchSettings
  @State private var mousePressed = false
  @State private var hovered = false
  let workspace: Workspace
  let selected: Bool
  let labels: Bool
  let glass: Bool
  let selection: Namespace.ID
  var fileCount: Int? = nil
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        if workspace == .nook {
          NookLampIcon().fill().frame(width: 12.5, height: 13.6)
        } else {
          Image(systemName: workspace.icon).font(.system(size: 12.5, weight: .semibold))
        }
        if selected && labels {
          Text(workspace.title).font(.system(size: 11, weight: .semibold))
            .lineLimit(1).minimumScaleFactor(0.8).transition(.opacity)
          if let fileCount {
            Text(fileCount > 99 ? "99+" : String(fileCount))
              .font(.system(size: 9, weight: .semibold)).monospacedDigit()
              .frame(minWidth: 14, minHeight: 14)
              .padding(.horizontal, fileCount > 9 ? 2 : 0)
              .background(.white.opacity(0.13), in: Capsule())
          }
        }
      }
      .frame(width: selected && labels ? 94 : 28, height: 28)
      .foregroundStyle(.white.opacity(selected || hovered ? 1 : 0.68))
      .scaleEffect(hovered && !selected && !reduceMotion ? 1.12 : 1)
      .background {
        Capsule()
          .fill(LinearGradient(colors: [.white.opacity(0.26), .cyan.opacity(0.14)],
                               startPoint: .topLeading, endPoint: .bottomTrailing))
          .overlay(Capsule().strokeBorder(.white.opacity(0.38), lineWidth: 0.8))
          .opacity(hovered ? (selected ? 0.48 : 1) : 0)
          .allowsHitTesting(false)
      }
      .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: hovered)
      .background {
        if selected {
          if glass {
            if reduceMotion {
              DockLens()
            } else {
              DockLens()
                .transition(.modifier(active: LensStretch(amount: 1), identity: LensStretch(amount: 0)))
                .matchedGeometryEffect(id: "dockSelection", in: selection)
            }
          } else {
            Capsule().fill(.white.opacity(0.13)).matchedGeometryEffect(id: "dockSelection", in: selection)
          }
        }
      }
      // Include half each gap in the label, keeping the original visual centers.
      .padding(.leading, settings.visibleWorkspaces.first == workspace ? 2 : 1.5)
      .padding(.trailing, settings.visibleWorkspaces.last == workspace ? 2 : 1.5)
      .padding(.vertical, 2)
      .contentShape(Rectangle())
    }
    .buttonStyle(DockPress(glass: glass, mousePressed: mousePressed)).help(workspace.title)
    .overlay {
      DockMouseTarget(pressed: $mousePressed, hovered: $hovered, action: action)
        .accessibilityHidden(true)
    }
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityLabel(fileCount.map { "\(workspace.title)，\($0) 個檔案" } ?? workspace.title)
    .accessibilityIdentifier("workspace.\(workspace.rawValue)")
  }
}
