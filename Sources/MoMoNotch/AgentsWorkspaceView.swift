import SwiftUI

struct AgentsWorkspaceView: View {
  @ObservedObject private var activity = CodexActivityService.shared
  @State private var showUsage = false
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 5) {
        tab("Progress", image: "checklist", selected: !showUsage) { showUsage = false }
        tab("Usage", image: "gauge.with.dots.needle.33percent", selected: showUsage) { showUsage = true }
        Spacer()
        HStack(spacing: 6) {
          Image(systemName: "terminal").font(.system(size: 13, weight: .semibold))
          Text(activity.snapshot.provider).font(.system(size: 12, weight: .semibold))
          Text(activity.snapshot.project).font(.system(size: 11)).foregroundStyle(.secondary)
            .lineLimit(1).truncationMode(.middle)
        }
      }
      if !activity.snapshot.foundSession {
        VStack(spacing: 9) {
          Image(systemName: "sparkles").font(.system(size: 25)).foregroundStyle(.secondary)
          Text("目前沒有可顯示的 Codex 工作").font(.system(size: 13, weight: .semibold))
          Text("開啟 Codex 工作後，這裡會顯示本機的進度。")
            .font(.system(size: 11)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if showUsage {
        usage
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
            ForEach(activity.snapshot.items) { item in
              HStack(alignment: .top, spacing: 9) {
                Image(systemName: item.completed ? "arrow.turn.down.right" : "play.fill")
                  .font(.system(size: 11, weight: .semibold))
                  .help(item.completed ? "已收到回覆" : "等待回覆")
                  .foregroundStyle(item.completed ? .white.opacity(0.65) : .white)
                  .frame(width: 14)
                Text(item.text).font(.system(size: 11.5, design: .monospaced))
                  .lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
              }
            }
          }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 2)
        }
        if !activity.snapshot.message.isEmpty {
          Text(activity.snapshot.message).font(.system(size: 11.5)).lineLimit(3)
            .foregroundStyle(.white.opacity(0.7))
        }
        HStack(spacing: 6) {
          if activity.snapshot.active { ProgressView().controlSize(.mini) }
          Text(activity.snapshot.active ? "Working…" : "Ready")
            .font(.system(size: 10.5)).foregroundStyle(.secondary)
          Spacer()
        }
      }
    }.padding(.horizontal, 14).padding(.vertical, 10)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .onAppear { activity.acquire() }.onDisappear { activity.release() }
  }
  private var usage: some View {
    VStack(alignment: .leading, spacing: 16) {
      if let primary = activity.snapshot.primaryUsage { usageBar("目前時段", value: primary) }
      if let secondary = activity.snapshot.secondaryUsage { usageBar("較長時段", value: secondary) }
      HStack(spacing: 30) {
        VStack(alignment: .leading, spacing: 5) {
          Text("Input tokens").foregroundStyle(.secondary)
          Text(activity.snapshot.inputTokens.formatted()).monospacedDigit()
        }
        VStack(alignment: .leading, spacing: 5) {
          Text("Output tokens").foregroundStyle(.secondary)
          Text(activity.snapshot.outputTokens.formatted()).monospacedDigit()
        }
      }.font(.system(size: 12))
      Spacer()
    }.padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
  private func usageBar(_ title: String, value: Double) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack { Text(title); Spacer(); Text("\(Int(min(100, max(0, value))))%") }
      ProgressView(value: min(100, max(0, value)), total: 100).tint(.white.opacity(0.8))
    }.font(.system(size: 11))
  }
  private func tab(_ title: String, image: String, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Label(title, systemImage: image).font(.system(size: 11, weight: .semibold))
        .padding(.horizontal, 9).padding(.vertical, 6)
        .background(selected ? .white.opacity(0.12) : .clear, in: Capsule())
        .contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
}
