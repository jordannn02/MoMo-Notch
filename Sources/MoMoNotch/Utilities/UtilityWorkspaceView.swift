@preconcurrency import AVFoundation
import AppKit
import Combine
import SwiftUI

private let accent = Color(red: 0.36, green: 0.84, blue: 0.91)

struct UtilityWorkspaceView: View {
  let tool: UtilityTool
  @ObservedObject private var store = UtilityStore.shared
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Group {
        switch tool {
        case .timer: TimerWorkspace()
        case .notes: NotesWorkspace()
        case .todos: TodoWorkspace()
        case .mirror: MirrorWorkspace()
        case .prompter: PrompterWorkspace()
        case .shortcuts: ShortcutsWorkspace()
        case .terminal: NativeTerminalWorkspace()
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      if !store.storageError.isEmpty {
        Text(store.storageError).font(.caption).foregroundStyle(.orange).lineLimit(2)
      }
    }
    .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(tool == .todos ? Color.clear : Color.black).foregroundStyle(.white)
    .tint(accent)
  }
}

private struct TimerWorkspace: View {
  @ObservedObject var store = UtilityStore.shared
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Picker("模式", selection: $store.timerMode) {
        ForEach(TimerMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
      }.pickerStyle(.segmented).frame(maxWidth: 320)
      HStack(spacing: 28) {
        VStack(spacing: 5) {
          Text(store.timerDisplay).font(.system(size: 50, weight: .medium, design: .rounded))
            .monospacedDigit()
          if store.timerMode == .pomodoro {
            Text(store.pomodoro.phase == .focus ? "專注中 · 25 分鐘" : "休息中 · 5 分鐘").font(.caption)
              .foregroundStyle(.secondary)
          }
        }.frame(width: 220)
        VStack(alignment: .leading, spacing: 10) {
          if store.timerMode == .countdown {
            Text("輸入分鐘或分:秒").font(.caption).foregroundStyle(.secondary)
            HStack {
              TextField("例如 5:30", text: $store.timerInput).textFieldStyle(.roundedBorder).frame(
                width: 120
              ).onSubmit { store.setTimer() }
              Button("設定") { store.setTimer() }
            }
          } else if store.timerMode == .pomodoro {
            Text("專注 25 分鐘，休息 5 分鐘，自動交替。")
              .font(.caption).foregroundStyle(.secondary)
          }
          HStack {
            Button(store.selectedTimerRunning ? "暫停" : "開始") { store.toggleSelectedTimer() }
              .buttonStyle(.borderedProminent)
            Button("重設") { store.resetSelectedTimer() }
          }
          Text(store.timerMessage).font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
      }.frame(maxHeight: .infinity)
    }
  }
}

