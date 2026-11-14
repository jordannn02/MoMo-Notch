import Combine
import CoreGraphics
import EventKit

struct CalendarTint: Sendable, Equatable {
  var red: Double = 0.55
  var green: Double = 0.55
  var blue: Double = 0.58
  init(_ color: CGColor?) {
    guard let converted = color?.converted(to: CGColorSpaceCreateDeviceRGB(), intent: .defaultIntent, options: nil),
          let components = converted.components, components.count >= 3 else { return }
    red = Double(components[0]); green = Double(components[1]); blue = Double(components[2])
  }
}
struct CalendarEntry: Identifiable, Sendable {
  let id: String
  let title: String
  let start: Date
  let end: Date
  let location: String?
  let url: URL?
  let allDay: Bool
  let tint: CalendarTint
}
struct CalendarChoice: Identifiable, Sendable {
  let id: String
  let title: String
  let tint: CalendarTint
  let isDefault: Bool
}
private struct CalendarSnapshot: Sendable {
  let events: [CalendarEntry]
  let calendars: [CalendarChoice]
}
enum CalendarCreateError: LocalizedError {
  case unauthorized, title, dates, calendar
  var errorDescription: String? {
    switch self {
    case .unauthorized: return "請先允許完整行事曆存取。"
    case .title: return "請輸入活動名稱。"
    case .dates: return "結束時間必須晚於開始時間。"
    case .calendar: return "選擇的行事曆無法新增活動，請重新選擇。"
    }
  }
}
// This gate is shared by both the UI entry point and the final EventKit write.
// The save closure cannot run unless all checks pass.
enum CalendarDraftValidation {
  static func validate(authorized: Bool, title: String, start: Date, end: Date, canWrite: Bool) throws {
    guard authorized else { throw CalendarCreateError.unauthorized }
    guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CalendarCreateError.title }
    guard start < end else { throw CalendarCreateError.dates }
    guard canWrite else { throw CalendarCreateError.calendar }
  }
  static func execute(authorized: Bool, title: String, start: Date, end: Date,
                      canWrite: Bool, save: () throws -> Void) throws {
    try validate(authorized: authorized, title: title, start: start, end: end, canWrite: canWrite)
    try save()
  }
}
// EventKit objects are created and used exclusively on this reader's serial queue.
private final class CalendarReader: @unchecked Sendable {
  private var eventStore: EKEventStore?
  private var store: EKEventStore {
    if let eventStore { return eventStore }
    let next = EKEventStore(); eventStore = next; return next
  }
  func read(from start: Date, to end: Date) -> CalendarSnapshot {
    let eventStore = store
    let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)
    let events = eventStore.events(matching: predicate).sorted { $0.startDate < $1.startDate }.map {
      CalendarEntry(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "", start: $0.startDate,
        end: $0.endDate, location: $0.location, url: $0.url, allDay: $0.isAllDay, tint: CalendarTint($0.calendar.cgColor))
    }
    let defaultID = eventStore.defaultCalendarForNewEvents?.calendarIdentifier
    let calendars = eventStore.calendars(for: .event).filter(\.allowsContentModifications).map {
      CalendarChoice(id: $0.calendarIdentifier, title: $0.title, tint: CalendarTint($0.cgColor), isDefault: $0.calendarIdentifier == defaultID)
    }
    return CalendarSnapshot(events: events, calendars: calendars)
  }
  func create(title: String, location: String, start: Date, end: Date, calendarID: String) throws {
    let authorized = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    let calendar = authorized ? store.calendar(withIdentifier: calendarID) : nil
    let canWrite = calendar.map { $0.type != .subscription && $0.allowsContentModifications } ?? false
    try CalendarDraftValidation.execute(authorized: authorized, title: title, start: start, end: end, canWrite: canWrite) {
      guard let calendar else { throw CalendarCreateError.calendar }
      let event = EKEvent(eventStore: store)
      event.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
      event.startDate = start; event.endDate = end; event.calendar = calendar
      let place = location.trimmingCharacters(in: .whitespacesAndNewlines)
      if !place.isEmpty {
        event.location = place
        if let link = URL(string: place), ["http", "https"].contains(link.scheme?.lowercased() ?? "") { event.url = link }
      }
      try store.save(event, span: .thisEvent, commit: true)
    }
  }
}

