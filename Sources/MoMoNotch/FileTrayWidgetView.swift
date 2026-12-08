import AppKit
import NotchCore
import SwiftUI
import UniformTypeIdentifiers

struct FileTrayWidgetView: View {
  let openTray: () -> Void
  @ObservedObject private var shelf = ShelfStore.shared
  @State private var targeted = false

  private let dropShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      header
      Group {
        if shelf.items.isEmpty {
          Label("拖入檔案或資料夾", systemImage: "tray.and.arrow.down")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(targeted ? MoMoTheme.accent : MoMoTheme.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          ScrollView(.horizontal) {
            LazyHStack(spacing: 6) {
              ForEach(shelf.items) { fileCard($0) }
            }
            .padding(.horizontal, 4)
          }
        }
      }
      .frame(height: 74)
      .background(targeted ? MoMoTheme.accent.opacity(0.13) : .white.opacity(0.04), in: dropShape)
      .overlay {
        dropShape.strokeBorder(
          targeted ? MoMoTheme.accent : .white.opacity(shelf.items.isEmpty ? 0.18 : 0.08),
          style: StrokeStyle(lineWidth: 1, dash: shelf.items.isEmpty ? [4, 4] : []))
          .allowsHitTesting(false)
      }

      if let message = shelf.message {
        Button { shelf.message = nil } label: {
          Text(message).font(.system(size: 10)).lineLimit(1).foregroundStyle(.orange)
        }
        .buttonStyle(.plain).help(message)
      }
    }
    .frame(maxWidth: .infinity)
    .frame(height: 125)
    .contentShape(Rectangle())
    .onDrop(of: [UTType.fileURL.identifier], isTargeted: $targeted, perform: acceptDrop)
  }

  private var header: some View {
    HStack(spacing: 7) {
      Image(systemName: "tray.fill")
        .foregroundStyle(MoMoTheme.accent)
        .accessibilityHidden(true)
      Text("File Tray")
        .accessibilityAddTraits(.isHeader)
      Text(shelf.items.count, format: .number)
        .font(.system(size: 10, weight: .semibold).monospacedDigit())
        .foregroundStyle(MoMoTheme.secondary)
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(.white.opacity(0.08), in: Capsule())
        .accessibilityLabel("\(shelf.items.count) 個項目")
      Spacer(minLength: 0)
      Button { shelf.pickFiles() } label: {
        Image(systemName: "plus").frame(width: 24, height: 24).contentShape(Rectangle())
      }
      .help("加入檔案或資料夾").accessibilityLabel("加入檔案或資料夾")
      .accessibilityIdentifier("nook.tray.add")
      Button(action: openTray) {
        Image(systemName: "arrow.up.right").frame(width: 24, height: 24).contentShape(Rectangle())
      }
      .help("開啟完整抽屜").accessibilityLabel("開啟完整抽屜")
      .accessibilityIdentifier("nook.tray.open")
    }
    .buttonStyle(.plain)
    .font(.system(size: 12, weight: .semibold))
    .frame(height: 24)
  }

  private func fileCard(_ item: ShelfRecord) -> some View {
    let url = item.url
    let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
    return VStack(spacing: 3) {
      WorkspaceFileIcon(path: item.path).frame(width: 28, height: 28)
      Text(url.lastPathComponent)
        .font(.system(size: 10, weight: .medium))
        .multilineTextAlignment(.center).lineLimit(2).truncationMode(.middle)
        .frame(height: 24, alignment: .top)
    }
    .padding(.horizontal, 4)
    .frame(width: 65, height: 64)
    .background(.white.opacity(0.055), in: shape)
    .contentShape(shape)
    .onTapGesture(count: 2) { openFile(url) }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(url.lastPathComponent)
    .accessibilityAction { openFile(url) }
    .onDrag { NSItemProvider(object: url as NSURL) }
    .contextMenu {
      Button("開啟") { openFile(url) }
      Button("在 Finder 顯示") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
      Divider()
      Button("從抽屜移除") { shelf.remove(item.id) }
    }
  }

  private func openFile(_ url: URL) {
    if !NSWorkspace.shared.open(url) { shelf.message = "無法開啟檔案，請確認原檔案仍在原位置。" }
  }

  private func acceptDrop(_ providers: [NSItemProvider]) -> Bool {
    guard !providers.isEmpty else { return false }
    var urls = Array<URL?>(repeating: nil, count: providers.count)
    var remaining = providers.count
    for (index, provider) in providers.enumerated() {
      provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
        let url: URL?
        if let data = item as? Data {
          url = URL(dataRepresentation: data, relativeTo: nil)
        } else {
          url = item as? URL
        }
        Task { @MainActor in
          urls[index] = url
          remaining -= 1
          if remaining == 0 {
            let files = urls.compactMap { $0 }
            if !files.isEmpty { shelf.add(files) }
            if files.count < urls.count { shelf.message = "部分檔案已移動或無法讀取。" }
          }
        }
      }
    }
    return true
  }
}