struct TimerWidgetView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ObservedObject private var store = UtilityStore.shared
  @State private var dragOrigin: Double?
  private var timerTint: Color {
    store.timerMode != .stopwatch && store.timerBreakSelected ? Color(red: 0.04, green: 0.52, blue: 1) : Color(red: 1, green: 0.62, blue: 0.04)
  }
  private var minutes: Double {
    store.timerMode == .pomodoro ? store.pomodoro.remaining / 60 : store.countdown.remaining / 60
  }
  private var active: Bool {
    if store.selectedTimerRunning { return true }
    switch store.timerMode {
    case .countdown: return store.countdown.remaining < store.countdown.duration
    case .stopwatch: return store.stopwatch.value() > 0
    case .pomodoro: return store.pomodoro.remaining < store.pomodoro.focusDuration
    }
  }
  private var showsActiveClock: Bool { active || store.timerMode == .stopwatch }
  var body: some View {
    GeometryReader { geometry in
      let idleTop = (geometry.size.height - 128) / 2
      let activeTop = (geometry.size.height - 66) / 2
      ZStack(alignment: .topLeading) {
        if !showsActiveClock {
          VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
              phaseButton("Focus", isBreak: false)
              phaseButton("Break", isBreak: true)
              Spacer(minLength: 0)
            }.frame(height: 28)
            ruler.frame(height: 50)
          }.offset(y: idleTop)
            .transition(reduceMotion ? .opacity : foldAway)
        }
        controls.frame(height: 38)
          .offset(y: showsActiveClock ? (geometry.size.height - 38) / 2 : idleTop + 90)
        // Preserve the original 34/46pt glyphs while the surrounding geometry interpolates.
        VStack(alignment: .trailing, spacing: 0) {
          clock.modifier(ClockFont(size: showsActiveClock ? 46 : 34))
            .fixedSize(horizontal: false, vertical: true)
          if showsActiveClock {
            Text(store.timerMode == .stopwatch ? "Stopwatch" : store.timerBreakSelected ? "Break" : "Focus")
              .font(.system(size: 12, weight: .semibold)).transition(.opacity)
          }
        }.frame(maxWidth: .infinity, alignment: .trailing)
          .frame(height: showsActiveClock ? 66 : 28)
          .offset(y: showsActiveClock ? activeTop : idleTop)
          .allowsHitTesting(false)
      }
    }
    .padding(.horizontal, 14).frame(maxWidth: .infinity, maxHeight: .infinity)
    .foregroundStyle(timerTint)
    .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.88), value: showsActiveClock)
    .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.88), value: store.timerMode)
    .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.88), value: store.selectedTimerRunning)
    .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 1), value: store.timerBreakSelected)
    .contextMenu {
      ForEach(TimerMode.allCases) { mode in Button(mode.rawValue) { store.timerMode = mode } }
    }
  }
  private var controls: some View {
    HStack(spacing: 8) {
      if showsActiveClock {
        circleButton(store.selectedTimerRunning ? "pause.fill" : "play.fill",
                     label: store.selectedTimerRunning ? "暫停" : "繼續") { store.toggleSelectedTimer() }
        circleButton("xmark", label: store.timerMode == .stopwatch ? "停止碼表" : "取消計時", neutral: true) {
          if store.timerMode == .stopwatch { store.stopStopwatch() }
          else { store.resetSelectedTimer() }
        }
      } else {
        Button { store.toggleSelectedTimer() } label: {
          Text("Start Timer").font(.system(size: 15, weight: .semibold)).fixedSize()
            .padding(.horizontal, 16).frame(height: 38)
            .background(timerTint.opacity(0.22), in: Capsule()).contentShape(Capsule())
        }.buttonStyle(WidgetButtonStyle())
        circleButton(store.timerSoundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                     label: store.timerSoundEnabled ? "關閉計時提示音" : "開啟計時提示音") { store.timerSoundEnabled.toggle() }
        circleButton("stopwatch.fill", label: "開始碼表", neutral: true) { store.startStopwatch() }
      }
      Spacer(minLength: 0)
    }
  }
  // Original foldAway 0x1001b67a8 uses ScaleAndBlurEffect (0x10040f53c).
  private var foldAway: AnyTransition {
    .asymmetric(
      insertion: .modifier(active: Fold(progress: 0, anchor: .bottom), identity: Fold(progress: 1, anchor: .bottom))
        .combined(with: .offset(y: -10)),
      removal: .modifier(active: Fold(progress: 0, anchor: .top), identity: Fold(progress: 1, anchor: .top))
        .combined(with: .offset(y: -14)))
  }
  private struct Fold: AnimatableModifier {
    var progress: Double
    let anchor: UnitPoint
    var animatableData: Double { get { progress } set { progress = newValue } }
    func body(content: Content) -> some View {
      content.scaleEffect(0.75 + 0.25 * progress, anchor: anchor).opacity(progress)
        .blur(radius: 12 * (1 - progress)).zIndex(progress - 1)
    }
  }
  private struct ClockFont: AnimatableModifier {
    var size: Double
    var animatableData: Double { get { size } set { size = newValue } }
    func body(content: Content) -> some View {
      content.font(.system(size: size, weight: .semibold, design: .rounded))
    }
  }
  private var clock: some View {
    Text(store.timerDisplay).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
      .contentTransition(.numericText(countsDown: store.timerMode != .stopwatch))
      .accessibilityLabel("剩餘時間 \(store.timerDisplay)")
  }
  private func phaseButton(_ title: String, isBreak: Bool) -> some View {
    Button {
      store.timerBreakSelected = isBreak
      store.timerMode = .countdown
      store.timerInput = "\(isBreak ? store.timerBreakMinutes : store.timerFocusMinutes):00"
      store.setTimer()
    } label: {
      Text(title).font(.system(size: 14, weight: .semibold))
        .foregroundStyle(store.timerBreakSelected == isBreak ? timerTint : Color.white.opacity(0.55))
        .padding(.horizontal, 15).frame(height: 28)
        .background(
          store.timerBreakSelected == isBreak ? timerTint.opacity(0.22) : Color.white.opacity(0.1),
          in: Capsule()
        )
        .contentShape(Capsule())
    }.buttonStyle(.plain)
  }
  private var ruler: some View {
    Canvas { context, size in
      let center = size.width / 2
      let selected = Int(minutes.rounded())
      let radius = Int(ceil(center / 11)) + 1
      for minute in max(1, selected - radius)...max(1, selected + radius) {
        let x = center + (Double(minute) - minutes) * 11
        guard x >= 0 && x <= size.width else { continue }
        let chosen = minute == selected
        let proximity = max(0, 1 - abs(x - center) / max(1, center))
        let opacity = minute < selected ? proximity * 0.6 + 0.35 : proximity * 0.3 + 0.12
        let tick = CGRect(x: x - 0.9, y: chosen ? 18 : 19, width: 1.8, height: chosen ? 24 : 20)
        context.fill(
          Path(roundedRect: tick, cornerRadius: 0.9),
          with: .color(chosen ? .white : timerTint.opacity(opacity)))
        if minute.isMultiple(of: 5) {
          let labelOpacity = minute < selected ? proximity * 0.55 + 0.4 : proximity * 0.35 + 0.18
          let text = Text("\(minute)").font(.system(size: 12.5, weight: chosen ? .bold : .semibold))
            .monospacedDigit()
            .foregroundColor(chosen ? .white : timerTint.opacity(labelOpacity))
          context.draw(text, at: CGPoint(x: x, y: 7))
        }
      }
      var marker = Path()
      marker.move(to: CGPoint(x: center - 5, y: 49))
      marker.addLine(to: CGPoint(x: center + 5, y: 49))
      marker.addLine(to: CGPoint(x: center, y: 43))
      marker.closeSubpath()
      context.fill(marker, with: .color(timerTint))
    }
    .contentShape(Rectangle())
    .gesture(
      DragGesture(minimumDistance: 1).onChanged { value in
        if dragOrigin == nil { dragOrigin = minutes }
        let target = max(
          1, min(120, Int(((dragOrigin ?? minutes) - value.translation.width / 11).rounded())))
        if store.timerBreakSelected { store.timerBreakMinutes = target } else { store.timerFocusMinutes = target }
        store.timerMode = .countdown
        store.timerInput = "\(target):00"
        store.setTimer()
      }.onEnded { _ in dragOrigin = nil }
    )
    .accessibilityLabel("倒數分鐘")
    .accessibilityValue("\(Int(minutes.rounded()))")
    .accessibilityAdjustableAction { direction in
      let target = max(1, min(120, Int(minutes.rounded()) + (direction == .increment ? 1 : -1)))
      if store.timerBreakSelected { store.timerBreakMinutes = target } else { store.timerFocusMinutes = target }
      store.timerMode = .countdown
      store.timerInput = "\(target):00"
      store.setTimer()
    }
  }
  private func circleButton(_ symbol: String, label: String, neutral: Bool = false, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 14, weight: .bold)).frame(width: 38, height: 38)
        .contentTransition(.symbolEffect(.replace))
        .foregroundStyle(neutral ? Color.white.opacity(0.85) : timerTint)
        .background(neutral ? Color.white.opacity(0.12) : timerTint.opacity(0.22), in: Circle()).contentShape(Circle())
    }.buttonStyle(WidgetButtonStyle()).accessibilityLabel(label)
  }
  private struct WidgetButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
      configuration.label.scaleEffect(configuration.isPressed ? 0.85 : 1).contentShape(Rectangle())
    }
  }
}

