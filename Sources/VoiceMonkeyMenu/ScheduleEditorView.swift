import SwiftUI
import VoiceMonkeyCore

struct ScheduleEditorView: View {
    @ObservedObject var model: MenuModel
    var existing: ScheduleRecord?
    var onDone: (Bool) -> Void

    @State private var routineId = ""
    @State private var kind: ScheduleKind = .clock
    @State private var timeText = "07:30"
    @State private var repeats = false
    @State private var days: Set<String> = []
    @State private var error: String?
    @State private var isSaving = false
    @State private var schedulePlace: SchedulePlace?
    @State private var showingChange = false
    @State private var changeQuery = ""
    @State private var changeMatch: PlaceMatch?
    @State private var changeTimeZone = TimeZone.current.identifier
    @State private var sunTip = false
    @Environment(\.colorScheme) private var scheme

    private let allDays = ScheduleDays.editorOrder
    private let dayTitles = ["sun": "Sun", "mon": "Mon", "tue": "Tue", "wed": "Wed", "thu": "Thu", "fri": "Fri", "sat": "Sat"]

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(existing == nil ? "Add schedule" : "Edit schedule")
                    .font(AppFonts.ui(.homeHeader, weight: .bold))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Theme.color("Border", scheme: scheme)).frame(height: 1)
                    }

                VStack(alignment: .leading, spacing: 16) {
                    field("Routine") {
                        DockDropdown(
                            title: "Routine",
                            selection: $routineId,
                            options: model.managedRoutines.map { routine in
                                (routine.id, RoutinePreferences.displayName(
                                    routineId: routine.id,
                                    storedName: routine.voiceMonkeyName,
                                    routines: model.managedRoutines
                                ))
                            }
                        ) {
                            Text(routineTitle)
                                .font(AppFonts.ui(.body))
                                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                        }
                    }
                    field("When") {
                        ZStack(alignment: .top) {
                            DockSegment(
                                titles: ["Time", "Sunrise", "Sunset"],
                                selected: kindIndex,
                                disabled: sunEnabled ? [] : [1, 2]
                            ) { index in
                                kind = [.clock, .sunrise, .sunset][index]
                            }
                            .onHover { hovering in
                                sunTip = hovering && !sunEnabled
                            }
                            if sunTip && !sunEnabled {
                                Text("Set Location in Settings")
                                    .font(AppFonts.ui(.caption))
                                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .frame(maxWidth: 220, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(Color(hex: "#101820"))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
                                    )
                                    .offset(y: 44)
                                    .zIndex(2)
                            }
                        }
                    }
                    if kind == .clock {
                        field("Time") {
                            DockField {
                                TextField("07:30", text: $timeText)
                                    .textFieldStyle(.plain)
                                    .font(AppFonts.numeric(.rowTitle, weight: .medium))
                                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                                    .onChange(of: timeText) { previous, value in
                                        let formatted = ScheduleTime.formatInput(previous: previous, next: value)
                                        if formatted != value { timeText = formatted }
                                    }
                            }
                        }
                    } else if let schedulePlace {
                        field("Location") {
                            HStack(spacing: 12) {
                                Text(schedulePlace.displayLabel)
                                    .font(AppFonts.ui(.sidebar))
                                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                                Spacer()
                                DockGhostButton(title: "Change") {
                                    changeMatch = PlaceMatch(
                                        name: schedulePlace.placeName,
                                        latitude: schedulePlace.latitude,
                                        longitude: schedulePlace.longitude,
                                        timeZone: schedulePlace.timeZone,
                                        region: schedulePlace.region
                                    )
                                    changeTimeZone = schedulePlace.timeZone
                                    changeQuery = schedulePlace.placeName
                                    showingChange = true
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(minHeight: 40)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Theme.color("Surface", scheme: scheme))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
                            )
                        }
                    }
                    field("Repeat") {
                        DockSegment(titles: ["Once", "Repeats"], selected: repeats ? 1 : 0) { index in
                            repeats = index == 1
                        }
                    }
                    if repeats {
                        field("Days") {
                            HStack(spacing: 6) {
                                ForEach(allDays, id: \.self) { day in
                                    let on = days.contains(day)
                                    Button {
                                        if on { days.remove(day) } else { days.insert(day) }
                                    } label: {
                                        Text(dayTitles[day] ?? day)
                                            .font(AppFonts.ui(.caption, weight: .semibold))
                                            .foregroundStyle(on ? Theme.color("Text Primary", scheme: scheme) : Theme.color("Text Secondary", scheme: scheme))
                                            .frame(maxWidth: .infinity, minHeight: 34)
                                            .background(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .fill(on ? Theme.color("Surface Selected", scheme: scheme) : Theme.color("Surface", scheme: scheme))
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .stroke(on ? Theme.color("Primary Action", scheme: scheme) : Theme.color("Border", scheme: scheme), lineWidth: 1)
                                            )
                                            .dockHitTarget()
                                    }
                                    .buttonStyle(.plain)
                                    .dockPointer()
                                }
                            }
                            HStack(spacing: 8) {
                                shortcut("Weekdays") { days = Set(ScheduleDays.weekdays) }
                                shortcut("Weekends") { days = Set(ScheduleDays.weekends) }
                                shortcut("Every day") { days = Set(ScheduleDays.everyDay) }
                            }
                            .padding(.top, 8)
                        }
                    }
                    if let error {
                        Text(error)
                            .font(AppFonts.ui(.caption))
                            .foregroundStyle(Theme.color("Error", scheme: scheme))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 8)

                HStack(spacing: 8) {
                    Spacer()
                    DockGhostButton(title: "Cancel") { onDone(false) }
                    DockPrimaryButton(title: "Save") {
                        guard !isSaving else { return }
                        isSaving = true
                        Task {
                            await save()
                            isSaving = false
                        }
                    }
                    .disabled(isSaving)
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 18)
                .overlay(alignment: .top) {
                    Rectangle().fill(Theme.color("Border", scheme: scheme)).frame(height: 1)
                }
            }
            if showingChange {
                Color.black.opacity(0.45)
                    .onTapGesture { showingChange = false }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Schedule location")
                        .font(AppFonts.ui(.rowTitle, weight: .semibold))
                        .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                    PlacePickerView(
                        query: $changeQuery,
                        match: $changeMatch,
                        timeZone: $changeTimeZone,
                        confirmTitle: "Use location",
                        floatingMatches: true,
                        onConfirm: applyChange,
                        onCancel: { showingChange = false }
                    )
                }
                .padding(14)
                .frame(width: 400)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.color("Sidebar", scheme: scheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
            }
        }
        .frame(width: 480)
        .background(Theme.color("Sidebar", scheme: scheme))
        .dockTipHost()
        .onAppear(perform: restore)
        .onChange(of: repeats) { _, isRepeating in
            if !isRepeating { days = [] }
        }
        .onChange(of: kind) { _, newKind in
            if newKind != .clock, schedulePlace == nil {
                schedulePlace = existing.flatMap(SunSchedulePlace.forEdit) ?? SunSchedulePlace.forNew(settings: LocationSettings())
            }
        }
    }

    private var kindIndex: Int {
        switch kind {
        case .clock: return 0
        case .sunrise: return 1
        case .sunset: return 2
        }
    }

    private var sunEnabled: Bool {
        if SunSchedulePlace.canChooseSun(settings: LocationSettings()) { return true }
        if let existing, existing.kind != .clock { return true }
        return false
    }

    private var routineTitle: String {
        if let routine = model.managedRoutines.first(where: { $0.id == routineId }) {
            return RoutinePreferences.displayName(
                routineId: routine.id,
                storedName: routine.voiceMonkeyName,
                routines: model.managedRoutines
            )
        }
        return "Choose a routine"
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            DockLabel(text: title)
            content()
        }
    }

    private func shortcut(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(AppFonts.ui(.caption, weight: .semibold))
                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
                )
                .dockHitTarget()
        }
        .buttonStyle(.plain)
        .dockPointer()
    }

    private func restore() {
        routineId = existing?.routineId ?? model.managedRoutines.first?.id ?? ""
        kind = existing?.kind ?? .clock
        timeText = existing?.time ?? "07:30"
        if let existing, existing.kind != .clock {
            schedulePlace = SunSchedulePlace.forEdit(existing)
        } else {
            schedulePlace = SunSchedulePlace.forNew(settings: LocationSettings())
        }
        let existingDays = existing?.days ?? []
        repeats = !existingDays.isEmpty
        days = Set(existingDays)
    }

    private func applyChange() {
        guard let changeMatch else { return }
        var place = SunSchedulePlace.changed(changeMatch)
        place.timeZone = changeTimeZone
        schedulePlace = place
        showingChange = false
    }

    private func save() async {
        guard let routine = model.managedRoutines.first(where: { $0.id == routineId }) else {
            error = "Choose a routine"
            return
        }
        if let message = ScheduleEditorValidation.message(
            repeats: repeats,
            days: Array(days),
            kind: kind,
            place: schedulePlace?.placeName,
            latitude: schedulePlace?.latitude,
            longitude: schedulePlace?.longitude
        ) {
            error = message
            return
        }
        let routineName = RoutinePreferences.displayName(
            routineId: routine.id,
            storedName: routine.voiceMonkeyName,
            routines: model.managedRoutines
        )
        let savedDays = repeats ? allDays.filter { days.contains($0) } : []
        let draft: ScheduleDraft
        if kind == .clock {
            guard ScheduleTime.isValid(timeText) else {
                error = "Enter a 24-hour time as HH:mm"
                return
            }
            draft = ScheduleDraft(
                routineId: routine.id,
                routineName: routineName,
                time: timeText,
                days: savedDays,
                timeZone: existing?.kind == .clock ? (existing?.timeZone ?? TimeZone.current.identifier) : TimeZone.current.identifier,
                enabled: existing?.enabled ?? true,
                kind: .clock
            )
        } else {
            guard let schedulePlace else {
                error = "Could not find that place"
                return
            }
            draft = ScheduleDraft(
                routineId: routine.id,
                routineName: routineName,
                time: existing?.time ?? "00:00",
                days: savedDays,
                timeZone: schedulePlace.timeZone,
                enabled: existing?.enabled ?? true,
                kind: kind,
                placeName: schedulePlace.placeName,
                latitude: schedulePlace.latitude,
                longitude: schedulePlace.longitude
            )
        }
        let failure: String?
        if let existing {
            failure = await model.updateSchedule(id: existing.id, draft: draft)
        } else {
            failure = await model.createSchedule(draft)
        }
        if let failure {
            error = failure
        } else {
            error = nil
            onDone(true)
        }
    }
}