@MainActor
final class CalendarService: ObservableObject {
  static let shared = CalendarService()
  @Published private(set) var events: [CalendarEntry] = []
  @Published private(set) var calendars: [CalendarChoice] = []
  @Published private(set) var authorization = "notDetermined"
  private let store = EKEventStore()
  private let reader = CalendarReader()
  private let queue = DispatchQueue(label: "MoMoNotch.calendar", qos: .userInitiated)
  private var generation = 0
  private var requestedRange: (Date, Date)?
  private init() { refreshAuthorization() }
  func requestAccess() {
    #if DEBUG
    if ClickTestFixtures.enabled { refresh(); return }
    #endif
    Task { @MainActor in
      do { _ = try await store.requestFullAccessToEvents() }
      catch { NSLog("MoMoNotch: Calendar access failed: %@", error.localizedDescription) }
      refreshAuthorization()
      if let range = requestedRange { query(from: range.0, to: range.1) } else { refresh() }
    }
  }
  func refresh() {
    let now = Date()
    guard let end = Calendar.current.date(byAdding: .day, value: 7, to: now) else { return }
    query(from: now, to: end)
  }
  func refresh(month: Date) {
    guard let interval = Calendar.current.dateInterval(of: .month, for: month) else { return }
    // Include the next week so the agenda remains complete at a month boundary.
    let end = Calendar.current.date(byAdding: .day, value: 7, to: interval.end) ?? interval.end
    query(from: interval.start, to: end)
  }
  func refreshAuthorization() {
    #if DEBUG
    if ClickTestFixtures.enabled {
      authorization = "fullAccess"
      if calendars.isEmpty {
        let tint = CalendarTint(nil)
        calendars = [CalendarChoice(id: "synthetic-calendar", title: "Synthetic Calendar", tint: tint, isDefault: true)]
        let start = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: Date()) ?? Date()
        events = [CalendarEntry(id: "synthetic-event", title: "Synthetic Event", start: start,
          end: start.addingTimeInterval(1800), location: "Synthetic Location", url: nil,
          allDay: false, tint: tint)]
      }
      return
    }
    #endif
    let value: String
    switch EKEventStore.authorizationStatus(for: .event) {
    case .notDetermined: value = "notDetermined"
    case .restricted: value = "restricted"
    case .denied: value = "denied"
    case .fullAccess: value = "fullAccess"
    case .writeOnly: value = "writeOnly"
    @unknown default: value = "unknown"
    }
    if authorization != value { authorization = value }
    if value != "fullAccess" {
      generation += 1
      if !events.isEmpty { events = [] }
      if !calendars.isEmpty { calendars = [] }
    }
  }
  func createEvent(title: String, location: String, start: Date, end: Date, calendarID: String,
                   completion: @escaping (Result<Void, Error>) -> Void) {
    do {
      try CalendarDraftValidation.validate(authorized: authorization == "fullAccess", title: title,
        start: start, end: end, canWrite: calendars.contains(where: { $0.id == calendarID }))
    } catch { completion(.failure(error)); return }
    #if DEBUG
    if ClickTestFixtures.enabled {
      let place = location.trimmingCharacters(in: .whitespacesAndNewlines)
      let link = URL(string: place).flatMap { ["http", "https"].contains($0.scheme?.lowercased() ?? "") ? $0 : nil }
      events.append(CalendarEntry(id: UUID().uuidString, title: title.trimmingCharacters(in: .whitespacesAndNewlines),
        start: start, end: end, location: place.isEmpty ? nil : place, url: link,
        allDay: false, tint: CalendarTint(nil)))
      events.sort { $0.start < $1.start }
      completion(.success(()))
      return
    }
    #endif
    let reader = self.reader
    queue.async { [weak self] in
      let outcome = Result { try reader.create(title: title, location: location, start: start, end: end, calendarID: calendarID) }
      Task { @MainActor in
        if case .success = outcome, let self, let range = self.requestedRange { self.query(from: range.0, to: range.1) }
        completion(outcome)
      }
    }
  }
  private func query(from: Date, to: Date) {
    requestedRange = (from, to); refreshAuthorization()
    #if DEBUG
    if ClickTestFixtures.enabled { return }
    #endif
    guard authorization == "fullAccess" else { return }
    generation += 1
    let token = generation, reader = self.reader
    queue.async { [weak self] in
      let values = reader.read(from: from, to: to)
      Task { @MainActor in
        guard let self, token == self.generation,
              EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        self.events = values.events; self.calendars = values.calendars
      }
    }
  }
}