private struct NotesWorkspace: View {
  @ObservedObject var store = UtilityStore.shared
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text("自動儲存於這台 Mac").font(.caption).foregroundStyle(.secondary)
        Spacer()
        Button("匯出文字檔") { store.exportNotes() }
      }
      TextEditor(text: $store.notes).font(.body).scrollContentBackground(.hidden)
        .padding(8).background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
  }
}

private struct TodoWorkspace: View {
  @ObservedObject var store = UtilityStore.shared
  @State private var entry = ""
  @State private var needsTitle = false
  @FocusState private var entryFocused: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .center) {
        VStack(alignment: .leading, spacing: 4) {
          Text("待辦事項").font(.system(size: 22, weight: .semibold))
          Text("\(store.todos.filter { !$0.done }.count) 項待完成 · \(store.todos.filter { $0.done }.count) 項已完成")
            .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        Spacer()
        Image(systemName: "checklist").font(.system(size: 24, weight: .light))
          .foregroundStyle(accent.opacity(0.8))
      }
      HStack(spacing: 10) {
        Image(systemName: "plus").foregroundStyle(.secondary)
        TextField("接下來要做什麼？", text: $entry).textFieldStyle(.plain)
          .font(.system(size: 13)).focused($entryFocused).onSubmit(add)
          .accessibilityLabel("待辦內容").accessibilityIdentifier("todos.entry")
        Button(action: add) {
          Text("新增").font(.system(size: 12, weight: .semibold))
            .padding(.horizontal, 14).frame(height: 30)
            .background(accent.opacity(0.18), in: Capsule())
            .foregroundStyle(accent).contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityIdentifier("todos.add")
      }.padding(10)
        .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(
          entryFocused ? accent.opacity(0.5) : .white.opacity(0.12), lineWidth: 1))
      if needsTitle {
        Label("請先輸入待辦內容，再按新增或 Enter。", systemImage: "info.circle")
          .font(.caption).foregroundStyle(.orange)
      }
      if store.todos.isEmpty {
        VStack(spacing: 10) {
          Image(systemName: "checkmark.circle").font(.system(size: 34, weight: .ultraLight))
            .foregroundStyle(accent.opacity(0.65))
          Text("從一件小事開始").font(.system(size: 15, weight: .medium))
          Text("在上方輸入內容，按 Enter 即可加入。")
            .font(.system(size: 11)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          LazyVStack(spacing: 6) {
            ForEach(store.todos) { item in
              HStack(spacing: 10) {
                Button { store.toggleTodo(item.id) } label: {
                  Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .light))
                    .frame(width: 28, height: 30).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(item.done ? accent : .white.opacity(0.5))
                  .accessibilityLabel(item.done ? "取消完成 \(item.title)" : "完成 \(item.title)")
                Text(item.title).font(.system(size: 13)).strikethrough(item.done)
                  .foregroundStyle(item.done ? .secondary : .primary)
                  .frame(maxWidth: .infinity, alignment: .leading)
                Button { store.deleteTodo(item.id) } label: {
                  Image(systemName: "trash").font(.system(size: 12))
                    .foregroundStyle(.secondary).frame(width: 28, height: 30).contentShape(Rectangle())
                }.buttonStyle(.plain).help("刪除").accessibilityLabel("刪除 \(item.title)")
              }.padding(.horizontal, 10).padding(.vertical, 6)
                .background(.white.opacity(item.done ? 0.025 : 0.055), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.06), lineWidth: 1))
            }
          }
        }
      }
    }
    .onChange(of: entry) { _, value in
      if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { needsTitle = false }
    }
  }
  func add() {
    let title = entry.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty else {
      needsTitle = true
      entryFocused = true
      return
    }
    store.addTodo(title)
    entry = ""
    needsTitle = false
    entryFocused = true
  }
}

