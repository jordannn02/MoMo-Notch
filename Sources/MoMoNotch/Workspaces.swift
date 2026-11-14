import AppKit
import NotchCore
import SwiftUI

struct TrayWorkspaceView: View {
  @ObservedObject private var shelf = ShelfStore.shared
  @State private var query = ""
  @State private var list = false
  @State private var selected = Set<UUID>()
  private var filtered: [ShelfRecord] {
    shelf.items.filter {
      query.isEmpty || $0.url.lastPathComponent.localizedCaseInsensitiveContains(query)
    }
  }
  private var shareURLs: [URL] {
    shelf.items.filter { selected.isEmpty || selected.contains($0.id) }.map(\.url)
  }
  var body: some View {
    VStack(spacing: 10) {
      if shelf.items.isEmpty {
        VStack(spacing: 8) {
          Image(systemName: "tray.fill")
            .font(.system(size: 24, weight: .medium))
          Text("Files Tray").font(.system(size: 14, weight: .medium))
        }
        .foregroundStyle(.white.opacity(0.48))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
          RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(.white.opacity(0.10), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [7, 11]))
            .allowsHitTesting(false)
        }
        .accessibilityLabel("Files Tray，將檔案拖到這裡")
      } else {
        HStack(spacing: 8) {
          Image(systemName: "magnifyingglass").foregroundStyle(MoMoTheme.secondary)
          TextField("搜尋檔案", text: $query).textFieldStyle(.plain).font(.system(size: 11))
          if !selected.isEmpty {
            Text("已選 \(selected.count) 項").font(.system(size: 10)).foregroundStyle(MoMoTheme.accent)
          }
          Button(selected.count == shelf.items.count ? "取消全選" : "全選") {
            selected = selected.count == shelf.items.count ? [] : Set(shelf.items.map(\.id))
          }.font(.system(size: 10)).buttonStyle(.plain).foregroundStyle(MoMoTheme.secondary)
          Divider().frame(height: 13)
          Button {
            list.toggle()
          } label: {
            Image(systemName: list ? "rectangle.split.3x1" : "list.bullet")
          }.buttonStyle(.plain).help("切換檢視")
        }.padding(.horizontal, 11).padding(.vertical, 8).background(
          .white.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
        Group {
          if list {
            ScrollView {
              LazyVStack(spacing: 6) { ForEach(filtered) { item in itemView(item, list: true) } }
            }
          } else {
            // TrayFilesScrollView 0x10037dcb8 / 0x10037e1a8: horizontal, spacing 8,
            // horizontal padding 14 and vertical padding 10.
            ScrollView(.horizontal) {
              HStack(spacing: 8) {
                ForEach(filtered) { item in itemView(item, list: false) }
              }.padding(.horizontal, 14).padding(.vertical, 10)
            }
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
          .animation(.spring(response: 0.2, dampingFraction: 1), value: shelf.items.map(\.id))

        HStack {
          Text("點選可多選 · 雙擊開啟").font(.system(size: 10)).foregroundStyle(MoMoTheme.secondary)
          Spacer()
          Button {
            shelf.paste()
          } label: {
            Label("貼入", systemImage: "doc.on.clipboard")
          }.font(.system(size: 10)).buttonStyle(.plain).foregroundStyle(MoMoTheme.secondary)
          Button {
            PocketManager.shared.open(shareURLs)
          } label: {
            Label("開啟口袋", systemImage: "square.stack.3d.up")
          }.font(.system(size: 10)).buttonStyle(.plain).foregroundStyle(MoMoTheme.secondary)
        }
      }
      if let message = shelf.message {
        Text(message).font(.caption2).foregroundStyle(.orange).onTapGesture { shelf.message = nil }
      }
    }
    .overlay(alignment: .topTrailing) {
      HStack(spacing: 7) {
        Button { shelf.share(shareURLs, service: .sendViaAirDrop) } label: {
          Label("AirDrop", systemImage: "square.and.arrow.up")
            .frame(minWidth: 24, minHeight: 24).contentShape(Rectangle())
        }
          .disabled(shelf.items.isEmpty).help("AirDrop 傳送").accessibilityLabel("AirDrop 傳送")
        Button { selected = []; shelf.clear() } label: {
          Image(systemName: "trash").frame(width: 24, height: 24).contentShape(Rectangle())
        }
          .disabled(shelf.items.isEmpty).help("清空抽屜").accessibilityLabel("清空抽屜")
          .accessibilityIdentifier("tray.clear")
        Button { shelf.pickFiles() } label: {
          Image(systemName: "plus").frame(width: 24, height: 24).contentShape(Rectangle())
        }
          .help("加入檔案").accessibilityLabel("加入檔案")
        Menu {
          Button("加入檔案⋯") { shelf.pickFiles() }
          Button("從剪貼簿貼入") { shelf.paste() }
          Button("AirDrop 傳送") { shelf.share(shareURLs, service: .sendViaAirDrop) }
            .disabled(shelf.items.isEmpty)
          Button("開啟口袋") { PocketManager.shared.open(shareURLs) }
            .disabled(shelf.items.isEmpty)
          Divider()
          Button("清空抽屜") { selected = []; shelf.clear() }
            .disabled(shelf.items.isEmpty)
        } label: { Image(systemName: "ellipsis") }
        .menuStyle(.borderlessButton).fixedSize().help("抽屜選項")
      }
      .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
      .buttonStyle(.plain).padding(.trailing, 6).offset(y: -28)
    }
    .onChange(of: shelf.items.map(\.id)) { _, ids in selected.formIntersection(Set(ids)) }
  }
  private func itemView(_ item: ShelfRecord, list: Bool) -> some View {
    let isSelected = selected.contains(item.id)
    return Group {
      if list {
        HStack(spacing: 10) {
          WorkspaceFileIcon(path: item.path).frame(width: 29, height: 29)
          VStack(alignment: .leading, spacing: 3) {
            Text(item.url.lastPathComponent).font(.system(size: 12, weight: .medium)).lineLimit(1)
            Text(item.url.deletingLastPathComponent().path).font(.system(size: 9)).foregroundStyle(
              MoMoTheme.secondary
            ).lineLimit(1)
          }
          Spacer()
          Image(systemName: isSelected ? "checkmark.circle.fill" : "circle").foregroundStyle(
            isSelected ? MoMoTheme.accent : .white.opacity(0.15))
        }.padding(10)
      } else {
        VStack(spacing: 8) {
          WorkspaceFileIcon(path: item.path).frame(width: 46, height: 46)
          Text(item.url.lastPathComponent).font(.system(size: 10, weight: .medium)).lineLimit(2)
            .multilineTextAlignment(.center).frame(height: 27)
        }.padding(.vertical, 6).frame(width: 60)
          .overlay(alignment: .topTrailing) {
            if isSelected {
              Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(
                MoMoTheme.accent
              ).padding(7).allowsHitTesting(false)
            }
          }
      }
    }.background(
      isSelected ? MoMoTheme.accent.opacity(0.10) : .white.opacity(0.035),
      in: RoundedRectangle(cornerRadius: 12)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 12).stroke(
        isSelected ? MoMoTheme.accent.opacity(0.7) : MoMoTheme.stroke, lineWidth: 1)
    )
    .contentShape(RoundedRectangle(cornerRadius: 12))
    .onTapGesture(count: 2) { NSWorkspace.shared.open(item.url) }
    .onTapGesture { if !selected.insert(item.id).inserted { selected.remove(item.id) } }
    .accessibilityElement(children: .combine).accessibilityLabel(item.url.lastPathComponent)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider(object: item.url as NSURL) }
    .contextMenu {
      Button("開啟") { NSWorkspace.shared.open(item.url) }
      Button("在 Finder 顯示") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
      Button("AirDrop⋯") { shelf.share([item.url], service: .sendViaAirDrop) }
      Button("移到新口袋") { PocketManager.shared.open([item.url]) }
      Divider()
      Button("從抽屜移除") { shelf.remove(item.id) }
    }
  }
}

