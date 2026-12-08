import SwiftUI

struct ClipboardWidgetView: View {
  var openClipboard: () -> Void
  @ObservedObject private var clipboard = ClipboardService.shared
  @State private var copied: UUID?

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Image(systemName: "clipboard").foregroundStyle(.blue)
        Text("剪貼簿").fontWeight(.semibold)
        Text("\(clipboard.items.count)").foregroundStyle(.secondary)
        Spacer(minLength: 0)
        Button(action: openClipboard) {
          Image(systemName: "arrow.up.right").frame(width: 24, height: 24)
        }.buttonStyle(.plain).accessibilityLabel("開啟完整剪貼簿歷程")
          .accessibilityIdentifier("nook.clipboard.open")
      }.font(.system(size: 12)).frame(height: 24)
      if clipboard.isLoadingHistory {
        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if clipboard.items.isEmpty {
        VStack(spacing: 6) {
          Text(clipboard.isEnabled ? "複製文字或圖片後會顯示在這裡" : "尚未啟用剪貼簿歷程")
            .font(.system(size: 11)).foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
          if !clipboard.isEnabled {
            Button("啟用歷程") { clipboard.start() }.controlSize(.small)
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView(.vertical) {
          LazyVStack(spacing: 4) {
            ForEach(clipboard.items.sorted { $0.createdAt > $1.createdAt }.prefix(10)) { entry in
              Button {
                if clipboard.copy(entry) { copied = entry.id }
              } label: {
                HStack(spacing: 7) {
                  if entry.kind == .image {
                    ClipboardImagePreview(entry: entry).frame(width: 30, height: 28)
                      .clipShape(RoundedRectangle(cornerRadius: 4))
                  } else {
                    Image(systemName: entry.kind == .link ? "link" : "text.alignleft")
                      .foregroundStyle(.blue).frame(width: 30)
                  }
                  Text(entry.kind == .image ? "圖片" : String(entry.text.prefix(160)))
                    .font(.system(size: 11)).lineLimit(1)
                  Spacer(minLength: 0)
                  Image(systemName: copied == entry.id ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10)).foregroundStyle(copied == entry.id ? .green : .secondary)
                }.padding(.horizontal, 7).frame(height: 32)
                  .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 7))
                  .contentShape(Rectangle())
              }.buttonStyle(.plain)
                .accessibilityLabel(entry.kind == .image ? "複製圖片" : "複製：\(String(entry.text.prefix(80)))")
            }
          }
        }
      }
      Text(copied != nil ? "已複製" : clipboard.isEnabled ? "點一下複製 · 捲動查看最近 10 筆" : "記錄已暫停 · 仍可複製歷程")
        .font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
    }.frame(height: 125)
      .onAppear { clipboard.loadHistory() }
      .task(id: copied) {
        guard copied != nil else { return }
        try? await Task.sleep(for: .seconds(1.5))
        if !Task.isCancelled { copied = nil }
      }
  }
}