struct TodoWidgetView: View {
  @ObservedObject private var store = UtilityStore.shared
  @State private var adding = false
  @State private var entry = ""
  @FocusState private var entryFocused: Bool
  private let todoTint = Color(red: 0.98, green: 0.66, blue: 0.22)
  private var pending: [TodoItem] { store.todos.filter { !$0.done } }
  var body: some View {
    Group {
      if pending.isEmpty {
        VStack(spacing: 7) {
          Image(systemName: "checklist").font(.system(size: 21, weight: .medium))
            .foregroundStyle(todoTint.opacity(0.65))
          Text(store.todos.isEmpty ? "No tasks yet" : "Nothing for today")
            .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.52))
          addControl(height: 24).padding(.horizontal, 6)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 6) {
            Text("To-dos").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(
              .white.opacity(0.5))
            Spacer(minLength: 4)
          }.frame(height: 14)
          ScrollView {
            VStack(spacing: 0) {
              ForEach(pending) { item in
                HStack(spacing: 7) {
                  Button {
                    store.toggleTodo(item.id)
                  } label: {
                    Image(systemName: "circle").font(.system(size: 12.5, weight: .medium))
                      .foregroundStyle(todoTint)
                      .frame(width: 22, height: 22).contentShape(Rectangle())
                  }.buttonStyle(.plain).accessibilityLabel("完成 \(item.title)")
                  Text(item.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                  Spacer(minLength: 0)
                }.padding(.trailing, 2).frame(height: 24).contentShape(Rectangle())
                  .contextMenu { Button("刪除", role: .destructive) { store.deleteTodo(item.id) } }
              }
            }
          }.scrollIndicators(.hidden)
          addControl(height: 18)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .padding(.bottom, 6)
    // No outer card. Row height is locally 24pt until the original setting-dependent value is decoded.
    .foregroundStyle(.white)
  }
  @ViewBuilder private func addControl(height: CGFloat) -> some View {
    if adding {
      HStack(spacing: 5) {
        Image(systemName: "plus").font(.system(size: 9.5, weight: .bold))
        TextField("Add a task", text: $entry).font(.system(size: 11, weight: .medium))
          .textFieldStyle(.plain).focused($entryFocused).onSubmit(add)
          .onExitCommand {
            entry = ""
            adding = false
          }
        Button(action: add) {
          Image(systemName: "arrow.up.circle.fill").frame(width: 22, height: 22).contentShape(Rectangle())
        }.buttonStyle(.plain)
          .accessibilityLabel("新增待辦事項")
      }.padding(.leading, 9).padding(.trailing, 2).frame(height: max(22, height))
        .foregroundStyle(todoTint).background(todoTint.opacity(0.16), in: Capsule())
    } else {
      Button {
        adding = true
        entryFocused = true
      } label: {
        HStack(spacing: 5) {
          Image(systemName: "plus").font(.system(size: 9.5, weight: .bold))
          Text("Add a task").font(.system(size: 11, weight: .semibold))
        }.padding(.leading, 9).padding(.trailing, 10).frame(height: max(22, height))
          .foregroundStyle(todoTint).background(todoTint.opacity(0.16), in: Capsule()).contentShape(
            Capsule())
      }.buttonStyle(.plain)
    }
  }
  private func add() {
    guard !entry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    store.addTodo(entry)
    entry = ""
    adding = false
  }
}

@MainActor private final class CameraModel: ObservableObject {
  let session = AVCaptureSession()
  @Published var message = "按「啟動相機」後才會要求相機權限。"
  @Published var running = false
  private var requestID = UUID()
  private let sessionQueue = DispatchQueue(label: "MoMoNotch.camera")
  func start() {
    let id = UUID()
    requestID = id
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized: configure(id)
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { granted in
        Task { @MainActor in
          guard self.requestID == id else { return }
          if granted { self.configure(id) } else { self.message = "相機權限遭拒；可在系統設定中開啟。" }
        }
      }
    default: message = "相機權限不可用；請檢查系統設定。"
    }
  }
  private func configure(_ id: UUID) {
    guard requestID == id else { return }
    do {
      if session.inputs.isEmpty {
        guard let device = AVCaptureDevice.default(for: .video) else {
          message = "找不到相機。"
          return
        }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else {
          message = "無法使用相機輸入。"
          return
        }
        session.addInput(input)
      }
      let capture = session
      sessionQueue.async {
        capture.startRunning()
        Task { @MainActor in
          if self.requestID == id {
            self.running = capture.isRunning
            self.message = capture.isRunning ? "相機使用中" : "相機無法啟動。"
          }
        }
      }
    } catch { message = "相機無法啟動：\(error.localizedDescription)" }
  }
  func stop() {
    requestID = UUID()
    running = false
    message = "相機已停止。"
    let capture = session
    sessionQueue.async { if capture.isRunning { capture.stopRunning() } }
  }
}
private final class PreviewNSView: NSView {
  override func makeBackingLayer() -> CALayer { AVCaptureVideoPreviewLayer() }
  var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    preview.videoGravity = .resizeAspectFill
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
private struct CameraPreview: NSViewRepresentable {
  let session: AVCaptureSession
  func makeNSView(context: Context) -> PreviewNSView {
    let view = PreviewNSView()
    view.preview.session = session
    return view
  }
  func updateNSView(_ view: PreviewNSView, context: Context) { view.preview.session = session }
}
private struct MirrorWorkspace: View {
  @StateObject private var camera = CameraModel()
  var body: some View {
    HStack(spacing: 14) {
      ZStack {
        RoundedRectangle(cornerRadius: 10).fill(Color.black)
        if camera.running {
          CameraPreview(session: camera.session).scaleEffect(x: -1, y: 1).clipShape(
            RoundedRectangle(cornerRadius: 10))
        } else {
          Image(systemName: "camera").font(.largeTitle).foregroundStyle(.secondary)
        }
      }.frame(maxWidth: 350, maxHeight: .infinity)
      VStack(alignment: .leading, spacing: 12) {
        Text(camera.message).font(.caption).foregroundStyle(.secondary)
        Button(camera.running ? "停止相機" : "啟動相機") {
          if camera.running { camera.stop() } else { camera.start() }
        }.buttonStyle(.borderedProminent)
        Spacer()
      }
      Spacer()
    }.onDisappear { camera.stop() }
  }
}

private struct PrompterWorkspace: View {
  @ObservedObject var store = UtilityStore.shared
  @State private var playing = false
  @State private var editing = false
  @State private var offset: CGFloat = 0
  @State private var speed = 30.0
  @State private var fontSize = 24.0
  @State private var contentHeight: CGFloat = 0
  @State private var viewportHeight: CGFloat = 0
  @State private var lastTick: Date?
  @State private var timer: Timer?

