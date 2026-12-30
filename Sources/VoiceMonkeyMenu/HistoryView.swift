import SwiftUI
import VoiceMonkeyCore

struct HistoryView: View {
    @ObservedObject var model: MenuModel
    @ObservedObject var presentation: AppPresentation
    @State private var filter: String = "all"
    @State private var range = HistoryDateRange()
    @State private var showingCalendar = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScreenHeader(title: "History")
            HStack(spacing: 8) {
                DockChip(title: "All", selected: filter == "all") {
                    filter = "all"
                    model.setHistoryRoutineFilter(nil)
                }
                DockDropdown(
                    title: "Routine",
                    selection: $filter,
                    options: routineOptions
                ) {
                    Text(routineTitle)
                        .font(AppFonts.ui(.sidebar, weight: .medium, choice: presentation.fontSizeChoice))
                        .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                }
                .frame(minWidth: 180, maxWidth: 240)
                .onChange(of: filter) { _, value in
                    model.setHistoryRoutineFilter(value == "all" ? nil : value)
                }
                datesButton
                if range.isActive {
                    DockGhostButton(title: "Clear dates") {
                        clearDates()
                    }
                }
                if filter != "all" || range.isActive {
                    DockGhostButton(title: "Clear filters") {
                        filter = "all"
                        clearDates()
                        model.clearHistoryFilters()
                    }
                }
            }
            if model.historyRows.isEmpty {
                Text(emptyMessage)
                    .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                Spacer()
            } else {
                ScrollView {
                    DockTable {
                        historyHeader
                        ForEach(model.historyRows) { row in
                            HistoryLine(
                                row: row,
                                displayName: RoutinePreferences.displayName(
                                    routineId: row.routineId,
                                    storedName: row.routineName,
                                    routines: model.managedRoutines
                                ),
                                fontSize: presentation.fontSizeChoice
                            )
                        }
                    }
                }
            }
        }
        .padding(DockMetrics.mainPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.color("Background", scheme: scheme))
        .onAppear {
            filter = model.historyRoutineId ?? "all"
            if let from = model.historyFrom {
                let sameDay = model.historyTo.map { Calendar.current.isDate($0, inSameDayAs: from) } ?? true
                range = HistoryDateRange(start: from, end: sameDay ? nil : model.historyTo)
            }
        }
    }

    private var datesButton: some View {
        Button {
            showingCalendar.toggle()
        } label: {
            HStack(spacing: 8) {
                PhosphorIcon(name: .calendarBlank, size: 16, color: Theme.color("Text Secondary", scheme: scheme))
                Text(range.isActive ? range.datesLabel() : "Dates")
                    .font(AppFonts.ui(.sidebar, weight: .medium, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                    .lineLimit(1)
                PhosphorIcon(name: .caretDown, size: 16, color: Theme.color("Text Secondary", scheme: scheme))
            }
            .padding(.horizontal, 12)
            .frame(minHeight: DockMetrics.fieldHeight)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(range.isActive ? Theme.color("Surface Selected", scheme: scheme) : Theme.color("Surface", scheme: scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(range.isActive ? Theme.color("Primary Action", scheme: scheme) : Theme.color("Border", scheme: scheme), lineWidth: 1)
            )
            .dockHitTarget()
        }
        .buttonStyle(.plain)
        .dockPointer()
        .accessibilityLabel("Dates")
        .popover(isPresented: $showingCalendar, arrowEdge: .bottom) {
            HistoryCalendarView(range: $range, onChange: applyDates)
                .background(Theme.color("Surface", scheme: scheme))
        }
    }

    private var historyHeader: some View {
        HStack(spacing: 16) {
            Text("Routine").frame(maxWidth: .infinity, alignment: .leading)
            Text("When").frame(width: 220, alignment: .leading)
            Text("Result").frame(width: 160, alignment: .leading)
        }
        .font(AppFonts.ui(.caption, weight: .medium, choice: presentation.fontSizeChoice))
        .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
        .padding(.horizontal, 16)
        .frame(minHeight: 40)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.color("Border", scheme: scheme))
                .frame(height: 1)
        }
    }

    private var routineOptions: [(String, String)] {
        [("all", "Routine")] + model.managedRoutines.map { routine in
            (routine.id, RoutinePreferences.displayName(
                routineId: routine.id,
                storedName: routine.voiceMonkeyName,
                routines: model.managedRoutines
            ))
        }
    }

    private var routineTitle: String {
        if filter == "all" { return "Routine" }
        return routineOptions.first(where: { $0.0 == filter })?.1 ?? "Routine"
    }

    private var emptyMessage: String {
        if filter != "all" || range.isActive { return "No runs match these filters" }
        return "No recent runs"
    }

    private func applyDates() {
        model.setHistoryDateFilter(from: range.from, to: range.to)
    }

    private func clearDates() {
        range.clear()
        showingCalendar = false
        model.setHistoryDateFilter(from: nil, to: nil)
    }
}

struct HistoryLine: View {
    var row: HistoryRow
    var displayName: String
    var fontSize: FontSizeChoice = .regular
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Text(displayName)
                .font(AppFonts.ui(.brand, weight: .semibold, choice: fontSize))
                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(TriggerTimeFormat.stamp(row.at))
                    .font(AppFonts.numeric(.sidebar, choice: fontSize))
                if row.scheduled {
                    ScheduledRunIcon(size: 18)
                }
            }
            .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            .frame(width: 220, alignment: .leading)
            Text(row.result)
                .font(AppFonts.ui(.sidebar, choice: fontSize))
                .foregroundStyle(row.result == "Sent to Alexa" ? Theme.color("Success", scheme: scheme) : Theme.color("Error", scheme: scheme))
                .frame(width: 160, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.color("Border", scheme: scheme))
                .frame(height: 1)
        }
    }
}
