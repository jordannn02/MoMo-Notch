import AppKit
import SwiftUI

struct ClipboardWorkspaceView: View {
  @ObservedObject private var clipboard = ClipboardService.shared
  @State private var search = ""
  @State private var pinnedOnly = false
  @State private var imagesOnly = false
  @State private var copied: UUID?
  @State private var hovered: UUID?
  @State private var confirmClear = false
  @State private var preview: ClipboardEntry?
  @FocusState private var searchFocused: Bool

  private var filtered: [ClipboardEntry] {
    clipboard.items.filter {
      (!pinnedOnly || $0.pinned) && (!imagesOnly || $0.kind == .image) && (search.isEmpty || $0.text.localizedCaseInsensitiveContains(search)
        || ($0.kind == .image && "圖片".localizedCaseInsensitiveContains(search))
        || ($0.sourceApplicationName?.localizedCaseInsensitiveContains(search) ?? false))
    }.sorted { a, b in a.pinned != b.pinned ? a.pinned : a.createdAt > b.createdAt }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 8) {
        filterButton("歷程", icon: "clock.arrow.circlepath", selected: !pinnedOnly && !imagesOnly) { pinnedOnly = false; imagesOnly = false }
        filterButton("釘選", icon: "pin.fill", selected: pinnedOnly) { pinnedOnly = true; imagesOnly = false }
        filterButton("圖片", icon: "photo", selected: imagesOnly) { imagesOnly = true; pinnedOnly = false }
        Spacer(minLength: 0)
        Circle().fill(clipboard.isEnabled ? Color.green : Color.orange).frame(width: 5, height: 5)
        Text(clipboard.isEnabled ? "記錄中" : "已暫停")
          .font(.system(size: 10)).foregroundStyle(.secondary)
        Menu {
          Button(clipboard.isEnabled ? "暫停紀錄" : "啟用紀錄") {
            if clipboard.isEnabled { clipboard.stop() } else { clipboard.start() }
          }
          Button("歷程保留設定…") { AppDelegate.shared?.openClipboardSettings() }
          Divider()
          Button("清除全部歷程…", role: .destructive) { confirmClear = true }
            .disabled(clipboard.items.isEmpty)
        } label: {
          Image(systemName: "ellipsis").frame(width: 28, height: 28)
            .background(.white.opacity(0.08), in: Circle())
        }.menuStyle(.borderlessButton).fixedSize().help("剪貼簿選項")
      }
      HStack(spacing: 8) {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField("搜尋內容或來源 App", text: $search)
          .textFieldStyle(.plain).focused($searchFocused)
          .accessibilityIdentifier("clipboard.search")
        if !search.isEmpty {
          Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
            .buttonStyle(.plain).accessibilityLabel("清除搜尋")
        }
        Text("⌘F").font(.system(size: 10)).foregroundStyle(.tertiary)
      }.font(.system(size: 12)).padding(.horizontal, 12).frame(height: 32)
        .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 11))

      if clipboard.isLoadingHistory {
        ProgressView("載入歷程…").frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if clipboard.items.isEmpty && !clipboard.isEnabled {
        VStack(spacing: 12) {
          Image(systemName: "doc.on.clipboard").font(.system(size: 28)).foregroundStyle(.blue)
          Text("複製過的內容，隨時找回來").font(.system(size: 15, weight: .semibold))
          Text("文字、連結與圖片保留在這台 Mac，重新開啟後也能查看。")
            .font(.system(size: 11)).foregroundStyle(.secondary)
          Button("啟用剪貼簿歷程") { clipboard.start() }
            .buttonStyle(.borderedProminent).controlSize(.small)
            .accessibilityIdentifier("clipboard.enable")
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if filtered.isEmpty {
        EmptyCard(icon: "clipboard", title: clipboard.items.isEmpty ? "還沒有紀錄" : "沒有符合的紀錄",
          detail: clipboard.items.isEmpty ? "複製文字、連結或圖片後，就會顯示在這裡。" : "試試其他關鍵字，或切回全部歷程。")
          .frame(maxHeight: .infinity)
      } else {
        GeometryReader { geometry in
          ScrollView(.horizontal) {
            LazyHStack(spacing: 10) {
              ForEach(filtered) { item in
                card(item, height: max(100, geometry.size.height - 8))
              }
            }.padding(2)
          }
        }
      }
      if let error = clipboard.persistenceError {
        Label(error, systemImage: "exclamationmark.triangle")
          .font(.system(size: 10)).foregroundStyle(.orange).lineLimit(2)
      }
      HStack {
        Text("\(filtered.count) 筆 · 最多保留 100 筆")
        Spacer()
        if !clipboard.isEnabled && !clipboard.items.isEmpty {
          Button("繼續記錄") { clipboard.start() }.buttonStyle(.plain).foregroundStyle(.blue)
        } else {
          Text(copied == nil ? "點一下複製 · 右鍵查看更多" : "已複製，可貼到其他 App")
        }
      }.font(.system(size: 10)).foregroundStyle(.secondary)
    }
    .padding(.horizontal, 4)
    .onAppear { clipboard.loadHistory() }
    .background(Button("") { searchFocused = true }.keyboardShortcut("f", modifiers: .command).hidden())
    .task(id: copied) {
      guard copied != nil else { return }
      try? await Task.sleep(for: .seconds(1.5))
      if !Task.isCancelled { copied = nil }
    }
    .alert("清除所有剪貼簿歷程？", isPresented: $confirmClear) {
      Button("取消", role: .cancel) {}
      Button("清除全部", role: .destructive) { clipboard.clear() }
    } message: { Text("釘選項目也會移除。目前剪貼簿中的內容不會改變。") }
    .sheet(item: $preview) { item in
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          Text("內容預覽").font(.headline)
          Spacer()
          Button("完成") { preview = nil }.keyboardShortcut(.cancelAction)
        }
        if item.kind == .image {
          ClipboardImagePreview(entry: item).frame(maxWidth: .infinity, maxHeight: .infinity)
          Text(imageDimensions(item)).font(.caption).foregroundStyle(.secondary)
        } else {
          ScrollView { Text(item.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
        }
        Button("複製內容") { copy(item) }.buttonStyle(.borderedProminent)
      }.padding(20).frame(width: 520, height: 340)
        .preferredColorScheme(.dark)
    }
  }

  private func filterButton(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Label(title, systemImage: icon).font(.system(size: 11, weight: .medium))
        .padding(.horizontal, 12).frame(height: 28)
        .foregroundStyle(selected ? Color.blue : Color.white.opacity(0.65))
        .background(selected ? Color.blue.opacity(0.2) : Color.white.opacity(0.07), in: Capsule())
    }.buttonStyle(.plain)
  }

  private func copy(_ item: ClipboardEntry) {
    if clipboard.copy(item) { copied = item.id }
  }

  private func imageDimensions(_ item: ClipboardEntry) -> String {
    "\(item.imageWidth ?? 0) × \(item.imageHeight ?? 0)"
  }

  private func card(_ item: ClipboardEntry, height: CGFloat) -> some View {
    let link = item.kind == .link
    let isImage = item.kind == .image
    return VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 5) {
        Label(isImage ? "圖片" : link ? "連結" : "文字", systemImage: isImage ? "photo" : link ? "link" : "text.alignleft")
          .font(.system(size: 9, weight: .semibold))
          .foregroundStyle(isImage ? Color.purple : link ? Color.blue : Color.green)
          .padding(.horizontal, 7).padding(.vertical, 4)
          .background(.white.opacity(0.09), in: Capsule())
        Spacer(minLength: 0)
        Button { clipboard.togglePin(item.id) } label: {
          Image(systemName: item.pinned ? "pin.fill" : "pin")
            .foregroundStyle(item.pinned ? Color.orange : Color.white.opacity(0.4))
            .frame(width: 26, height: 26).contentShape(Rectangle())
        }.buttonStyle(.plain).help(item.pinned ? "取消釘選" : "釘選")
      }
      Button { copy(item) } label: {
        Group {
          if isImage {
            ClipboardImagePreview(entry: item)
          } else {
            Text(String(item.text.prefix(1200))).font(.system(size: 12)).lineSpacing(3)
              .multilineTextAlignment(.leading)
              .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped().contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityLabel(isImage ? "複製圖片：\(imageDimensions(item))" : "複製：\(String(item.text.prefix(80)))")
      HStack {
        Text(item.sourceApplicationName ?? (isImage ? imageDimensions(item) : "\(item.text.count) 字")).lineLimit(1)
        Spacer(minLength: 4)
        if copied == item.id {
          Label("已複製", systemImage: "checkmark").foregroundStyle(.green)
        } else {
          Text(item.createdAt, style: .time)
        }
      }.font(.system(size: 9)).foregroundStyle(.secondary)
    }.padding(12).frame(width: 208, height: height)
      .background(.white.opacity(hovered == item.id ? 0.1 : 0.065), in: RoundedRectangle(cornerRadius: 15))
      .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(
        copied == item.id ? Color.blue : Color.white.opacity(hovered == item.id ? 0.2 : 0.07), lineWidth: 1))
      .onHover { hovered = $0 ? item.id : nil }
      .contextMenu {
        Button("複製") { copy(item) }
        Button("預覽完整內容") { preview = item }
        Button(item.pinned ? "取消釘選" : "釘選") { clipboard.togglePin(item.id) }
        Divider()
        Button("移除", role: .destructive) { clipboard.remove(item.id) }
      }
  }
}