  var body: some View {
    // PrompterView 0x10025ae14: header / reading surface / controls, spacing 10.
    VStack(spacing: 10) {
      HStack(spacing: 8) {
        Image(systemName: "text.alignleft")
        Text("Prompter").font(.system(size: 12, weight: .semibold))
        Spacer()
        Button {
          stopPlayback()
          editing.toggle()
        } label: {
          Label(editing ? "完成" : "編輯稿件", systemImage: editing ? "checkmark" : "square.and.pencil")
        }.buttonStyle(.plain).font(.system(size: 11))
        .help("稿件會自動儲存")
      }.foregroundStyle(.white.opacity(0.8))
      Group {
        if editing {
          TextEditor(text: $store.script).scrollContentBackground(.hidden)
            .font(.system(size: fontSize)).padding(.horizontal, 14)
            .onChange(of: store.script) { _, _ in offset = 0 }
        } else {
          GeometryReader { geometry in
            Text(store.script.isEmpty ? "加入稿件後，按播放開始閱讀。" : store.script)
              .font(.system(size: fontSize)).lineSpacing(6)
              .frame(maxWidth: .infinity, alignment: .leading)
              .fixedSize(horizontal: false, vertical: true)
              .background(GeometryReader { content in
                Color.clear.onAppear { contentHeight = content.size.height }
                  .onChange(of: content.size.height) { _, height in contentHeight = height }
              })
              .padding(.horizontal, 18)
              .offset(y: geometry.size.height * 0.4 - offset)
              .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
              .clipped()
              // Original edgeFadeMask 0x10025e8ec: 0 / 0.12 / 0.88 / 1.
              .mask(LinearGradient(stops: [
                .init(color: .clear, location: 0), .init(color: .white, location: 0.12),
                .init(color: .white, location: 0.88), .init(color: .clear, location: 1),
              ], startPoint: .top, endPoint: .bottom))
              .onAppear { viewportHeight = geometry.size.height }
              .onChange(of: geometry.size.height) { _, height in viewportHeight = height }
          }
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
      HStack(spacing: 6) {
        Button {
          stopPlayback()
          offset = 0
        } label: {
          Image(systemName: "arrow.counterclockwise")
        }.help("回到稿件開頭")
        Button {
          playing ? stopPlayback() : startPlayback()
        } label: {
          Image(systemName: playing ? "pause.fill" : "play.fill")
        }.disabled(store.script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || editing)
          .accessibilityLabel(playing ? "暫停" : "播放")
        Spacer(minLength: 6)
        Label("速度", systemImage: "speedometer").font(.system(size: 10))
        Slider(value: $speed, in: 5...100).frame(width: 85).accessibilityLabel("捲動速度")
        Text("\(Int(speed))").font(.system(size: 10)).monospacedDigit().frame(width: 24)
        Divider().frame(height: 14)
        Text("Aa").font(.system(size: 12, weight: .medium))
        Stepper(value: $fontSize, in: 14...40, step: 2) {
          Text("\(Int(fontSize))").font(.system(size: 10)).monospacedDigit()
        }.fixedSize()
      }.buttonStyle(.borderless).controlSize(.small).foregroundStyle(.white.opacity(0.8))
    }.padding(.top, 2).padding(.bottom, 14)
      .animation(.spring(response: 0.5, dampingFraction: 1), value: editing)
      .onDisappear { stopPlayback() }
  }
  private func startPlayback() {
    guard timer == nil else { return }
    if offset >= contentHeight + viewportHeight * 0.4 { offset = 0 }
    playing = true
    lastTick = Date()
    let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { _ in
      let now = Date()
      if let previous = lastTick {
        offset += CGFloat(speed * min(now.timeIntervalSince(previous), 0.2))
      }
      lastTick = now
      if contentHeight > 0 && offset >= contentHeight + viewportHeight * 0.4 {
        stopPlayback()
      }
    }
    timer.tolerance = 0.005
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
  }
  private func stopPlayback() {
    timer?.invalidate()
    timer = nil
    playing = false
    lastTick = nil
  }
}

private struct ShortcutsWorkspace: View {
  @ObservedObject var store = UtilityStore.shared
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(store.shortcutMessage).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        Spacer()
        Button("重新整理") { store.refreshShortcuts() }
      }
      ScrollView {
        LazyVStack(spacing: 5) {
          ForEach(store.shortcuts, id: \.self) { name in
            HStack {
              Image(systemName: "square.stack.3d.up").foregroundStyle(accent)
              Text(name).lineLimit(1)
              Spacer()
              Button("執行") { store.runShortcut(name) }.disabled(store.commandRunning)
            }.padding(8).background(
              Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
          }
        }
      }
    }
  }
}
