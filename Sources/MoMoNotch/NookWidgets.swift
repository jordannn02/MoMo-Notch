import AppKit
import SwiftUI

private enum NookWidgetStyle {
  // Assets.car metadata: nonShockingWhite, Display P3 (254/255, 254/255, 254/255, 1).
  static let foreground = Color(.displayP3, red: 254 / 255, green: 254 / 255, blue: 254 / 255)
}

struct DashboardView: View {
  var openTray: () -> Void
  var openClipboard: () -> Void
  @EnvironmentObject var settings: NotchSettings
  var body: some View {
    if settings.showMedia || settings.showPulse || settings.showTray || settings.showTimer || settings.showTodos || settings.showClipboard {
      ViewThatFits(in: .horizontal) {
        widgetRow
        ScrollView(.horizontal) { widgetRow }
      }
    } else {
      EmptyCard(icon: "square.grid.2x2", title: "選擇 Nook 小工具", detail: "在設定中加入音樂、系統狀態、File Tray 或待辦事項。")
    }
  }

  private var widgetRow: some View {
    HStack(alignment: .center, spacing: 0) {
      if settings.showMedia {
        MediaCardView().padding(.horizontal, 12).frame(width: 250)
          .overlay(alignment: .trailing) {
            if settings.showPulse || settings.showTray || settings.showTimer || settings.showTodos || settings.showClipboard { widgetDivider }
          }
      }
      if settings.showPulse {
        PulseCardView().padding(.horizontal, 12).frame(width: 200)
          .overlay(alignment: .trailing) {
            if settings.showTray || settings.showTimer || settings.showTodos || settings.showClipboard { widgetDivider }
          }
      }
      if settings.showTray {
        FileTrayWidgetView(openTray: openTray).padding(.horizontal, 12).frame(width: 300)
          .overlay(alignment: .trailing) {
            if settings.showTimer || settings.showTodos || settings.showClipboard { widgetDivider }
          }
      }
      if settings.showTimer {
        TimerWidgetView().padding(.horizontal, 12).frame(width: 300)
          .overlay(alignment: .trailing) { if settings.showTodos || settings.showClipboard { widgetDivider } }
      }
      if settings.showTodos {
        TodoWidgetView().padding(.horizontal, 12).frame(width: 250)
          .overlay(alignment: .trailing) { if settings.showClipboard { widgetDivider } }
      }
      if settings.showClipboard {
        ClipboardWidgetView(openClipboard: openClipboard).padding(.horizontal, 12).frame(width: 250)
      }
    }
    // Runtime baseline: a shared 125pt row with dividers inside the existing widget widths.
    .frame(maxHeight: .infinity)
  }
  private var widgetDivider: some View {
    Rectangle().fill(.white.opacity(0.08)).frame(width: 1, height: 125)
      .accessibilityHidden(true)
  }
}

extension View {
  func card() -> some View {
    padding(14).background(
      LinearGradient(
        colors: [Color.white.opacity(0.065), Color.white.opacity(0.025)], startPoint: .topLeading,
        endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 16)
    ).overlay(RoundedRectangle(cornerRadius: 16).stroke(MoMoTheme.stroke, lineWidth: 1))
  }
}

struct EmptyCard: View {
  var icon: String
  var title: String
  var detail: String
  var body: some View {
    VStack(spacing: 10) {
      Image(systemName: icon).font(.system(size: 30, weight: .light)).foregroundStyle(
        .white.opacity(0.45))
      Text(title).font(.system(size: 15, weight: .semibold))
      Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
        .multilineTextAlignment(.center).frame(maxWidth: 390)
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

struct PulseCardView: View {
  @ObservedObject private var monitor = SystemMonitorService.shared
  @State private var cpuHistory: [Double] = []
  @State private var memoryHistory: [Double] = []

  var body: some View {
    HStack(spacing: 7) {
      metric(
        "CPU", symbol: "cpu", value: monitor.cpuUsage, history: cpuHistory,
        color: Color(.sRGB, red: 0.53, green: 0.89, blue: 0.64))
      metric(
        "記憶體", symbol: "memorychip", value: monitor.memoryUsage, history: memoryHistory,
        color: Color(.sRGB, red: 0.97, green: 0.79, blue: 0.42))
    }
    .contentShape(Rectangle())
    .onTapGesture(count: 2) {
      NSWorkspace.shared.open(
        URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }
    .onAppear { monitor.acquire() }
    .onDisappear { monitor.release() }
    .onChange(of: monitor.cpuUsage) { _, value in append(value, to: &cpuHistory) }
    .onChange(of: monitor.memoryUsage) { _, value in append(value, to: &memoryHistory) }
  }

  private func append(_ value: Double, to history: inout [Double]) {
    guard value.isFinite else { return }
    history.append(min(1, max(0, value)))
    if history.count > 60 { history.removeFirst(history.count - 60) }
  }

  private func metric(
    _ title: String, symbol: String, value: Double, history: [Double], color: Color
  ) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 4) {
        Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.white.opacity(0.9))
        Spacer(minLength: 2)
        Text("\(Int(max(0, min(1, value)) * 100))%")
          .font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit()
          .foregroundStyle(color)
          .lineLimit(1).minimumScaleFactor(0.6)
      }.frame(height: 18)
      Rectangle().fill(.white.opacity(0.07)).frame(height: 1).padding(.top, 7).padding(.bottom, 6)
      // PulseChart: area gradient .28 → .04; straight segments, 1.6pt round stroke.
      ZStack {
        PulseHistoryLine(samples: history, filled: true).fill(
          LinearGradient(colors: [color.opacity(0.28), color.opacity(0.04)],
                         startPoint: .top, endPoint: .bottom))
        PulseHistoryLine(samples: history).stroke(
          color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
      }
      .animation(.spring(response: 0.5, dampingFraction: 1, blendDuration: 0), value: history)
      .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
    }
    .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 8)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(
      Color(.sRGB, white: 0.07, opacity: 1),
      in: RoundedRectangle(cornerRadius: 18, style: .continuous)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(
        .white.opacity(0.08), lineWidth: 0.75)
    )
    .foregroundStyle(NookWidgetStyle.foreground)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityValue("\(Int(max(0, min(1, value)) * 100))%")
    .help(title)
  }
}

