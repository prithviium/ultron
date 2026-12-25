import EventKit

struct Plan: Sendable, Equatable { var id: String, title: String, date: Date?, isEvent = false }

/// Reminders and calendar events. The real one is the Mac's own Reminders and Calendar, so they also reach your iPhone.
@MainActor protocol Planner: AnyObject {
  func remind(_ title: String, at: Date) async throws
  func addEvent(_ title: String, at: Date) async throws
  /// Open reminders (dated ones up to `until`, and all without a date), plus events when asked for.
  func plans(until: Date, events: Bool) async throws -> [Plan]
  func finish(_ id: String) async throws
  func delete(_ id: String) async throws
}

enum PlanTrouble: Error { case noReminders, noCalendar, gone }

@MainActor final class MacPlanner: Planner {
  let store = EKEventStore()
  private func allow(_ kind: EKEntityType) async throws {
    guard try await kind == .reminder ? store.requestFullAccessToReminders() : store.requestFullAccessToEvents() else { throw kind == .reminder ? PlanTrouble.noReminders : .noCalendar }
  }
  func remind(_ title: String, at date: Date) async throws {
    try await allow(.reminder)
    let r = EKReminder(eventStore: store); r.title = title; r.calendar = store.defaultCalendarForNewReminders()
    r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date); r.addAlarm(EKAlarm(absoluteDate: date))
    try store.save(r, commit: true)
  }
  func addEvent(_ title: String, at date: Date) async throws {
    try await allow(.event)
    let e = EKEvent(eventStore: store); e.title = title; e.calendar = store.defaultCalendarForNewEvents
    e.startDate = date; e.endDate = date.addingTimeInterval(3600); e.addAlarm(EKAlarm(relativeOffset: -600))
    try store.save(e, span: .thisEvent, commit: true)
  }
  func plans(until: Date, events: Bool) async throws -> [Plan] {
    try await allow(.reminder)
    let open = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
    var all: [Plan] = await withCheckedContinuation { c in store.fetchReminders(matching: open) { found in
      c.resume(returning: (found ?? []).map { Plan(id: $0.calendarItemIdentifier, title: $0.title ?? "", date: $0.dueDateComponents.flatMap { Calendar.current.date(from: $0) }) }) } }
    all = all.filter { $0.date.map { $0 <= until } ?? true }
    if events {
      try await allow(.event)
      all += store.events(matching: store.predicateForEvents(withStart: Date(), end: until, calendars: nil)).filter { !$0.isAllDay }.map { Plan(id: $0.eventIdentifier ?? "", title: $0.title ?? "", date: $0.startDate, isEvent: true) }
    }
    return all.sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
  }
  private func reminder(_ id: String) throws -> EKReminder { guard let r = store.calendarItem(withIdentifier: id) as? EKReminder else { throw PlanTrouble.gone }; return r }
  func finish(_ id: String) async throws { let r = try reminder(id); r.isCompleted = true; try store.save(r, commit: true) }
  func delete(_ id: String) async throws { try store.remove(reminder(id), commit: true) }
}
