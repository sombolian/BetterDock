import AppKit
import EventKit
import SwiftUI

enum CalendarAccess { case unasked, allowed, refused }

/// Where events come from: the Mac's calendars, or made-up ones in a test.
protocol EventBook: AnyObject {
    var access: CalendarAccess { get }
    /// macOS asks the user. Answers on the main thread.
    func ask(_ done: @escaping () -> Void)
    /// Blocks. Not for the main thread.
    func events(from start: Date, to end: Date) -> [CalendarEvent]
    /// Called on the main thread whenever a calendar changed.
    var changed: () -> Void { get set }
}

/// The events of the month on display. Exists only while the panel or its
/// settings do, and never asks for anything on its own.
final class Agenda: ObservableObject {
    static let reason = "BetterDock reads your calendars to list a day’s events. They stay on this Mac."
    static let refusal = "BetterDock isn’t allowed to see your calendars."
    /// Replaced by tests, so that none of them ever touches the user's calendars.
    static var makeBook: () -> EventBook = { MacCalendars() }

    @Published private(set) var access: CalendarAccess
    @Published private(set) var days: [Date: [CalendarEvent]] = [:]

    private let book: EventBook
    private let queue = DispatchQueue(label: "betterdock.agenda", qos: .userInitiated)
    private var shown: (days: [Date], calendar: Calendar)?

    init(book: EventBook = Agenda.makeBook()) {
        self.book = book
        access = book.access
        book.changed = { [weak self] in self?.load() }
    }

    func show(_ days: [Date], calendar: Calendar) {
        shown = (days, calendar)
        load()
    }

    /// Behind a button that stands next to the reason.
    func allow() { book.ask { [weak self] in self?.load() } }

    private func load() {
        access = book.access
        guard access == .allowed, let shown, let first = shown.days.first, let last = shown.days.last,
              let end = shown.calendar.date(byAdding: .day, value: 1, to: last) else { return days = [:] }
        queue.async { [weak self, book] in
            let days = CalendarEvent.byDay(book.events(from: first, to: end), days: shown.days, calendar: shown.calendar)
            DispatchQueue.main.async {
                // The user may be a month further by now.
                if let self, self.shown?.days == shown.days, self.days != days { self.days = days }
            }
        }
    }
}

private final class MacCalendars: EventBook {
    var changed: () -> Void = {}
    private lazy var store = EKEventStore()
    private var token: NSObjectProtocol?

    init() {
        token = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in self?.changed() }
    }
    deinit { token.map(NotificationCenter.default.removeObserver) }

    var access: CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .allowed
        case .notDetermined: .unasked
        default: .refused
        }
    }

    func ask(_ done: @escaping () -> Void) {
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async {
                // A store from before the answer stays empty.
                self?.store = EKEventStore()
                done()
            }
        }
    }

    func events(from start: Date, to end: Date) -> [CalendarEvent] {
        store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .filter { $0.status != .canceled }
            .enumerated().map { index, event in
                // Every repetition of an event has the same identifier.
                CalendarEvent(id: "\(event.eventIdentifier ?? "")#\(index)", title: event.title ?? "", start: event.startDate, end: event.endDate,
                              isAllDay: event.isAllDay, color: Color(nsColor: event.calendar?.color ?? .secondaryLabelColor))
            }
    }
}