private struct PulseHistoryLine: Shape {
  var samples: [Double]
  var filled = false
  func path(in rect: CGRect) -> Path {
    var path = Path()
    // Original PulseChartShape uses a fixed width / 39 interval, anchored at maxX.
    // Retain the bounded 60-sample buffer, drawing the most recent 40 actual observations.
    let visible = Array(samples.suffix(40))
    guard let first = visible.first else { return path }
    let step = rect.width / 39
    let firstX = rect.maxX - CGFloat(visible.count - 1) * step
    path.move(to: CGPoint(x: firstX, y: rect.maxY - CGFloat(first) * rect.height))
    for (index, sample) in visible.enumerated().dropFirst() {
      path.addLine(to: CGPoint(x: firstX + CGFloat(index) * step,
                              y: rect.maxY - CGFloat(sample) * rect.height))
    }
    if visible.count == 1 {
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - CGFloat(first) * rect.height))
    }
    if filled {
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
      path.addLine(to: CGPoint(x: firstX, y: rect.maxY))
      path.closeSubpath()
    }
    return path
  }
}

private struct NookShrinkButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.scaleEffect(configuration.isPressed ? 0.85 : 1).contentShape(Rectangle())
  }
}

private struct InstalledMediaApp: Identifiable {
  let id: String
  let name: String
  let url: URL
  let icon: NSImage
}

@MainActor
private final class InstalledMediaAppCache: ObservableObject {
  static let shared = InstalledMediaAppCache()
  @Published private(set) var apps: [InstalledMediaApp] = []
  @Published private(set) var hasLoaded = false
  private let queue = DispatchQueue(label: "MoMoNotch.media-app-icons", qos: .utility)
  private var expiresAt = Date.distantPast
  private var inFlight: UUID?

  func loadIfNeeded() {
    guard inFlight == nil, Date() >= expiresAt else { return }
    let request = UUID()
    inFlight = request
    // Two supported bundle IDs, one in-flight request, and one shared five-minute cache.
    // LaunchServices and icon retrieval never execute in the SwiftUI render/onAppear path.
    queue.async { [weak self] in
      let apps = [("com.apple.Music", "Music"), ("com.spotify.client", "Spotify")].compactMap {
        id, name -> InstalledMediaApp? in
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        return InstalledMediaApp(id: id, name: name, url: url,
                                 icon: NSWorkspace.shared.icon(forFile: url.path))
      }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.inFlight == request else { return }
        self.apps = apps
        self.hasLoaded = true
        self.expiresAt = Date().addingTimeInterval(300)
        self.inFlight = nil
      }
    }
  }
}

struct MediaCardView: View {
  @ObservedObject private var media = MediaService.shared
  @ObservedObject private var appCache = InstalledMediaAppCache.shared
  var expanded = false

