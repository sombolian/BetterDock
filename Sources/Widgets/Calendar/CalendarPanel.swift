import AppKit
import SwiftUI

struct CalendarPanel: View {
    @ObservedObject private var day = DayTicker.shared
    @StateObject private var agenda = Agenda()
    @Environment(\.closePanel) private var close
    /// Months away from this one.
    @State private var offset = 0
    /// nil is today, also after midnight.
    @State private var picked: Date?
    private let calendar = Calendar.autoupdatingCurrent
    private let cell: CGFloat = 36

    private var month: Date { calendar.date(byAdding: .month, value: offset, to: day.today) ?? day.today }
    private var selected: Date { calendar.startOfDay(for: picked ?? day.today) }

    var body: some View {
        let grid = MonthGrid(month: month, calendar: calendar)
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack(spacing: 2) {
                    Text(month.formatted(.dateTime.month(.wide).year())).font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Group {
                        if offset != 0 || picked != nil { Button("Today") { offset = 0; picked = nil } }
                        Button { offset -= 1 } label: { Image(systemName: "chevron.left").frame(width: 22, height: 22) }
                            .keyboardShortcut(.leftArrow, modifiers: []).accessibilityLabel("Previous month")
                        Button { offset += 1 } label: { Image(systemName: "chevron.right").frame(width: 22, height: 22) }
                            .keyboardShortcut(.rightArrow, modifiers: []).accessibilityLabel("Next month")
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.leading, 4).padding(.trailing, 2)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell), spacing: 0), count: 7), spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        Text(grid.weekdays[column]).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).frame(height: 22)
                    }
                    ForEach(grid.days, id: \.date) { square($0) }
                }
            }
            .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 8)
            Divider().opacity(0.7).padding(.horizontal, 18)
            events
            PanelLink("Open Calendar", app: "com.apple.iCal")
        }
        .frame(width: cell * 7 + 28)
        .watches(day)
        .task(id: grid) { agenda.show(grid.days.map(\.date), calendar: calendar) }
    }

    @ViewBuilder private var events: some View {
        switch agenda.access {
        case .unasked: PanelNotice(Agenda.reason, button: "Show Events…") { agenda.allow() }
        case .refused: PanelNotice(Agenda.refusal, button: "Open Settings…") { close(); NSWorkspace.shared.open(.privacy("Calendars")) }
        case .allowed:
            if let events = agenda.days[selected] {
                ScrollView {
                    VStack(spacing: 0) { ForEach(events) { EventRow(event: $0, day: selected, calendar: calendar) } }.padding(.vertical, 8)
                }
                .scrollIndicators(.automatic).scrollBounceBehavior(.basedOnSize)
                .frame(height: min(4.5, CGFloat(events.count)) * EventRow.height + 16)
            } else { PanelNotice("No events") }
        }
    }

    @ViewBuilder private func square(_ date: MonthGrid.Day) -> some View {
        let isToday = calendar.isDate(date.date, inSameDayAs: day.today), isAllowed = agenda.access == .allowed
        let start = calendar.startOfDay(for: date.date), isSelected = isAllowed && start == selected
        let events = agenda.days[start] ?? []
        let face = Text("\(date.number)").font(.system(size: 13, weight: isToday ? .semibold : .regular)).monospacedDigit()
            .foregroundStyle(isToday ? AnyShapeStyle(.white) : date.isInMonth ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
            .frame(width: cell, height: 32)
            .background {
                if isToday { Circle().fill(Paint.red).frame(width: 27, height: 27) }
                else if isSelected { Circle().fill(Color.primary.opacity(0.14)).frame(width: 27, height: 27) }
            }
            .overlay(alignment: .bottom) {
                if !events.isEmpty { Circle().fill(date.isInMonth ? .secondary : .quaternary).frame(width: 4, height: 4).offset(y: isToday || isSelected ? 2 : -2) }
            }
            .contentShape(Rectangle())
        let label = date.date.formatted(date: .complete, time: .omitted) + (events.isEmpty ? "" : ", \(events.count) events")
        if isAllowed {
            Button { picked = isToday ? nil : start } label: { face }.buttonStyle(.plain).accessibilityLabel(label)
        } else { face.accessibilityLabel(label) }
    }
}

private struct EventRow: View {
    static let height: CGFloat = 30
    var event: CalendarEvent
    var day: Date
    var calendar: Calendar

    var body: some View {
        HStack(spacing: 8) {
            Capsule().fill(event.color).frame(width: 3, height: 16)
            Text(event.title).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 8)
            Text(event.time(on: day, calendar: calendar)).foregroundStyle(.secondary).monospacedDigit().layoutPriority(1)
        }
        .font(.system(size: 13)).padding(.horizontal, 20).frame(height: Self.height)
        .accessibilityElement(children: .combine)
    }
}
