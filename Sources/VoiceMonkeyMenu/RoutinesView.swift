import SwiftUI
import UniformTypeIdentifiers
import VoiceMonkeyCore

struct RoutinesView: View {
    @ObservedObject var model: MenuModel
    @ObservedObject var presentation: AppPresentation
    @State private var editing: ManagedRoutine?
    @State private var nicknameDraft = ""
    @State private var visibleDraft = true
    @State private var draggedId: String?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScreenHeader(title: "Routines", hint: "Drag to reorder")
            if model.managedRoutines.isEmpty {
                Text(model.phase == .missingToken ? "Add a token" : "No routine triggers on this account")
                    .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(model.managedRoutines) { routine in
                            routineRow(routine)
                                .onDrop(of: [UTType.text], delegate: RoutineDropDelegate(
                                    item: routine,
                                    items: model.managedRoutines,
                                    draggedId: $draggedId,
                                    move: move
                                ))
                        }
                    }
                }
            }
        }
        .padding(DockMetrics.mainPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.color("Background", scheme: scheme))
        .sheet(item: $editing) { routine in
            editSheet(routine)
        }
    }

    private func routineRow(_ routine: ManagedRoutine) -> some View {
        let row = model.dockRows.first(where: { $0.id == routine.id })
        return HStack(alignment: .center, spacing: 12) {
            PhosphorIcon(name: .dotsSixVertical, size: 18, color: Theme.color("Text Secondary", scheme: scheme))
                .frame(width: 22)
                .dockPointer(.openHand)
                .onDrag {
                    draggedId = routine.id
                    return NSItemProvider(object: routine.id as NSString)
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(displayName(routine))
                    .font(AppFonts.ui(.rowTitle, weight: .semibold, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                    .lineLimit(1)
                if !routine.nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(routine.voiceMonkeyName)
                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                        .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                        .lineLimit(1)
                }
                caption(routine, row: row)
                if let status = row?.status, let label = statusLabel(status) {
                    Text(label)
                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                        .foregroundStyle(statusColor(status))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            DockIconButton(
                name: routine.visibleInMenu ? .eye : .eyeSlash,
                help: routine.visibleInMenu ? "Shown in menu" : "Hidden from menu",
                size: 34
            ) {
                toggleVisible(routine.id)
            }
            .opacity(routine.visibleInMenu ? 1 : 0.72)
            .dockPointer()
            DockIconButton(name: .pencilSimple, help: "Edit", size: 34) {
                nicknameDraft = routine.nickname
                visibleDraft = routine.visibleInMenu
                editing = routine
            }
            .dockPointer()
            DockPrimaryButton(title: "Trigger", icon: .play) {
                Task { await model.trigger(id: routine.id) }
            }
            .disabled(row?.status == .triggering)
            .dockPointer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Theme.color("Surface", scheme: scheme))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.color("Border", scheme: scheme), lineWidth: 1)
        )
        .opacity(routine.visibleInMenu ? 1 : 0.72)
    }

    @ViewBuilder
    private func caption(_ routine: ManagedRoutine, row: RoutineRow?) -> some View {
        if !routine.visibleInMenu {
            Text("Hidden from menu · still triggerable here")
                .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
        } else {
            DockMetaLine {
                Text("Last triggered:")
                    .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                if let lastTriggered = row?.lastTriggered {
                    Text(TriggerTimeFormat.stamp(lastTriggered))
                        .font(AppFonts.numeric(.stamp, choice: presentation.fontSizeChoice))
                    if row?.lastTriggeredBySchedule == true {
                        ScheduledRunIcon()
                    }
                } else {
                    Text("—")
                        .font(AppFonts.numeric(.stamp, choice: presentation.fontSizeChoice))
                }
                if let next = row?.nextRun {
                    Text("· Next:")
                        .font(AppFonts.ui(.caption, choice: presentation.fontSizeChoice))
                    Text(TriggerTimeFormat.stamp(next))
                        .font(AppFonts.numeric(.stamp, choice: presentation.fontSizeChoice))
                }
            }
            .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
        }
    }

    private func editSheet(_ routine: ManagedRoutine) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Edit routine")
                .font(AppFonts.ui(.homeHeader, weight: .bold, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
            Text("Voice Monkey name: \(routine.voiceMonkeyName)")
                .font(AppFonts.ui(.sidebar, choice: presentation.fontSizeChoice))
                .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                .padding(.top, 4)
                .padding(.bottom, 16)
            DockLabel(text: "Nickname")
                .padding(.bottom, 6)
            DockField {
                TextField("Nickname", text: $nicknameDraft)
                    .textFieldStyle(.plain)
                    .font(AppFonts.ui(.body, choice: presentation.fontSizeChoice))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
            }
            .padding(.bottom, 14)
            DockToggleRow(title: "Show in menu", isOn: visibleDraft, fontSize: presentation.fontSizeChoice) {
                visibleDraft.toggle()
            }
            .padding(.bottom, 18)
            HStack(spacing: 8) {
                Spacer()
                DockGhostButton(title: "Cancel") { editing = nil }
                DockPrimaryButton(title: "Save") { saveEdit(routine.id) }
            }
        }
        .padding(20)
        .frame(width: 420)
        .background(Theme.color("Sidebar", scheme: scheme))
    }

    private func displayName(_ routine: ManagedRoutine) -> String {
        RoutinePreferences.displayName(
            voiceMonkeyName: routine.voiceMonkeyName,
            preference: RoutinePreference(
                id: routine.id,
                nickname: routine.nickname,
                visibleInMenu: routine.visibleInMenu,
                order: routine.order
            )
        )
    }

    private func saveEdit(_ id: String) {
        var routines = model.managedRoutines
        guard let index = routines.firstIndex(where: { $0.id == id }) else { return }
        routines[index].nickname = nicknameDraft
        routines[index].visibleInMenu = visibleDraft
        model.saveRoutinePreferences(routines)
        editing = nil
    }

    private func toggleVisible(_ id: String) {
        var routines = model.managedRoutines
        guard let index = routines.firstIndex(where: { $0.id == id }) else { return }
        routines[index].visibleInMenu.toggle()
        model.saveRoutinePreferences(routines)
    }

    private func move(from source: IndexSet, to destination: Int) {
        var routines = model.managedRoutines
        routines.move(fromOffsets: source, toOffset: destination)
        model.saveRoutinePreferences(routines)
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

private struct RoutineDropDelegate: DropDelegate {
    let item: ManagedRoutine
    let items: [ManagedRoutine]
    @Binding var draggedId: String?
    let move: (IndexSet, Int) -> Void

    func performDrop(info: DropInfo) -> Bool {
        draggedId = nil
        return true
    }

    func dropEntered(info: DropInfo) {
        guard let draggedId, draggedId != item.id,
              let from = items.firstIndex(where: { $0.id == draggedId }),
              let to = items.firstIndex(where: { $0.id == item.id }) else { return }
        move(IndexSet(integer: from), to > from ? to + 1 : to)
    }
}