struct ClipboardWorkspaceView: View {
  @ObservedObject private var clipboard = ClipboardService.shared
  @State private var search = ""
  @State private var pinnedOnly = false
  @State private var copied: UUID?
  @State private var hovered: UUID?
  private var filtered: [ClipboardEntry] {
    clipboard.items.filter {
      (!pinnedOnly || $0.pinned) && (search.isEmpty || $0.text.localizedCaseInsensitiveContains(search))
    }.sorted { a, b in a.pinned != b.pinned ? a.pinned : a.createdAt > b.createdAt }
  }
  var body: some View {
    // ClipboardPanel 0x1000c2a00: toolbar above a horizontal card shelf; VStack spacing 11.
    VStack(alignment: .leading, spacing: 11) {
      HStack(spacing: 8) {
        Label("Clipboard", systemImage: "clipboard").font(.system(size: 12, weight: .semibold))
        Spacer(minLength: 4)
        if clipboard.isEnabled {
          Button {
            pinnedOnly.toggle()
          } label: {
            Image(systemName: pinnedOnly ? "pin.fill" : "pin")
              .frame(width: 22, height: 22).contentShape(Rectangle())
          }.help(pinnedOnly ? "顯示全部" : "只顯示釘選")
            .foregroundStyle(pinnedOnly ? .white : .white.opacity(0.5))
          HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("搜尋", text: $search).textFieldStyle(.plain)
          }.font(.system(size: 11)).padding(.horizontal, 8).padding(.vertical, 5)
            .frame(width: 150).background(.white.opacity(0.07), in: Capsule())
          Menu {
            Button("暫停紀錄") { clipboard.stop() }
            Button("清除紀錄") { clipboard.clear() }
          } label: { Image(systemName: "ellipsis") }
            .menuStyle(.borderlessButton).frame(width: 24).help("剪貼簿選項")
        }
      }.buttonStyle(.plain)
      if !clipboard.isEnabled {
        VStack(spacing: 12) {
          EmptyCard(icon: "doc.on.clipboard", title: "保留複製過的文字",
                    detail: "啟用後，文字紀錄會儲存在這台 Mac，可搜尋、釘選並再次複製。")
          Button("啟用剪貼簿紀錄") { clipboard.start() }
            .buttonStyle(.borderedProminent).controlSize(.small)
        }.padding(.bottom, 10)
      } else if filtered.isEmpty {
        EmptyCard(icon: "clipboard", title: clipboard.items.isEmpty ? "還沒有紀錄" : "沒有符合的紀錄",
                  detail: clipboard.items.isEmpty ? "複製文字後，內容會顯示在這裡。" : "試試其他搜尋文字，或切換釘選篩選。")
      } else {
        GeometryReader { geometry in
          ScrollView(.horizontal) {
            LazyHStack(spacing: 10) {
              ForEach(filtered) { item in
                clipboardCard(item, height: min(191, max(90, geometry.size.height - 12)))
              }
            }.padding(.vertical, 2)
          }
        }
      }
    }.animation(.spring(response: 0.22, dampingFraction: 1), value: pinnedOnly)
      .animation(.spring(response: 0.22, dampingFraction: 1), value: clipboard.items.map(\.id))
  }

  private func clipboardCard(_ item: ClipboardEntry, height: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 6) {
        Image(systemName: item.text.hasPrefix("http") ? "link" : "text.alignleft")
        Text(item.text.hasPrefix("http") ? "Link" : "Text").fontWeight(.medium)
        Spacer()
        if item.pinned { Image(systemName: "pin.fill").font(.system(size: 9)) }
        Text(item.createdAt, style: .time).font(.system(size: 9)).foregroundStyle(.secondary)
      }.font(.system(size: 10)).padding(.horizontal, 12).frame(height: 30)
        .background(.white.opacity(0.045))
      Text(item.text).font(.system(size: 12)).lineSpacing(3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(12).clipped()
      HStack(spacing: 8) {
        Text(copied == item.id ? "已複製" : "點一下複製")
          .font(.system(size: 9)).foregroundStyle(.secondary)
        Spacer()
        Button {
          clipboard.togglePin(item.id)
        } label: {
          Image(systemName: item.pinned ? "pin.fill" : "pin")
            .frame(width: 22, height: 22).contentShape(Rectangle())
        }.help(item.pinned ? "取消釘選" : "釘選")
        Button {
          clipboard.remove(item.id)
        } label: { Image(systemName: "xmark").frame(width: 22, height: 22).contentShape(Rectangle()) }.help("移除")
      }.font(.system(size: 10)).buttonStyle(.plain).padding(.horizontal, 20).padding(.bottom, 10)
    }.frame(width: 221, height: height).background(.white.opacity(0.055))
      .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(
        .white.opacity(copied == item.id ? 0.5 : hovered == item.id ? 0.22 : 0.11), lineWidth: 1).allowsHitTesting(false))
      .contentShape(RoundedRectangle(cornerRadius: 22))
      .onTapGesture {
        clipboard.copy(item)
        copied = item.id
      }
      .onHover { hovered = $0 ? item.id : nil }
      .task(id: copied) {
        guard copied == item.id else { return }
        try? await Task.sleep(for: .seconds(1.5))
        guard !Task.isCancelled, copied == item.id else { return }
        copied = nil
      }
      .contextMenu {
        Button("複製") { clipboard.copy(item); copied = item.id }
        Button(item.pinned ? "取消釘選" : "釘選") { clipboard.togglePin(item.id) }
        Button("移除") { clipboard.remove(item.id) }
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(item.text)
  }
}

