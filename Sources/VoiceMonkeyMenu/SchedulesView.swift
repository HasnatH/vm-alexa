import SwiftUI
import VoiceMonkeyCore

struct SchedulesView: View {
    @ObservedObject var model: MenuModel
    @ObservedObject var presentation: AppPresentation
    @State private var message: String?
    @State private var pendingDelete: ScheduleRecord?
    @State private var pendingSkip: ScheduleRecord?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScreenHeader(title: "Schedules") {
                DockPrimaryButton(title: "Add Schedule", icon: .plus, iconWeight: .bold) {
                    presentation.openNewSchedule()
                }
            }
            if !model.scheduleServerConfigured {
                Text("Schedules need the schedule server.")
                    .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            }
            if let scheduleBanner = model.scheduleBanner {
                Text(scheduleBanner)
                    .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Error", scheme: scheme))
            }
            if let message = message ?? presentation.scheduleMessage {
                Text(message)
                    .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                    .foregroundStyle(message == "Schedule saved" ? Theme.color("Success", scheme: scheme) : Theme.color("Error", scheme: scheme))
            }
            if model.schedules.isEmpty {
                DockPrimaryButton(title: "Add Schedule", icon: .plus, iconWeight: .bold) {
                    presentation.openNewSchedule()
                }
                Spacer()
            } else {
                ScrollView {
                    DockTable {
                        scheduleHeader
                        ForEach(model.schedules) { schedule in
                            scheduleRow(schedule)
                        }
                    }
                }
            }
        }
        .padding(DockMetrics.mainPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.color("Background", scheme: scheme))
        .alert("Delete this schedule?", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )) {
            Button("Delete", role: .destructive) {
                guard let id = pendingDelete?.id else { return }
                Task { message = await model.deleteSchedule(id: id) }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        }
        .alert("Skip this run?", isPresented: Binding(
            get: { pendingSkip != nil },
            set: { if !$0 { pendingSkip = nil } }
        )) {
            Button("Skip") {
                guard let id = pendingSkip?.id else { return }
                Task { message = await model.skipNext(scheduleId: id) }
                pendingSkip = nil
            }
            Button("Cancel", role: .cancel) { pendingSkip = nil }
        }
    }

    private var scheduleHeader: some View {
        HStack(spacing: 16) {
            Text("Time").frame(width: 88, alignment: .leading)
            Text("Routine").frame(maxWidth: .infinity, alignment: .leading)
            Text("Repeat").frame(width: 168, alignment: .leading)
            Text("Next").frame(minWidth: 160, maxWidth: .infinity, alignment: .leading)
            Text("On").frame(width: 72, alignment: .center)
            Text("Actions").frame(width: 132, alignment: .trailing)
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

    private func scheduleRow(_ schedule: ScheduleRecord) -> some View {
        let next = schedule.enabled ? model.nextOccurrence(forSchedule: schedule.id) : nil
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(timeText(schedule, next: next))
                    .font(AppFonts.numeric(.time, weight: .medium, choice: presentation.fontSizeChoice))
                    .foregroundStyle(schedule.enabled ? Theme.color("Text Primary", scheme: scheme) : Theme.color("Text Secondary", scheme: scheme))
                if schedule.kind != .clock {
                    Text(schedule.kind == .sunrise ? "Sunrise" : "Sunset")
                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                        .foregroundStyle(Theme.color("Upcoming", scheme: scheme))
                }
            }
            .frame(width: 88, alignment: .leading)
            Text(routineLabel(schedule))
                .font(AppFonts.ui(.brand, weight: .semibold, choice: presentation.fontSizeChoice))
                .foregroundStyle(schedule.enabled ? Theme.color("Text Primary", scheme: scheme) : Theme.color("Text Secondary", scheme: scheme))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(ScheduleRepeatText.label(days: schedule.days, kind: schedule.kind))
                .font(AppFonts.ui(.sidebar, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                .lineLimit(2)
                .frame(width: 168, alignment: .leading)
            Text(next.map { TriggerTimeFormat.stamp($0) } ?? "—")
                .font(AppFonts.numeric(.sidebar, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                .lineLimit(1)
                .frame(minWidth: 160, maxWidth: .infinity, alignment: .leading)
            DockSwitch(isOn: schedule.enabled) {
                Task { message = await model.setScheduleEnabled(id: schedule.id, enabled: !schedule.enabled) }
            }
            .frame(width: 72)
            .dockPointer()
            HStack(spacing: 4) {
                DockIconButton(name: .pencilSimple, help: "Edit") { presentation.editingSchedule = schedule }
                    .dockPointer()
                DockIconButton(name: .skipForward, help: "Skip next") { pendingSkip = schedule }
                    .disabled(!schedule.enabled || next == nil)
                    .dockPointer()
                DockIconButton(name: .trash, help: "Delete", destructive: true) { pendingDelete = schedule }
                    .dockPointer()
            }
            .frame(width: 132, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 58)
        .opacity(schedule.enabled ? 1 : 0.62)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Theme.color("Border", scheme: scheme))
                .frame(height: 1)
        }
        .contentShape(Rectangle())
    }

    private func timeText(_ schedule: ScheduleRecord, next: Date?) -> String {
        if schedule.kind == .clock { return schedule.time }
        if let next, schedule.enabled {
            return clockTime(next, timeZone: schedule.timeZone)
        }
        return schedule.time
    }

    private func routineLabel(_ schedule: ScheduleRecord) -> String {
        RoutinePreferences.displayName(
            routineId: schedule.routineId,
            storedName: schedule.routineName,
            routines: model.managedRoutines
        )
    }
}
