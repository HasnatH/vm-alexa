import SwiftUI
import VoiceMonkeyCore

struct HistoryCalendarView: View {
    @Binding var range: HistoryDateRange
    var onChange: () -> Void
    @State private var month = Date()
    @State private var showingYearPicker = false
    @State private var pickerYear = Calendar.current.component(.year, from: Date())
    @Environment(\.colorScheme) private var scheme
    @AppStorage(FontSizeSettings.key) private var fontSizeRaw = FontSizeChoice.regular.rawValue

    private let calendar = Calendar.current

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                monthButton(name: .caretLeft, label: "Previous month") {
                    showingYearPicker = false
                    month = HistoryCalendarMonth.shift(month, by: -1, calendar: calendar)
                }
                Button {
                    pickerYear = HistoryCalendarMonth.year(of: month, calendar: calendar)
                    showingYearPicker.toggle()
                } label: {
                    Text(HistoryCalendarMonth.title(for: month, calendar: calendar))
                        .font(AppFonts.ui(.body, weight: .semibold, choice: fontChoice))
                        .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .dockHitTarget()
                }
                .buttonStyle(.plain)
                .dockPointer()
                .accessibilityLabel("Choose month and year")
                monthButton(name: .caretRight, label: "Next month", enabled: canGoForward) {
                    showingYearPicker = false
                    month = HistoryCalendarMonth.shift(month, by: 1, calendar: calendar)
                }
            }

            if showingYearPicker {
                yearPicker
            } else {
                weekdayHeader
                dayGrid
            }

            if range.isActive {
                VStack(alignment: .leading, spacing: 2) {
                    Text(range.countLabel(calendar: calendar))
                        .font(AppFonts.ui(.caption, weight: .semibold, choice: fontChoice))
                        .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                    Text(range.datesLabel(calendar: calendar))
                        .font(AppFonts.numeric(.caption, choice: fontChoice))
                        .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                }
            } else {
                Text("Pick a day, or a start and end date.")
                    .font(AppFonts.ui(.caption, choice: fontChoice))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            }
        }
        .padding(16)
        .frame(width: 308)
        .background(Theme.color("Surface", scheme: scheme))
        .onAppear {
            month = range.from ?? Date()
            pickerYear = HistoryCalendarMonth.year(of: month, calendar: calendar)
        }
    }

    private var fontChoice: FontSizeChoice {
        FontSizeChoice(rawValue: fontSizeRaw) ?? .regular
    }

    private var canGoForward: Bool {
        let current = calendar.date(from: calendar.dateComponents([.year, .month], from: Date())) ?? Date()
        let shown = calendar.date(from: calendar.dateComponents([.year, .month], from: month)) ?? month
        return shown < current
    }

    private var canGoForwardYear: Bool {
        pickerYear < HistoryCalendarMonth.year(of: Date(), calendar: calendar)
    }

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(Array(HistoryCalendarMonth.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(AppFonts.ui(.caption, weight: .medium, choice: fontChoice))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var dayGrid: some View {
        let cells = HistoryCalendarMonth.cells(for: month, today: Date(), calendar: calendar)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                dayCell(cell)
            }
        }
    }

    private var yearPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                monthButton(name: .caretLeft, label: "Previous year") {
                    pickerYear -= 1
                }
                Text("\(pickerYear)")
                    .font(AppFonts.numeric(.body, weight: .medium, choice: fontChoice))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                    .frame(maxWidth: .infinity)
                monthButton(name: .caretRight, label: "Next year", enabled: canGoForwardYear) {
                    pickerYear += 1
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(Array(HistoryCalendarMonth.monthSymbols.enumerated()), id: \.offset) { index, symbol in
                    monthChoice(symbol: symbol, monthNumber: index + 1)
                }
            }
        }
    }

    private func monthChoice(symbol: String, monthNumber: Int) -> some View {
        let enabled = HistoryCalendarMonth.canSelect(year: pickerYear, month: monthNumber, today: Date(), calendar: calendar)
        let selected = pickerYear == HistoryCalendarMonth.year(of: month, calendar: calendar)
            && monthNumber == HistoryCalendarMonth.monthNumber(of: month, calendar: calendar)
        return Button {
            guard enabled else { return }
            month = HistoryCalendarMonth.date(year: pickerYear, month: monthNumber, calendar: calendar)
            showingYearPicker = false
        } label: {
            Text(symbol)
                .font(AppFonts.ui(.sidebar, weight: selected ? .semibold : .medium, choice: fontChoice))
                .foregroundStyle(
                    selected
                        ? Theme.buttonLabel(kind: .primary, scheme: scheme)
                        : Theme.color(enabled ? "Text Primary" : "Disabled", scheme: scheme)
                )
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(selected ? Theme.color("Primary Action", scheme: scheme) : Theme.color("Surface Secondary", scheme: scheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(selected ? Theme.color("Primary Action", scheme: scheme) : Theme.color("Border", scheme: scheme), lineWidth: 1)
                )
                .dockHitTarget()
        }
        .buttonStyle(.plain)
        .allowsHitTesting(enabled)
        .dockPointer()
        .accessibilityLabel(symbol)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func monthButton(name: PhosphorName, label: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button {
            guard enabled else { return }
            action()
        } label: {
            PhosphorIcon(name: name, size: 16, color: Theme.color(enabled ? "Text Primary" : "Disabled", scheme: scheme))
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.color("Surface Secondary", scheme: scheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
                )
                .dockHitTarget()
        }
        .buttonStyle(.plain)
        .allowsHitTesting(enabled)
        .dockPointer()
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func dayCell(_ cell: HistoryCalendarCell) -> some View {
        if let date = cell.date, let day = cell.day {
            let endpoint = range.isEndpoint(date, calendar: calendar)
            let inRange = range.contains(date, calendar: calendar) && !endpoint
            Button {
                guard cell.selectable else { return }
                range.select(date, calendar: calendar)
                onChange()
            } label: {
                Text("\(day)")
                    .font(AppFonts.numeric(.sidebar, weight: endpoint ? .medium : .regular, choice: fontChoice))
                    .foregroundStyle(dayColor(endpoint: endpoint, selectable: cell.selectable))
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(dayFill(endpoint: endpoint, inRange: inRange))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(cell.isToday ? Theme.color("Primary Action", scheme: scheme) : Color.clear, lineWidth: 1)
                    )
                    .dockHitTarget()
            }
            .buttonStyle(.plain)
            .allowsHitTesting(cell.selectable)
            .dockPointer()
            .accessibilityLabel(accessibilityLabel(day: day, cell: cell, endpoint: endpoint, inRange: inRange))
        } else {
            Color.clear.frame(minHeight: 32)
        }
    }

    private func dayColor(endpoint: Bool, selectable: Bool) -> Color {
        if endpoint { return Theme.buttonLabel(kind: .primary, scheme: scheme) }
        if !selectable { return Theme.color("Disabled", scheme: scheme) }
        return Theme.color("Text Primary", scheme: scheme)
    }

    private func dayFill(endpoint: Bool, inRange: Bool) -> Color {
        if endpoint { return Theme.color("Primary Action", scheme: scheme) }
        if inRange { return Theme.color("Surface Selected", scheme: scheme) }
        return Color.clear
    }

    private func accessibilityLabel(day: Int, cell: HistoryCalendarCell, endpoint: Bool, inRange: Bool) -> String {
        var parts = ["\(day)"]
        if cell.isToday { parts.append("today") }
        if endpoint { parts.append("selected") }
        if inRange { parts.append("in range") }
        return parts.joined(separator: ", ")
    }
}