struct CalendarWorkspaceView: View {
  @ObservedObject private var calendar = CalendarService.shared
  @State private var month = Calendar.current.dateInterval(of: .month, for: Date())!.start
  @State private var selectedDay = Calendar.current.startOfDay(for: Date())
  @State private var composing = false
  @State private var title = ""
  @State private var location = ""
  @State private var start = Date()
  @State private var minutes = 30
  @State private var calendarID = ""
  @State private var saving = false
  @State private var saveError: String?
  @FocusState private var titleFocused: Bool
  private let accent = Color(red: 1, green: 0.32, blue: 0.31)
  private var systemCalendar: Calendar { var value = Calendar.current; value.firstWeekday = 1; return value }
  private var monthCells: [Date?] {
    guard let interval = systemCalendar.dateInterval(of: .month, for: month),
          let days = systemCalendar.range(of: .day, in: .month, for: month) else { return [] }
    let leading = (systemCalendar.component(.weekday, from: interval.start) - 1 + 7) % 7
    return Array(repeating: nil, count: leading) + days.map { systemCalendar.date(byAdding: .day, value: $0 - 1, to: interval.start) }
  }
  private func events(on day: Date) -> [CalendarEntry] {
    let first = systemCalendar.startOfDay(for: day)
    guard let next = systemCalendar.date(byAdding: .day, value: 1, to: first) else { return [] }
    return calendar.events.filter { $0.start < next && $0.end > first }
  }
  private var upcoming: [Date] {
    (0..<14).compactMap { systemCalendar.date(byAdding: .day, value: $0, to: selectedDay) }
      .filter { systemCalendar.isDate($0, inSameDayAs: selectedDay) || !events(on: $0).isEmpty }
  }
  var body: some View {
    Group {
      if calendar.authorization != "fullAccess" && calendar.authorization != "authorized" {
        VStack(spacing: 0) {
          Image(systemName: "calendar.badge.exclamationmark")
            .font(.system(size: 26, weight: .semibold)).foregroundStyle(accent)
            .frame(height: 30).padding(.bottom, 12)
          Text("Allow Calendar access").font(.system(size: 14, weight: .semibold)).padding(.bottom, 8)
          Text("See and create events from your Mac's Calendar — iCloud,\nGoogle and any account added in System Settings.")
            .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.58))
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
          Button("Allow Access") {
            if calendar.authorization == "denied" || calendar.authorization == "restricted" {
              if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { NSWorkspace.shared.open(url) }
            } else { calendar.requestAccess() }
          }.buttonStyle(.borderedProminent).controlSize(.regular)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ZStack {
          HStack(alignment: .top, spacing: 24) {
            agenda.frame(width: 250)
            monthGrid.frame(width: 252)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
          .blur(radius: composing ? 7 : 0).allowsHitTesting(!composing)
          if composing { composer.transition(.opacity.combined(with: .scale(scale: 0.96))) }
        }
      }
    }
    .onAppear { calendar.refresh(month: month) }
    .onChange(of: month) { _, value in calendar.refresh(month: value) }
    .onChange(of: calendar.authorization) { _, value in if value == "fullAccess" { calendar.refresh(month: month) } }
  }
  private var agenda: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 4) {
        Text(selectedDay.formatted(.dateTime.weekday(.abbreviated)).uppercased()).foregroundStyle(accent)
        Text("\(systemCalendar.component(.day, from: selectedDay))").foregroundStyle(.white)
        Text("W\(Calendar(identifier: .iso8601).component(.weekOfYear, from: selectedDay))").foregroundStyle(accent.opacity(0.7))
        Spacer()
      }.font(.system(size: 13, weight: .bold)).frame(height: 24)
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          ForEach(upcoming, id: \.self) { day in
            let dayEvents = events(on: day)
            VStack(alignment: .leading, spacing: 6) {
              if !systemCalendar.isDate(day, inSameDayAs: selectedDay) {
                Text(day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()).uppercased())
                  .font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.42))
              }
              if dayEvents.isEmpty {
                HStack {
                  Text("No events").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.42))
                  Spacer()
                  Button { beginComposer(day: day) } label: {
                    Label("New Event", systemImage: "plus")
                      .font(.system(size: 11, weight: .semibold)).foregroundStyle(accent)
                      .padding(.horizontal, 9).padding(.vertical, 4).background(accent.opacity(0.15), in: Capsule())
                      .contentShape(Rectangle())
                  }.buttonStyle(.plain)
                }
              } else {
                ForEach(dayEvents) { event in eventRow(event) }
              }
            }
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }
      .overlay(alignment: .bottom) {
        LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
          .frame(height: 16).allowsHitTesting(false)
      }
    }
  }
  private func eventRow(_ event: CalendarEntry) -> some View {
    let color = Color(red: event.tint.red, green: event.tint.green, blue: event.tint.blue)
    return HStack(alignment: .top, spacing: 8) {
      RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 3)
      VStack(alignment: .leading, spacing: 3) {
        Text(event.title).font(.system(size: 11, weight: .semibold)).lineLimit(2).foregroundStyle(.white)
        if event.allDay { Text("All day").font(.system(size: 11, weight: .semibold)).foregroundStyle(color) }
        else { Text("\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))").font(.system(size: 10)).foregroundStyle(color) }
        if let location = event.location, !location.isEmpty { Text(location).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1) }
      }.frame(maxWidth: .infinity, alignment: .leading)
      if let url = event.url { Button { NSWorkspace.shared.open(url) } label: { Image(systemName: "arrow.up.right") }.buttonStyle(.plain).help("開啟活動連結") }
    }
    .padding(5).frame(minHeight: 40).background(color.opacity(0.17), in: RoundedRectangle(cornerRadius: 7))
  }
  private var monthGrid: some View {
    VStack(spacing: 4) {
      HStack(spacing: 6) {
        Spacer()
        Button { beginComposer(day: selectedDay) } label: { Image(systemName: "plus").frame(width: 20, height: 20).background(.white.opacity(0.12), in: Circle()) }
          .help("新增活動")
        Button { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app")) } label: {
          Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 20, height: 20).background(.white.opacity(0.12), in: Circle())
        }.help("開啟系統行事曆")
        Menu {
          Button("上個月") { shiftMonth(-1) }
          Button("這個月") { selectedDay = systemCalendar.startOfDay(for: Date()); month = systemCalendar.dateInterval(of: .month, for: Date())!.start }
          Button("下個月") { shiftMonth(1) }
        } label: { Text(month.formatted(.dateTime.month(.abbreviated)).uppercased()).font(.system(size: 13, weight: .bold)).foregroundStyle(accent) }
          .menuStyle(.borderlessButton).fixedSize().help("切換月份")
      }.buttonStyle(.plain).font(.system(size: 10, weight: .bold)).frame(height: 24)
      LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: 0), count: 7), spacing: 1) {
        ForEach(0..<7, id: \.self) { index in
          Text(systemCalendar.veryShortStandaloneWeekdaySymbols[index]).font(.system(size: 11, weight: .semibold))
            .foregroundStyle(index == 0 || index == 6 ? .white.opacity(0.4) : .white.opacity(0.9)).frame(height: 22)
        }
        ForEach(Array(monthCells.enumerated()), id: \.offset) { _, date in
          if let date {
            Button { selectedDay = date } label: {
              VStack(spacing: 0) {
                Text("\(systemCalendar.component(.day, from: date))").font(.system(size: 13, weight: .semibold))
                  .frame(width: 26, height: 24)
                  .foregroundStyle(.white.opacity(systemCalendar.isDateInWeekend(date) && !systemCalendar.isDate(date, inSameDayAs: selectedDay) ? 0.4 : 1))
                  .background(systemCalendar.isDate(date, inSameDayAs: selectedDay) ? accent : .clear, in: Circle())
                Circle().fill(events(on: date).isEmpty ? .clear : .white.opacity(0.4)).frame(width: 3, height: 3)
              }.frame(width: 36, height: 28).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(date.formatted(date: .complete, time: .omitted))
          } else { Color.clear.frame(width: 36, height: 28) }
        }
      }
    }
  }
  private var composer: some View {
    VStack(spacing: 9) {
      HStack(spacing: 10) {
        Image(systemName: "calendar.badge.plus").font(.system(size: 16, weight: .semibold))
          .frame(width: 36, height: 36).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
        VStack(alignment: .leading, spacing: 2) {
          Text("New Event").font(.system(size: 14, weight: .semibold))
          Text("\(start.formatted(date: .abbreviated, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))")
            .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
        }
        Spacer(minLength: 0)
        Button("Today") { moveDraft(days: 0) }.disabled(saving)
        Button("Tomorrow") { moveDraft(days: 1) }.disabled(saving)
        Button("+1 Week") { moveDraft(days: 7) }.disabled(saving)
      }.buttonStyle(ComposerPill())
      TextField("Event title", text: $title).textFieldStyle(.plain).font(.system(size: 13))
        .padding(.horizontal, 10).frame(height: 30).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
        .focused($titleFocused).disabled(saving)
      HStack(spacing: 8) {
        Image(systemName: "link").foregroundStyle(.secondary)
        TextField("Location or meeting link", text: $location).textFieldStyle(.plain).disabled(saving)
      }.font(.system(size: 12)).padding(.horizontal, 10).frame(height: 30).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
      HStack(spacing: 6) {
        DatePicker("開始", selection: $start, displayedComponents: [.date, .hourAndMinute]).labelsHidden().controlSize(.small).disabled(saving)
        Spacer(minLength: 0)
        Menu {
          ForEach([15, 30, 45, 60, 90, 120, 180], id: \.self) { value in Button("\(value) min") { minutes = value } }
        } label: { Label("\(minutes) min", systemImage: "clock") }.menuStyle(.borderlessButton).fixedSize().disabled(saving)
        Menu {
          ForEach(calendar.calendars) { choice in Button(choice.title) { calendarID = choice.id } }
        } label: {
          HStack(spacing: 4) {
            if let choice = calendar.calendars.first(where: { $0.id == calendarID }) {
              Circle().fill(Color(red: choice.tint.red, green: choice.tint.green, blue: choice.tint.blue)).frame(width: 9, height: 9)
              Text(choice.title).lineLimit(1)
            } else { Text("選擇日曆") }
          }
        }.menuStyle(.borderlessButton).frame(maxWidth: 100).disabled(saving)
      }.font(.system(size: 11, weight: .medium))
      if let saveError { Text(saveError).font(.system(size: 10)).foregroundStyle(.red).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading) }
      HStack(spacing: 10) {
        Button("Cancel") { composing = false }.disabled(saving).frame(maxWidth: .infinity)
        Button(saving ? "Saving…" : "Add Event") { saveEvent() }.disabled(saving || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || calendarID.isEmpty)
          .frame(maxWidth: .infinity)
      }.buttonStyle(ComposerPill())
    }
    .padding(14).frame(width: 470)
    .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.12), lineWidth: 1))
  }
  private var end: Date { start.addingTimeInterval(Double(minutes) * 60) }
  private func beginComposer(day: Date) {
    title = ""; location = ""; minutes = 30; saveError = nil
    let today = Date(), parts = systemCalendar.dateComponents([.hour, .minute], from: today)
    start = systemCalendar.date(bySettingHour: parts.hour ?? 9, minute: parts.minute ?? 0, second: 0, of: day) ?? day
    calendarID = calendar.calendars.first(where: \.isDefault)?.id ?? calendar.calendars.first?.id ?? ""
    composing = true; titleFocused = true
  }
  private func moveDraft(days: Int) {
    guard let day = systemCalendar.date(byAdding: .day, value: days, to: Date()) else { return }
    let parts = systemCalendar.dateComponents([.hour, .minute], from: start)
    start = systemCalendar.date(bySettingHour: parts.hour ?? 9, minute: parts.minute ?? 0, second: 0, of: day) ?? day
  }
  private func saveEvent() {
    guard !saving else { return }
    saving = true; saveError = nil
    calendar.createEvent(title: title, location: location, start: start, end: end, calendarID: calendarID) { result in
      saving = false
      switch result { case .success: composing = false; case .failure(let error): saveError = error.localizedDescription }
    }
  }
  private func shiftMonth(_ delta: Int) {
    guard let next = systemCalendar.date(byAdding: .month, value: delta, to: month) else { return }
    month = next; selectedDay = next
  }
}
private struct ComposerPill: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 11, weight: .semibold)).lineLimit(1)
      .padding(.horizontal, 10).padding(.vertical, 6)
      .background(.white.opacity(configuration.isPressed ? 0.18 : 0.09), in: Capsule())
      .contentShape(Rectangle())
  }
}

