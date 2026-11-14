import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct FileToolsWorkspaceView: View {
  @ObservedObject private var service = FileToolsService.shared
  @State private var input = ""
  @State private var images: [URL] = []
  @State private var format = "png"
  @State private var showConversions = false

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Label("下載與轉檔", systemImage: "arrow.down.circle").font(.headline)
        Spacer()
        Picker("工具", selection: $showConversions) {
          Text("下載").tag(false)
          Text("圖片轉檔").tag(true)
        }.pickerStyle(.segmented).frame(width: 190)
      }
      if showConversions { conversion } else { downloader }
      if let error = service.error {
        HStack(alignment: .top) {
          Text(error).font(.caption).foregroundStyle(.red).lineLimit(3)
          Spacer()
          Button {
            service.error = nil
          } label: {
            Image(systemName: "xmark").frame(width: 22, height: 22).contentShape(Rectangle())
          }.buttonStyle(.plain)
        }
      }
    }.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
  private var downloader: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        TextField("貼上 HTTP 或 HTTPS 下載網址", text: $input).textFieldStyle(.roundedBorder)
        Button("下載") { service.download(input) }.disabled(
          input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
      if service.downloads.isEmpty {
        Text("輸入直接下載網址；YouTube 網址需要已安裝 yt-dlp。")
          .font(.caption).foregroundStyle(.secondary).padding(.top, 8)
      } else {
        ScrollView {
          LazyVStack(spacing: 6) {
            ForEach(service.downloads) { item in
              HStack(spacing: 10) {
                Image(
                  systemName: item.state == "已完成" ? "checkmark.circle.fill" : "arrow.down.circle"
                ).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 3) {
                  Text(item.name).font(.caption).lineLimit(1)
                  HStack {
                    if item.state == "下載中" && item.progress > 0 {
                      ProgressView(value: item.progress).frame(maxWidth: 220)
                    }
                    Text(item.state).font(.caption2).foregroundStyle(.secondary)
                  }
                }
                Spacer()
                if item.state == "下載中" { Button("取消") { service.cancelDownload(item.id) } }
                if let url = item.url {
                  Button("在 Finder 顯示") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
              }.padding(8).background(
                Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
            }
          }
        }
      }
    }
  }
  private var conversion: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Button("選擇圖片⋯", action: chooseImages)
        Text(images.isEmpty ? "尚未選擇圖片" : "已選擇 \(images.count) 張圖片").font(.caption).foregroundStyle(
          .secondary)
        Spacer()
        Picker("輸出格式", selection: $format) {
          Text("PNG").tag("png")
          Text("JPEG").tag("jpeg")
          Text("PDF").tag("pdf")
        }.frame(width: 150)
        Button("開始轉檔") {
          service.convertImages(images, format: format)
        }.disabled(images.isEmpty || service.isBusy)
      }
      if let conversionMessage = service.conversionMessage {
        Text(conversionMessage).font(.caption).foregroundStyle(.green)
      }
      Text("每張圖片各輸出一個檔案，儲存在下載項目的 MoMo Notch 資料夾。")
        .font(.caption).foregroundStyle(.secondary)
      if !images.isEmpty {
        ScrollView {
          VStack(alignment: .leading, spacing: 4) {
            ForEach(images, id: \.self) { Text($0.lastPathComponent).font(.caption).lineLimit(1) }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }
    }
  }
  private func chooseImages() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = true
    panel.message = "選擇要轉換的圖片"
    NSApp.activate(ignoringOtherApps: true)
    if panel.runModal() == .OK {
      images = panel.urls
      service.clearConversionMessage()
    }
  }
}
