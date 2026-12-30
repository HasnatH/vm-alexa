import SwiftUI
import VoiceMonkeyCore

struct HomeView: View {
    @ObservedObject var model: MenuModel
    @ObservedObject var presentation: AppPresentation
    @State private var now = Date()
    @State private var contentWidth: CGFloat = 1000
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScreenHeader(title: "Home", onRefresh: {
                Task { await model.refreshVisibleSurfaces() }
            }, refreshing: model.isChecking)
            banners
            if model.phase == .missingToken {
                emptyToken
                Spacer()
            } else {
                Group {
                    if contentWidth < 900 {
                        VStack(spacing: 16) {
                            nextRunCard
                            upcomingCard
                            routinesCard
                            recentCard
                        }
                    } else {
                        VStack(spacing: 16) {
                            HStack(alignment: .top, spacing: 16) {
                                nextRunCard
                                upcomingCard
                            }
                            HStack(alignment: .top, spacing: 16) {
                                routinesCard
                                recentCard
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(
                    GeometryReader { proxy in
                        Color.clear.preference(key: HomeWidthKey.self, value: proxy.size.width)
                    }
                )
                .onPreferenceChange(HomeWidthKey.self) { width in
                    if width > 0 { contentWidth = width }
                }
            }
        }
        .padding(DockMetrics.mainPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.color("Background", scheme: scheme))
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { date in
            now = date
        }
    }

    @ViewBuilder
    private var banners: some View {
        if case .failed(let message) = model.phase {
            Text(message)
                .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Error", scheme: scheme))
        } else if let banner = model.banner {
            Text(banner)
                .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Error", scheme: scheme))
        }
        if let scheduleBanner = model.scheduleBanner {
            Text(scheduleBanner)
                .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Error", scheme: scheme))
        }
    }

    private var emptyToken: some View {
        homeCard(title: "Next run", icon: .clock, open: nil, seeAll: nil) {
            Text("Add a token")
                .font(AppFonts.ui(.rowTitle, weight: .semibold, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
            DockPrimaryButton(title: "Add a token") {
                presentation.openSettings(.account)
            }
        }
    }

    private var nextRun: UpcomingRun? {
        model.upcoming.first(where: { $0.at > now }) ?? model.upcoming.first
    }

    private var nextRunCard: some View {
        homeCard(title: "Next run", icon: .clock, open: { presentation.section = .schedules }, seeAll: nil) {
            if let run = nextRun {
                let schedule = model.schedules.first(where: { $0.id == run.scheduleId })
                let calendar = scheduleCalendar(schedule)
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 12) {
                        nextRunFact(label: "Routine", value: routineDisplayName(id: run.routineId, storedName: run.routineName))
                        nextRunFact(
                            label: "Time",
                            value: clockTime(run.at, timeZone: schedule?.timeZone ?? TimeZone.current.identifier),
                            numeric: true,
                            accessory: schedule.flatMap { $0.kind == .clock ? nil : ($0.kind == .sunrise ? "Sunrise" : "Sunset") }
                        )
                        nextRunFact(label: "Date", value: TriggerTimeFormat.day(run.at, calendar: calendar), numeric: true)
                        if let schedule {
                            nextRunFact(label: "Repeat", value: ScheduleRepeatText.label(days: schedule.days, kind: schedule.kind))
                        }
                    }
                    Spacer(minLength: 12)
                    VStack(spacing: 4) {
                        Text(HomeCountdown.label(until: run.at, now: now))
                            .font(AppFonts.numeric(.screenTitle, weight: .medium, choice: presentation.fontSizeChoice))
                            .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                        Text("until this run")
                            .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                            .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Spacer(minLength: 12)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                Text("No upcoming runs")
                    .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            }
        }
    }

    private var upcomingCard: some View {
        let rows = fitting(model.upcoming, in: 4)
        return homeCard(
            title: "Upcoming",
            icon: .calendarBlank,
            open: { presentation.section = .schedules },
            seeAll: model.upcoming.count > rows.count ? { presentation.section = .schedules } : nil
        ) {
            if model.upcoming.isEmpty {
                Text("No upcoming runs")
                    .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            } else {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, run in
                    Button {
                        presentation.section = .schedules
                    } label: {
                        upcomingRow(run, first: index == 0)
                    }
                    .buttonStyle(.plain)
                    .dockPointer()
                }
            }
        }
    }

    private var routinesCard: some View {
        let rows = fitting(model.dockRows, in: 4)
        return homeCard(
            title: "Routines",
            icon: .list,
            open: { presentation.section = .routines },
            seeAll: model.dockRows.count > rows.count ? { presentation.section = .routines } : nil
        ) {
            if model.dockRows.isEmpty {
                Text(model.phase == .loading ? "Loading…" : "No routine triggers on this account")
                    .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            } else {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    HStack(alignment: .center, spacing: 12) {
                        Button {
                            presentation.section = .routines
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.name)
                                    .font(AppFonts.ui(.rowTitle, weight: .semibold, choice: presentation.fontSizeChoice))
                                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                                if let lastTriggered = row.lastTriggered {
                                    DockMetaLine {
                                        Text("Last triggered:")
                                            .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                                        Text(TriggerTimeFormat.stamp(lastTriggered))
                                            .font(AppFonts.numeric(.stamp, choice: presentation.fontSizeChoice))
                                        if row.lastTriggeredBySchedule {
                                            ScheduledRunIcon()
                                        }
                                    }
                                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                                }
                                if let label = statusLabel(row.status) {
                                    Text(label)
                                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                                        .foregroundStyle(statusColor(row.status))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .dockHitTarget()
                        }
                        .buttonStyle(.plain)
                        .dockPointer()
                        Spacer()
                        DockPrimaryButton(title: "Trigger", icon: .play) {
                            Task { await model.trigger(id: row.id) }
                        }
                        .disabled(row.status == .triggering)
                    }
                    .padding(.vertical, 10)
                    .overlay(alignment: .top) {
                        if index > 0 {
                            Rectangle()
                                .fill(Theme.color("Border", scheme: scheme))
                                .frame(height: 1)
                        }
                    }
                }
            }
        }
    }

    private var recentCard: some View {
        let rows = fitting(model.allHistoryRows, in: 4)
        return homeCard(
            title: "Recent",
            icon: .clockCounterClockwise,
            open: { presentation.section = .history },
            seeAll: model.allHistoryRows.count > rows.count ? { presentation.section = .history } : nil
        ) {
            if model.allHistoryRows.isEmpty {
                Text("No recent runs")
                    .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            } else {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    Button {
                        presentation.section = .history
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(routineDisplayName(id: row.routineId, storedName: row.routineName))
                                    .font(AppFonts.ui(.rowTitle, weight: .semibold, choice: presentation.fontSizeChoice))
                                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                                DockMetaLine {
                                    Text(TriggerTimeFormat.stamp(row.at))
                                        .font(AppFonts.numeric(.stamp, choice: presentation.fontSizeChoice))
                                    if row.scheduled {
                                        ScheduledRunIcon()
                                    }
                                }
                                .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                            }
                            Spacer()
                            Text(row.result)
                                .font(AppFonts.ui(.sidebar, choice: presentation.fontSizeChoice))
                                .foregroundStyle(row.result == "Sent to Alexa" ? Theme.color("Success", scheme: scheme) : Theme.color("Error", scheme: scheme))
                        }
                        .dockHitTarget()
                    }
                    .buttonStyle(.plain)
                    .dockPointer()
                    .padding(.vertical, 10)
                    .overlay(alignment: .top) {
                        if index > 0 {
                            Rectangle()
                                .fill(Theme.color("Border", scheme: scheme))
                                .frame(height: 1)
                        }
                    }
                }
            }
        }
    }

    private func upcomingRow(_ run: UpcomingRun, first: Bool) -> some View {
        let schedule = model.schedules.first(where: { $0.id == run.scheduleId })
        return VStack(alignment: .leading, spacing: 3) {
            Text(routineDisplayName(id: run.routineId, storedName: run.routineName))
                .font(AppFonts.ui(.rowTitle, weight: .semibold, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
            DockMetaLine {
                if let schedule, schedule.kind != .clock {
                    Text(schedule.kind == .sunrise ? "Sunrise" : "Sunset")
                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                        .foregroundStyle(Theme.color("Upcoming", scheme: scheme))
                    Text("·")
                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                }
                Text(TriggerTimeFormat.stamp(run.at))
                    .font(AppFonts.numeric(.stamp, choice: presentation.fontSizeChoice))
                if let schedule {
                    Text("·")
                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                    Text(ScheduleRepeatText.label(days: schedule.days, kind: schedule.kind))
                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                }
            }
            .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, first ? 0 : 10)
        .padding(.bottom, 10)
        .overlay(alignment: .top) {
            if !first {
                Rectangle()
                    .fill(Theme.color("Border", scheme: scheme))
                    .frame(height: 1)
            }
        }
        .dockHitTarget()
    }

    private func nextRunFact(label: String, value: String, numeric: Bool = false, accessory: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(label):")
                .font(AppFonts.ui(.caption, weight: .medium, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            DockMetaLine {
                Text(value)
                    .font(numeric
                          ? AppFonts.numeric(.rowTitle, weight: .medium, choice: presentation.fontSizeChoice)
                          : AppFonts.ui(.rowTitle, weight: .semibold, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                if let accessory {
                    Text("·")
                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                        .foregroundStyle(Theme.color("Upcoming", scheme: scheme))
                    Text(accessory)
                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                        .foregroundStyle(Theme.color("Upcoming", scheme: scheme))
                }
            }
        }
    }

    private func homeCard<Content: View>(
        title: String,
        icon: PhosphorName,
        open: (() -> Void)?,
        seeAll: (() -> Void)?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if let open {
                    Button(action: open) {
                        HStack(spacing: 8) {
                            PhosphorIcon(name: icon, size: 20, color: Theme.color("Text Primary", scheme: scheme))
                            Text(title)
                                .font(AppFonts.ui(.homeHeader, weight: .bold, choice: presentation.fontSizeChoice))
                                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                            Spacer(minLength: 0)
                        }
                        .dockHitTarget()
                    }
                    .buttonStyle(.plain)
                    .dockPointer()
                    .accessibilityLabel(title)
                } else {
                    PhosphorIcon(name: icon, size: 20, color: Theme.color("Text Primary", scheme: scheme))
                    Text(title)
                        .font(AppFonts.ui(.homeHeader, weight: .bold, choice: presentation.fontSizeChoice))
                        .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                    Spacer()
                }
                if let seeAll {
                    Button("See all", action: seeAll)
                        .buttonStyle(.plain)
                        .font(AppFonts.ui(.sidebar, weight: .semibold, choice: presentation.fontSizeChoice))
                        .foregroundStyle(Theme.color("Primary Action", scheme: scheme))
                        .dockHitTarget()
                        .dockPointer()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            Rectangle()
                .fill(Theme.color("Border", scheme: scheme))
                .frame(height: 1)
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.color("Surface", scheme: scheme))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
        )
    }

    private func fitting<T>(_ items: [T], in count: Int) -> [T] {
        Array(items.prefix(count))
    }

    private func routineDisplayName(id: String, storedName: String) -> String {
        RoutinePreferences.displayName(
            routineId: id,
            storedName: storedName,
            routines: model.managedRoutines
        )
    }

    private func scheduleCalendar(_ schedule: ScheduleRecord?) -> Calendar {
        var calendar = Calendar.current
        if let identifier = schedule?.timeZone, let timeZone = TimeZone(identifier: identifier) {
            calendar.timeZone = timeZone
        }
        return calendar
    }

    private func statusLabel(_ status: RoutineStatus) -> String? {
        switch status {
        case .idle: return nil
        case .triggering: return "Triggering…"
        case .success(let text), .failure(let text): return text
        }
    }

    private func statusColor(_ status: RoutineStatus) -> Color {
        switch status {
        case .success: return Theme.color("Success", scheme: scheme)
        case .failure: return Theme.color("Error", scheme: scheme)
        case .idle, .triggering: return Theme.color("Text Secondary", scheme: scheme)
        }
    }
}

private struct HomeWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

func clockTime(_ date: Date, timeZone identifier: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_GB")
    formatter.timeZone = TimeZone(identifier: identifier) ?? .current
    formatter.dateFormat = "HH:mm"
    return formatter.string(from: date)
}