@MainActor
final class PocketManager: NSObject, NSWindowDelegate {
  static let shared = PocketManager()
  private var windows: [NSWindow] = []
  func open(_ urls: [URL] = []) {
    let model = PocketState(urls: urls)
    let panel = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 320, height: 280),
      styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.title = "MoMo 口袋"
    panel.delegate = self
    panel.isReleasedWhenClosed = false
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.contentView = NSHostingView(rootView: PocketView(model: model))
    panel.center()
    panel.setFrameOrigin(
      NSPoint(
        x: panel.frame.minX + CGFloat(windows.count % 5) * 30,
        y: panel.frame.minY - CGFloat(windows.count % 5) * 30))
    windows.append(panel)
    panel.makeKeyAndOrderFront(nil)
  }
  func windowWillClose(_ notification: Notification) {
    guard let window = notification.object as? NSWindow else { return }
    windows.removeAll { $0 === window }
    window.contentView = nil
  }
}

@MainActor
final class PocketState: ObservableObject {
  @Published var urls: [URL]
  init(urls: [URL]) { self.urls = urls }
  func add(_ incoming: [URL]) {
    var seen = Set(urls)
    urls += incoming.filter { seen.insert($0).inserted }
  }
}

struct PocketView: View {
  @ObservedObject var model: PocketState
  @State private var targeted = false
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label("口袋", systemImage: "square.stack.3d.up").font(.headline)
        Spacer()
        Button("加入抽屜") { ShelfStore.shared.add(model.urls) }.controlSize(.small)
      }
      if model.urls.isEmpty {
        EmptyCard(icon: "tray.and.arrow.down", title: "拖入檔案", detail: "把檔案集中到口袋，再拖到其他地方。")
      } else {
        ScrollView {
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))]) {
            ForEach(model.urls, id: \.self) { url in
              VStack {
                WorkspaceFileIcon(path: url.path).frame(width: 40, height: 40)
                Text(url.lastPathComponent).font(.caption2).lineLimit(2)
              }.padding(8).onDrag { NSItemProvider(object: url as NSURL) }.contextMenu {
                Button("從口袋移除") { model.urls.removeAll { $0 == url } }
              }
            }
          }
        }
      }
      Text("\(model.urls.count) 個項目").font(.caption2).foregroundStyle(.secondary)
    }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity).background(
      targeted ? Color.cyan.opacity(0.15) : Color(nsColor: .windowBackgroundColor)
    ).preferredColorScheme(.dark)
      .dropDestination(for: URL.self) { urls, _ in
        model.add(urls.filter(\.isFileURL))
        return !urls.isEmpty
      } isTargeted: {
        targeted = $0
      }
  }
}

