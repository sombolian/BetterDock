import SwiftUI

/// What a click on the clock opens in Windows 11: the date, and a month to page through.
struct Windows11Calendar: View {
    @ObservedObject private var day = DayTicker.shared
    @State private var offset = 0
    @State private var isFolded = false
    @Environment(\.colorScheme) private var scheme
    private let calendar = Calendar.autoupdatingCurrent

    var body: some View {
        let fluent = Fluent(isDark: scheme == .dark), today = TaskbarNow.date(day.today), month = calendar.date(byAdding: .month, value: offset, to: today) ?? today
        VStack(spacing: 0) {
            HStack {
                Text(today.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.system(size: 14))
                Spacer()
                WinButton(name: isFolded ? "Show calendar" : "Hide calendar") { isFolded.toggle() } label: { isHovered, isPressed in
                    WinGlyph(kind: isFolded ? .chevronUp : .chevronDown, size: 12).frame(width: 24, height: 24)
                        .background { RoundedRectangle(cornerRadius: 4).fill(isPressed ? fluent.controlPressed : isHovered ? fluent.controlHover : fluent.control) }
                        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Fluent.rimStyle(isDark: scheme == .dark), lineWidth: 1) }
                }
            }
            .padding(.horizontal, 16).frame(height: 47)
            .background(Color.black.opacity(scheme == .dark ? 0.1 : 0))
            if !isFolded {
                fluent.divider.frame(height: 1)
                HStack(spacing: 0) {
                    WinButton(name: "This month") { offset = 0 } label: { isHovered, _ in
                        Text(month.formatted(.dateTime.month(.wide).year())).font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 6).frame(height: 32)
                            .background { RoundedRectangle(cornerRadius: 4).fill(isHovered ? fluent.subtleHover : .clear) }.padding(.leading, -6)
                    }
                    Spacer()
                    arrow("Previous month", isUp: true, fluent) { offset -= 1 }
                    arrow("Next month", isUp: false, fluent) { offset += 1 }
                }
                .padding(.leading, 16).padding(.trailing, 2).frame(height: 56)
                MonthPage(month: month, today: today, cell: CGSize(width: 47, height: 40), head: 32) { date, isToday, isInMonth in
                    Text("\(date.number)").font(.system(size: 12)).monospacedDigit()
                        .foregroundStyle(isToday ? (scheme == .dark ? Color.black : .white) : isInMonth ? fluent.text : fluent.textTertiary)
                        .frame(width: 45, height: 38)
                        .background { if isToday { Capsule().fill(Color(nsColor: WinAccent.fill(isDark: scheme == .dark))) } }
                }
                .padding(.bottom, 10)
            }
        }
        .foregroundStyle(fluent.text)
        .frame(width: 334)
        .modifier(AcrylicPanel(tint: AcrylicTint.flyout, radius: 8))
        // Folded, the date stays at the bottom: the window keeps its size.
        .frame(height: 386, alignment: .bottom)
        .watches(day)
    }

    private func arrow(_ name: String, isUp: Bool, _ fluent: Fluent, _ act: @escaping () -> Void) -> some View {
        WinButton(name: name, action: act) { isHovered, _ in
            WinTriangle(isUp: isUp).fill(fluent.textSecondary).frame(width: 8, height: 5).frame(width: 47, height: 32)
                .background { RoundedRectangle(cornerRadius: 4).fill(isHovered ? fluent.subtleHover : .clear).padding(.horizontal, 4) }
        }
    }
}

/// Windows 10's: the running time above, square days below.
struct Windows10Calendar: View {
    @ObservedObject private var ticker = SecondTicker.shared
    @State private var offset = 0
    @Environment(\.colorScheme) private var scheme
    private let calendar = Calendar.autoupdatingCurrent

    var body: some View {
        let isDark = scheme == .dark, ink = Color(white: isDark ? 1 : 0), accent = Color(nsColor: Windows10.accent(isDark: isDark))
        let now = TaskbarNow.date(ticker.now), month = calendar.date(byAdding: .month, value: offset, to: now) ?? now
        VStack(alignment: .leading, spacing: 0) {
            Text(now.formatted(date: .omitted, time: .standard)).font(.system(size: 44, weight: .light)).monospacedDigit().tracking(-1)
                .padding(.leading, 24).padding(.top, 14)
            WinButton(name: "Today") { offset = 0 } label: { isHovered, _ in
                Text(now.formatted(date: .complete, time: .omitted)).font(.system(size: 15)).foregroundStyle(accent.opacity(isHovered ? 0.7 : 1))
            }
            .padding(.leading, 24).padding(.top, 2).padding(.bottom, 18)
            ink.opacity(0.16).frame(height: 1)
            HStack(spacing: 0) {
                Text(month.formatted(.dateTime.month(.wide).year())).font(.system(size: 15))
                Spacer()
                arrow("Previous month", .chevronUp, ink) { offset -= 1 }
                arrow("Next month", .chevronDown, ink) { offset += 1 }
            }
            .padding(.leading, 24).padding(.trailing, 12).frame(height: 54)
            MonthPage(month: month, today: now, cell: CGSize(width: 48, height: 42), head: 34) { date, isToday, isInMonth in
                Text("\(date.number)").font(.system(size: 15)).monospacedDigit()
                    .foregroundStyle(isToday ? Color.white : ink.opacity(isInMonth ? 1 : 0.45))
                    .frame(width: 46, height: 40)
                    .background { if isToday { Color(nsColor: Windows10.accent(isDark: false)) } }
            }
            .padding(.horizontal, 12).padding(.bottom, 14)
        }
        .foregroundStyle(ink)
        .frame(width: 360)
        .modifier(AcrylicPanel(tint: AcrylicTint.tenMenu, radius: 0))
        .watches(ticker)
    }

    private func arrow(_ name: String, _ kind: WinGlyph.Kind, _ ink: Color, _ act: @escaping () -> Void) -> some View {
        WinButton(name: name, action: act) { isHovered, _ in
            WinGlyph(kind: kind, isSquare: true).foregroundStyle(ink.opacity(isHovered ? 1 : 0.7)).frame(width: 48, height: 40)
        }
    }
}

/// Weekdays and six weeks.
private struct MonthPage<Cell: View>: View {
    var month: Date
    var today: Date
    var cell: CGSize
    var head: CGFloat
    @ViewBuilder var day: (MonthGrid.Day, _ isToday: Bool, _ isInMonth: Bool) -> Cell
    private let calendar = Calendar.autoupdatingCurrent

    var body: some View {
        let grid = MonthGrid(month: month, calendar: calendar), names = calendar.shortWeekdaySymbols
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { column in
                    Text(names[(calendar.firstWeekday - 1 + column) % 7].prefix(2)).font(.system(size: 12, weight: .semibold)).frame(width: cell.width, height: head)
                }
            }
            ForEach(0..<6, id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(grid.days[week * 7..<week * 7 + 7], id: \.date) { item in
                        day(item, calendar.isDate(item.date, inSameDayAs: today), item.isInMonth).frame(width: cell.width, height: cell.height)
                            .accessibilityLabel(item.date.formatted(date: .complete, time: .omitted))
                    }
                }
            }
        }
    }
}

/// The time everything in the taskbar shows. Pictures have one of their own.
enum TaskbarNow {
    static func date(_ real: Date) -> Date {
        #if DEBUG
        if let sample = TaskbarSamples.now { return sample }
        #endif
        return real
    }
}
