import SwiftUI

/// Small independent illustrations of the two implemented panel appearances.
struct SettingsStylePreview: View {
  let glass: Bool
  let selected: Bool
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      VStack(spacing: 7) {
        GeometryReader { proxy in
          ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.22, green: 0.08, blue: 0.42), Color(red: 0.51, green: 0.29, blue: 0.90)], startPoint: .bottomLeading, endPoint: .topTrailing)
            UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 25,
                                   bottomTrailingRadius: 25, topTrailingRadius: 0)
              .fill(glass ? Color.white.opacity(0.12) : .black)
              .overlay {
                HStack(alignment: .top, spacing: 5) {
                  RoundedRectangle(cornerRadius: 6).fill(.white.opacity(glass ? 0.17 : 0.13)).frame(width: 44, height: 44)
                  VStack(alignment: .leading, spacing: 4) {
                    Capsule().fill(.white.opacity(0.5)).frame(width: 42, height: 4)
                    Capsule().fill(.white.opacity(0.3)).frame(width: 28, height: 3)
                    Spacer(minLength: 0)
                    Capsule().fill(.white.opacity(0.22)).frame(height: 3)
                  }
                  VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.12))
                    RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.12))
                  }.frame(width: 44)
                }.padding(.horizontal, 10).padding(.top, 21).padding(.bottom, 8)
              }
              .frame(width: proxy.size.width * 0.45, height: 74)
          }
        }.frame(height: 104).clipShape(RoundedRectangle(cornerRadius: 10))
          .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? Color.accentColor : .white.opacity(0.13), lineWidth: selected ? 2 : 1))
        HStack(spacing: 6) {
          Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(selected ? Color.accentColor : .secondary)
          Text(glass ? "玻璃" : "經典").fontWeight(selected ? .semibold : .regular)
        }
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(glass ? "玻璃背景" : "經典黑色背景")
      .accessibilityValue(selected ? "已選取" : "未選取")
  }
}

struct SettingsDockPreview: View {
  let labels: Bool
  let selected: Bool
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      VStack(spacing: 7) {
        ZStack(alignment: .top) {
          LinearGradient(colors: [Color(red: 0.22, green: 0.08, blue: 0.42), Color(red: 0.51, green: 0.29, blue: 0.90)], startPoint: .bottomLeading, endPoint: .topTrailing)
          VStack(spacing: 5) {
            UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 11,
                                   bottomTrailingRadius: 11, topTrailingRadius: 0)
              .fill(.black).frame(width: 104, height: 34)
            HStack(spacing: 4) {
              HStack(spacing: 3) {
                Image(systemName: "square.grid.2x2.fill")
                if labels { Text("Nook").fontWeight(.semibold) }
              }.padding(.horizontal, labels ? 4 : 1).padding(.vertical, 3)
                .background(.white.opacity(0.2), in: Capsule())
              Image(systemName: "play.fill")
              Image(systemName: "calendar")
              Image(systemName: "tray.fill")
              Image(systemName: "sparkles")
            }.font(.system(size: 6)).padding(.horizontal, 3).padding(.vertical, 1)
              .background(.black, in: Capsule())
          }
        }.frame(height: 76).clipShape(RoundedRectangle(cornerRadius: 10))
          .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? Color.accentColor : .white.opacity(0.13), lineWidth: selected ? 2 : 1))
        Text(labels ? "名稱與圖示" : "僅圖示").fontWeight(selected ? .semibold : .regular)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(labels ? "工具列顯示名稱與圖示" : "工具列僅顯示圖示")
      .accessibilityValue(selected ? "已選取" : "未選取")
  }
}