// File icons load off the SwiftUI render path; late replies cannot replace a reused cell's icon.
private struct WorkspaceFileIcon: View {
  let path: String
  @State private var image: NSImage?
  @State private var representedPath = ""
  var body: some View {
    Group {
      if let image {
        Image(nsImage: image).resizable().scaledToFit()
      } else {
        Image(systemName: "doc").resizable().scaledToFit().foregroundStyle(.secondary)
      }
    }.task(id: path) {
      representedPath = path
      image = nil
      FileIconCache.shared.load(path) { result in
        guard representedPath == path else { return }
        image = result
      }
    }
  }
}

struct PrompterWorkspaceView: View {
  @Binding var pinned: Bool
  @ObservedObject private var store = UtilityStore.shared
  @StateObject private var playback = PrompterPlaybackController()
  @AppStorage("MoMoNotch.prompterTitle") private var scriptTitle = "My Script"
  @AppStorage("MoMoNotch.prompterSpeed") private var speed = 1.0
  @AppStorage("MoMoNotch.prompterFontPreset") private var fontPreset = 0
  @State private var editing = false
  @State private var contentHeight = 0.0
  @State private var viewportHeight = 0.0
  private var hasScript: Bool { !store.script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  private var fontSize: Double { [24.0, 30.0, 36.0][min(2, max(0, fontPreset))] }
  private var speedDisplay: String {
    let tenths = speed * 10
    return String(format: abs(tenths - tenths.rounded()) < 0.0001 ? "%.1f×" : "%.2f×", speed)
  }
  private var startTitle: String {
    switch playback.phase {
    case .countingDown: return "Cancel"
    case .reading: return "Pause"
    case .paused: return "Resume"
    default: return "Start"
    }
  }
  var body: some View {
    // Safe runtime reference: content 640x250, inset 12h / 10top / 14bottom.
    VStack(spacing: 10) {
      header.frame(height: 28)
      readingArea.frame(maxWidth: .infinity, maxHeight: .infinity)
      controls.frame(height: 28)
    }.padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 14)
      .foregroundStyle(.white)
      .onAppear {
        speed = min(3, max(0.25, speed))
        fontPreset = min(2, max(0, fontPreset))
        playback.speedMultiplier = speed
      }
      .onChange(of: speed) { _, value in playback.speedMultiplier = value }
      .onChange(of: store.script) { _, _ in playback.reset() }
      .onDisappear { playback.release() }
  }
  private var header: some View {
    HStack(spacing: 8) {
      Menu {
        Button("編輯稿件⋯") { playback.reset(); editing = true }
        Button("回到稿件開頭") { playback.reset() }
      } label: {
        HStack(spacing: 7) {
          Image(systemName: "doc.text").font(.system(size: 12))
          Text(scriptTitle.isEmpty ? "My Script" : scriptTitle)
            .font(.system(size: 12, weight: .semibold)).lineLimit(1)
          Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary)
        }.padding(.horizontal, 12).frame(height: 28)
          .background(.white.opacity(0.07), in: Capsule())
          .contentShape(Rectangle())
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("選擇或編輯自動儲存的稿件")
      Spacer(minLength: 12)
      HStack(spacing: 0) {
        Label("Scroll", systemImage: "arrow.up.and.down.text.horizontal")
          .font(.system(size: 12, weight: .semibold)).frame(width: 72, height: 24)
          .foregroundStyle(.black).background(.white.opacity(0.93), in: Capsule())
        Button {} label: {
          Label("Voice", systemImage: "waveform").font(.system(size: 12, weight: .semibold))
            .frame(width: 68, height: 24)
        }.buttonStyle(.plain).disabled(true).foregroundStyle(.white.opacity(0.55))
          .help("語音跟讀尚未提供，請使用 Scroll 模式")
      }.padding(2).background(.white.opacity(0.07), in: Capsule())
      Button { pinned.toggle() } label: {
        Image(systemName: pinned ? "lock.fill" : "lock.open.fill")
          .font(.system(size: 12, weight: .semibold)).frame(width: 28, height: 28)
          .foregroundStyle(pinned ? Color.blue : .white.opacity(0.6))
          .background(.white.opacity(pinned ? 0.25 : 0.07), in: Circle())
          .overlay(Circle().strokeBorder(.white.opacity(pinned ? 0.12 : 0.04), lineWidth: 0.75))
          .contentShape(Rectangle())
      }.buttonStyle(.plain).help(pinned ? "解除固定" : "固定提詞機，移開游標時保持開啟")
    }
  }
  private var readingArea: some View {
    GeometryReader { geometry in
      ZStack {
        Color(white: 0.035)
        if editing {
          VStack(spacing: 8) {
            HStack {
              TextField("稿件名稱", text: $scriptTitle).textFieldStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
              Text("自動儲存").font(.system(size: 10)).foregroundStyle(.secondary)
              Button("Done") { editing = false }.buttonStyle(.plain).font(.system(size: 11, weight: .semibold))
            }
            TextEditor(text: $store.script).scrollContentBackground(.hidden)
              .font(.system(size: 14)).background(.clear)
          }.padding(12)
        } else {
          // Measure the real configured script even during the idle/countdown cover.
          Text(store.script).font(.system(size: fontSize, weight: .medium)).lineSpacing(6)
            .frame(width: max(1, geometry.size.width - 36), alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { textGeometry in
              Color.clear.onAppear { updateContent(textGeometry.size.height, viewport: geometry.size.height) }
                .onChange(of: textGeometry.size.height) { _, value in updateContent(value, viewport: geometry.size.height) }
            })
            .offset(y: geometry.size.height * 0.35 - playback.offset)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .opacity(playback.phase == .idle || playback.phase == .countingDown ? 0 : 1)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white, location: 0.12),
              .init(color: .white, location: 0.88), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
          readingGuide(height: geometry.size.height).allowsHitTesting(false)
          if playback.phase == .idle {
            VStack(spacing: 8) {
              Image(systemName: "play.circle").font(.system(size: 22, weight: .regular)).foregroundStyle(.white.opacity(0.55))
              Text("Press Start and read along").font(.system(size: 14, weight: .semibold))
              Text(hasScript ? "A 3-second countdown gives you time to get ready." : "Choose Edit Script from the script menu to get started.")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.5))
            }.offset(y: 15)
          } else if playback.phase == .countingDown {
            Text("\(playback.countdown)").font(.system(size: 48, weight: .semibold, design: .rounded))
              .contentTransition(.numericText(countsDown: true)).accessibilityLabel("\(playback.countdown) 秒後開始")
          }
          VStack {
            Spacer()
            GeometryReader { track in
              Capsule().fill(.white.opacity(0.10))
              Capsule().fill(.white.opacity(0.55)).frame(width: track.size.width * playback.progress)
            }.frame(height: 3).padding(.horizontal, 18).padding(.bottom, 8)
          }.allowsHitTesting(false)
        }
      }.clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
        .onAppear { viewportHeight = geometry.size.height; playback.configure(contentHeight: contentHeight, viewportHeight: viewportHeight) }
        .onChange(of: geometry.size.height) { _, height in
          viewportHeight = height
          playback.configure(contentHeight: contentHeight, viewportHeight: height)
        }
    }
  }
  private func readingGuide(height: CGFloat) -> some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: max(0, height * 0.35 - 15))
      ZStack(alignment: .leading) {
        LinearGradient(colors: [.clear, .white.opacity(0.035), .clear], startPoint: .top, endPoint: .bottom)
        Image(systemName: "play.fill").font(.system(size: 6)).foregroundStyle(.white.opacity(0.5)).padding(.leading, 4)
      }.frame(height: 30)
      Spacer(minLength: 0)
    }
  }
  private var controls: some View {
    HStack(spacing: 8) {
      Button { playback.reset() } label: {
        Image(systemName: "backward.end.fill").font(.system(size: 12, weight: .semibold))
          .frame(width: 28, height: 28).background(.white.opacity(0.07), in: Circle()).contentShape(Rectangle())
      }.help("回到稿件開頭")
      Button {
        if playback.phase == .reading || playback.phase == .countingDown { playback.pause() }
        else { playback.start(hasScript: hasScript) }
      } label: {
        Label(startTitle, systemImage: playback.phase == .reading ? "pause.fill" : playback.phase == .countingDown ? "xmark" : "play.fill")
          .font(.system(size: 12, weight: .semibold)).frame(width: 92, height: 28)
          .foregroundStyle(.black).background(.white, in: Capsule()).contentShape(Rectangle())
      }.disabled(!hasScript || editing).opacity(!hasScript || editing ? 0.45 : 1)
      Spacer(minLength: 12)
      adjustmentPill(value: speedDisplay, icon: "speedometer", canDecrease: speed > 0.25, canIncrease: speed < 3,
                     decrease: { speed = max(0.25, speed - 0.25) }, increase: { speed = min(3, speed + 0.25) })
      adjustmentPill(value: "\(min(2, max(0, fontPreset)) + 1)/3", icon: "textformat.size", canDecrease: fontPreset > 0, canIncrease: fontPreset < 2,
                     decrease: { fontPreset = max(0, fontPreset - 1) }, increase: { fontPreset = min(2, fontPreset + 1) })
    }.buttonStyle(.plain)
  }
  private func adjustmentPill(value: String, icon: String, canDecrease: Bool, canIncrease: Bool,
                              decrease: @escaping () -> Void, increase: @escaping () -> Void) -> some View {
    HStack(spacing: 3) {
      Button(action: decrease) { Image(systemName: "minus").frame(width: 22, height: 24).contentShape(Rectangle()) }
        .disabled(!canDecrease).accessibilityLabel(icon == "speedometer" ? "降低速度" : "縮小字級")
      Image(systemName: icon).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
      Text(value).font(.system(size: 12, weight: .semibold)).monospacedDigit()
      Button(action: increase) { Image(systemName: "plus").frame(width: 22, height: 24).contentShape(Rectangle()) }
        .disabled(!canIncrease).accessibilityLabel(icon == "speedometer" ? "提高速度" : "放大字級")
    }.font(.system(size: 10, weight: .semibold)).padding(.horizontal, 5).frame(width: 104, height: 28)
      .background(.white.opacity(0.07), in: Capsule())
  }
  private func updateContent(_ height: CGFloat, viewport: CGFloat) {
    contentHeight = height
    viewportHeight = viewport
    playback.configure(contentHeight: height, viewportHeight: viewport)
  }
}