struct ClipboardRetentionPicker: View {
  @ObservedObject private var clipboard = ClipboardService.shared
  @State private var pendingDays = 0
  @State private var confirming = false

  var body: some View {
    Picker("保留時間", selection: Binding(get: { clipboard.retentionDays }, set: requestChange)) {
      Text("1 天").tag(1)
      Text("7 天").tag(7)
      Text("30 天").tag(30)
      Text("90 天").tag(90)
      Text("不按時間清除").tag(0)
    }.labelsHidden()
      .disabled(clipboard.isLoadingHistory)
      .accessibilityIdentifier("clipboard.retention")
      .onAppear { clipboard.loadHistory() }
      .alert("變更歷程保留時間？", isPresented: $confirming) {
        Button("取消", role: .cancel) {}
        Button("變更並清除", role: .destructive) { clipboard.setRetentionDays(pendingDays) }
      } message: {
        Text("改為保留 \(pendingDays) 天後，會立即清除 \(clipboard.expiredCount(for: pendingDays)) 筆到期紀錄，包含其中的圖片。釘選項目會保留，清除後無法復原。")
      }
  }

  private func requestChange(_ days: Int) {
    guard days != clipboard.retentionDays else { return }
    if clipboard.expiredCount(for: days) > 0 {
      pendingDays = days
      confirming = true
    } else {
      clipboard.setRetentionDays(days)
    }
  }
}


struct ClipboardImagePreview: View {
  let entry: ClipboardEntry
  @State private var thumbnail: NSImage?
  @State private var finished = false
  var body: some View {
    GeometryReader { geometry in
      ZStack {
        RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.04))
        if let thumbnail {
          Image(nsImage: thumbnail).resizable().scaledToFit()
            .frame(width: geometry.size.width, height: geometry.size.height)
        } else if finished {
          Label("無法顯示圖片", systemImage: "photo.badge.exclamationmark")
            .font(.caption).foregroundStyle(.secondary)
        } else {
          ProgressView().controlSize(.small)
        }
      }
    }.task(id: entry.id) {
      finished = false
      thumbnail = await ClipboardService.shared.thumbnail(for: entry)
      if !Task.isCancelled { finished = true }
    }
  }
}