  var body: some View {
    Group {
      if media.title.isEmpty {
        noMedia
      } else {
        VStack(spacing: expanded ? 20 : 0) {
          HStack(alignment: .center, spacing: 14) {
            artwork.frame(width: expanded ? 120 : 101, height: expanded ? 120 : 101)
              .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            VStack(alignment: .center, spacing: 8) {
              VStack(alignment: .center, spacing: 0) {
                Text(media.title).font(.system(size: expanded ? 20 : 14, weight: .semibold))
                if !media.artist.isEmpty {
                  Text(media.artist).font(.system(size: expanded ? 14 : 12, weight: .medium))
                    .foregroundStyle(NookWidgetStyle.foreground.opacity(0.55))
                }
              }.lineLimit(1).truncationMode(.tail).multilineTextAlignment(.center)
              transport
            }.frame(maxWidth: .infinity)
          }
          // Factory Nook settings hide progress; the separate media workspace keeps seeking available.
          if expanded && media.duration > 0 { progress }
        }
      }
    }
    .foregroundStyle(NookWidgetStyle.foreground)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .onAppear { appCache.loadIfNeeded() }
  }

  private var noMedia: some View {
    VStack {
      Text("No app seems to be running").fixedSize(horizontal: false, vertical: true)
        .font(.system(size: 11, weight: .medium)).opacity(0.75)
      Text("Wanna open one?").font(.system(size: 13, weight: .semibold))
      HStack(spacing: 8) {
        if !appCache.hasLoaded {
          ForEach(0..<2, id: \.self) { _ in
            RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.06))
              .frame(width: 38, height: 38).accessibilityHidden(true)
          }
        }
        ForEach(appCache.apps.prefix(3)) { app in
          Button {
            // Launch and permission-bearing media connection happen only after this explicit click.
            NSWorkspace.shared.openApplication(at: app.url, configuration: .init()) { _, error in
              guard error == nil else { return }
              Task { @MainActor in MediaService.shared.connect() }
            }
          } label: {
            Image(nsImage: app.icon).resizable().scaledToFit().frame(width: 38, height: 38)
          }.accessibilityLabel("開啟 \(app.name) 並連接音樂").help(app.name)
        }
        Button {
          // RuntimeWidgets.youtubeAction 0x10017db58 uses OpenURLAction for this exact URL.
          if let url = URL(string: "https://www.youtube.com/") { NSWorkspace.shared.open(url) }
        } label: {
          Canvas { context, size in
            let body = CGRect(x: (size.width - 30.5) / 2, y: (size.height - 20.5) / 2,
                              width: 30.5, height: 20.5)
            context.fill(Path(roundedRect: body, cornerRadius: 5),
                         with: .color(Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)))
            var play = Path()
            play.move(to: CGPoint(x: size.width / 2 - 3, y: size.height / 2 - 4.5))
            play.addLine(to: CGPoint(x: size.width / 2 + 5, y: size.height / 2))
            play.addLine(to: CGPoint(x: size.width / 2 - 3, y: size.height / 2 + 4.5))
            play.closeSubpath()
            context.fill(play, with: .color(.white))
          }.frame(width: 38, height: 38)
        }.accessibilityLabel("在預設瀏覽器開啟 YouTube").help("YouTube")
      }.buttonStyle(NookShrinkButtonStyle())
    }.frame(maxWidth: .infinity)
  }

  private var transport: some View {
    HStack(spacing: 4) {
      Button {
        media.previous()
      } label: {
        Image(systemName: "backward.fill").font(.system(size: 13, weight: .semibold))
          .frame(width: 22, height: 34).contentShape(Rectangle())
      }.accessibilityLabel("上一首")
      Button {
        media.togglePlayback()
      } label: {
        Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
          .font(.system(size: 22, weight: .semibold))
          .frame(width: 34, height: 34).contentShape(Circle())
      }.accessibilityLabel(media.isPlaying ? "暫停" : "播放")
      Button {
        media.next()
      } label: {
        Image(systemName: "forward.fill").font(.system(size: 13, weight: .semibold))
          .frame(width: 22, height: 34).contentShape(Rectangle())
      }.accessibilityLabel("下一首")
    }.frame(height: 34).buttonStyle(NookShrinkButtonStyle())
  }

  private var progress: some View {
    HStack(spacing: 6) {
      Text(time(media.elapsed)).monospacedDigit()
      Slider(
        value: Binding(get: { media.elapsed }, set: { media.seek(to: $0) }),
        in: 0...max(1, media.duration)
      )
      .tint(.white).accessibilityLabel("播放進度")
      Text(time(media.duration)).monospacedDigit()
    }.font(.system(size: 9)).foregroundStyle(.secondary)
  }

  private var artwork: some View {
    Group {
      if let image = media.artwork {
        Image(nsImage: image).resizable().scaledToFill()
      } else {
        Color.white.opacity(0.07).overlay(Image(systemName: "music.note").font(.system(size: 22)))
      }
    }
  }

  private func time(_ seconds: Double) -> String {
    let s = seconds.isFinite ? max(0, Int(seconds)) : 0
    return String(format: "%d:%02d", s / 60, s % 60)
  }
}

struct MediaWorkspaceView: View {
  var body: some View {
    MediaCardView(expanded: true).padding(.horizontal, 55).frame(
      maxWidth: .infinity, maxHeight: .infinity)
  }
}
