import AppKit
import SwiftUI
import VoiceMonkeyCore

struct TokenSettingsView: View {
    @ObservedObject var model: MenuModel
    var onSaved: () -> Void

    @State private var draft = TokenDraft()
    @State private var tokenMessage: String?
    @State private var tokenIsError = false
    @State private var editingToken = false
    @State private var serverAddress = ""
    @State private var serverSecret = ""
    @State private var serverMessage: String?
    @State private var serverIsError = false
    @State private var editingServer = false
    @State private var showingServerSetup = false
    @State private var showingResetWarning = false
    @Environment(\.colorScheme) private var scheme

    private static let tokenPage = URL(string: "https://app.voicemonkey.io/tokens")!

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            tokenSection
            serverSection
            if case .failed(let message) = model.phase {
                SettingsStatusText(text: message, isError: true)
            } else if let banner = model.banner {
                SettingsStatusText(text: banner, isError: true)
            }
            if let scheduleBanner = model.scheduleBanner {
                SettingsStatusText(text: scheduleBanner, isError: true)
            }
        }
        .alert(ScheduleServerSetup.resetWarningTitle, isPresented: $showingResetWarning) {
            Button("Reset", role: .destructive, action: resetServer)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(ScheduleServerSetup.resetWarningMessage)
        }
        .onAppear {
            editingToken = !model.hasSavedToken
            editingServer = !model.scheduleServerConfigured
            serverAddress = model.scheduleServerAddress
            serverSecret = ""
            if tokenIsError { tokenMessage = nil }
            if serverIsError { serverMessage = nil }
        }
        .onDisappear {
            if tokenIsError { tokenMessage = nil }
            if serverIsError { serverMessage = nil }
        }
        .onChange(of: model.scheduleServerConfigured) { _, configured in
            guard configured, serverSecret.isEmpty else { return }
            editingServer = false
            serverAddress = model.scheduleServerAddress
        }
    }

    @ViewBuilder
    private var tokenSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Voice Monkey token")
                .font(AppFonts.ui(.caption, weight: .medium))
                .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            HStack(spacing: 0) {
                Text("Paste the API token from ")
                Button("app.voicemonkey.io/tokens") {
                    NSWorkspace.shared.open(Self.tokenPage)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.color("Secondary Action", scheme: scheme))
                .underline()
                .dockPointer()
                .accessibilityAddTraits(.isLink)
                Text(".")
            }
            .font(AppFonts.ui(.body))
            .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
            .fixedSize(horizontal: false, vertical: true)

            if editingToken {
                DockLabel(text: "API token")
                DockField {
                    SecureTokenField(draft: draft, onSaveClick: saveToken, onClearClick: clearToken)
                }
                HStack(spacing: 8) {
                    DockGhostButton(title: "Cancel") {
                        draft.text = ""
                        draft.field?.stringValue = ""
                        tokenMessage = nil
                        editingToken = !model.hasSavedToken
                    }
                    .disabled(!model.hasSavedToken)
                    Spacer()
                    if model.hasSavedToken {
                        DockGhostButton(title: "Clear token", action: clearToken)
                    }
                    DockPrimaryButton(title: "Save", action: saveToken)
                }
            } else {
                Text("A token is saved")
                    .font(AppFonts.ui(.body))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                HStack(spacing: 8) {
                    DockGhostButton(title: "Clear token", action: clearToken)
                    DockPrimaryButton(title: "Edit") {
                        draft.text = ""
                        tokenMessage = nil
                        editingToken = true
                    }
                    Spacer()
                }
            }

            if let tokenMessage {
                SettingsStatusText(text: tokenMessage, isError: tokenIsError)
            }
        }
    }

    @ViewBuilder
    private var serverSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Schedule server")
                .font(AppFonts.ui(.caption, weight: .medium))
                .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
            MarkdownLabel(
                markdown: "Use **Setup schedule server** to create the Worker, or paste the address and secret yourself.",
                role: .sidebar,
                color: Theme.color("Text Secondary", scheme: scheme)
            )
            DockPrimaryButton(title: "Setup schedule server", icon: .plus, iconWeight: .bold) {
                serverMessage = nil
                showingServerSetup = true
            }
            .sheet(isPresented: $showingServerSetup) {
                ScheduleServerSetupView(model: model) {
                    showingServerSetup = false
                    serverAddress = model.scheduleServerAddress
                    editingServer = !model.scheduleServerConfigured
                    serverMessage = nil
                    onSaved()
                }
            }

            if editingServer {
                DockLabel(text: "Schedule server address")
                DockField {
                    TextField("Schedule server address", text: $serverAddress)
                        .textFieldStyle(.plain)
                        .font(AppFonts.ui(.body))
                        .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                }
                DockLabel(text: "Schedule server secret")
                DockField {
                    SecureField("Schedule server secret", text: $serverSecret)
                        .textFieldStyle(.plain)
                        .font(AppFonts.ui(.body))
                }
                HStack(spacing: 8) {
                    DockGhostButton(title: "Cancel") {
                        serverAddress = model.scheduleServerAddress
                        serverSecret = ""
                        serverMessage = nil
                        editingServer = !model.scheduleServerConfigured
                    }
                    .disabled(!model.scheduleServerConfigured)
                    Spacer()
                    if model.canResetScheduleServer {
                        DockGhostButton(title: "Reset schedule server") {
                            showingResetWarning = true
                        }
                    }
                    DockPrimaryButton(title: "Save schedule server", action: saveServer)
                }
            } else {
                Text(model.scheduleServerAddress)
                    .font(AppFonts.ui(.body))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                Text("A secret is saved")
                    .font(AppFonts.ui(.body))
                    .foregroundStyle(Theme.color("Text Secondary", scheme: scheme))
                HStack(spacing: 8) {
                    if model.canResetScheduleServer {
                        DockGhostButton(title: "Reset schedule server") {
                            showingResetWarning = true
                        }
                    }
                    DockPrimaryButton(title: "Edit") {
                        serverAddress = model.scheduleServerAddress
                        serverSecret = ""
                        serverMessage = nil
                        editingServer = true
                    }
                    Spacer()
                }
            }

            if let serverMessage {
                SettingsStatusText(text: serverMessage, isError: serverIsError)
            }
        }
    }

    private func saveToken() {
        guard !draft.saveInFlight else { return }
        draft.saveInFlight = true
        if let message = model.saveToken(draft.current()) {
            draft.saveInFlight = false
            tokenIsError = true
            tokenMessage = message
        } else {
            draft.text = ""
            draft.field?.stringValue = ""
            draft.saveInFlight = false
            tokenIsError = false
            tokenMessage = "Token saved"
            editingToken = false
            onSaved()
        }
    }

    private func clearToken() {
        guard !draft.saveInFlight else { return }
        draft.saveInFlight = true
        if let message = model.clearToken() {
            draft.saveInFlight = false
            tokenIsError = true
            tokenMessage = message
        } else {
            draft.text = ""
            draft.field?.stringValue = ""
            draft.saveInFlight = false
            tokenIsError = false
            tokenMessage = "Token cleared"
            editingToken = true
            onSaved()
        }
    }

    private func saveServer() {
        if let failure = model.saveScheduleServer(address: serverAddress, secret: serverSecret) {
            serverIsError = true
            serverMessage = failure
        } else {
            serverSecret = ""
            serverIsError = false
            serverMessage = "Schedule server saved"
            editingServer = false
            Task { await model.refreshVisibleSurfaces() }
        }
    }

    private func resetServer() {
        if let failure = model.resetScheduleServer() {
            serverIsError = true
            serverMessage = failure
        } else {
            serverAddress = ""
            serverSecret = ""
            serverIsError = false
            serverMessage = "Schedule server reset"
            editingServer = true
            Task { await model.refreshVisibleSurfaces() }
        }
    }
}

private struct ScheduleServerSetupView: View {
    @ObservedObject var model: MenuModel
    var onClose: () -> Void
    @StateObject private var runner = ScheduleServerSetupRunner()
    @State private var secret = ""
    @State private var confirmation = ""
    @State private var submittedSecret = ""
    @State private var localError: String?
    @Environment(\.colorScheme) private var scheme

    private var setupLocked: Bool {
        runner.isRunning || runner.needsLogin
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Setup schedule server")
                .font(AppFonts.ui(.homeHeader, weight: .bold))
                .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
            HStack(alignment: .center, spacing: 8) {
                if runner.isRunning {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(runner.status)
                    .font(AppFonts.ui(.body))
                    .foregroundStyle(Theme.color("Text Primary", scheme: scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if runner.finishedURL == nil, let warning = overwriteWarning {
                Text(warning)
                    .font(AppFonts.ui(.body))
                    .foregroundStyle(Theme.color("Warning", scheme: scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if runner.finishedURL == nil {
                DockLabel(text: "Enter secret")
                DockField {
                    SecureField("Enter secret", text: $secret)
                        .textFieldStyle(.plain)
                        .font(AppFonts.ui(.body))
                        .disabled(setupLocked)
                }
                DockLabel(text: "Confirm secret")
                DockField {
                    SecureField("Confirm secret", text: $confirmation)
                        .textFieldStyle(.plain)
                        .font(AppFonts.ui(.body))
                        .disabled(setupLocked)
                }
            }

            if let localError {
                SettingsStatusText(text: localError, isError: true)
            } else if let errorMessage = runner.errorMessage, errorMessage != runner.status {
                SettingsStatusText(text: errorMessage, isError: true)
            }

            HStack(spacing: 8) {
                DockGhostButton(title: runner.finishedURL == nil ? "Cancel" : "Done") {
                    runner.cancel()
                    secret = ""
                    confirmation = ""
                    submittedSecret = ""
                    onClose()
                }
                .disabled(runner.isRunning)
                Spacer()
                if runner.needsLogin {
                    DockPrimaryButton(title: "Continue") {
                        startSetup()
                    }
                } else if runner.finishedURL == nil {
                    DockPrimaryButton(title: "Setup schedule server") {
                        startSetup()
                    }
                    .disabled(runner.isRunning)
                }
            }
        }
        .padding(20)
        .frame(width: 460)
        .background(Theme.color("Sidebar", scheme: scheme))
        .interactiveDismissDisabled(setupLocked)
        .onChange(of: runner.finishedURL) { _, url in
            guard let url else { return }
            let secretToSave = submittedSecret.isEmpty ? secret : submittedSecret
            if let failure = model.saveScheduleServer(address: url, secret: secretToSave) {
                localError = failure
            } else {
                secret = ""
                confirmation = ""
                submittedSecret = ""
                Task { await model.refreshVisibleSurfaces() }
            }
        }
    }

    private var overwriteWarning: String? {
        ScheduleServerSetup.overwriteWarning(
            configured: model.scheduleServerConfigured,
            address: model.scheduleServerAddress,
            hasSecret: model.hasSavedScheduleSecret
        )
    }

    private func startSetup() {
        localError = nil
        guard model.hasSavedToken else {
            localError = "Save a Voice Monkey token first"
            return
        }
        switch ScheduleServerSetup.confirmedSecret(secret: secret, confirmation: confirmation) {
        case .failure(let message):
            localError = message
        case .success(let confirmed):
            secret = confirmed
            confirmation = confirmed
            submittedSecret = confirmed
            if runner.needsLogin {
                runner.continueAfterLogin(secret: confirmed, token: model.savedVoiceMonkeyToken())
            } else {
                runner.start(secret: confirmed, token: model.savedVoiceMonkeyToken())
            }
        }
    }
}

private struct MarkdownLabel: View {
    var markdown: String
    var role: TypeRole
    var color: Color
    var weight: Font.Weight = .regular

    var body: some View {
        Text(styled)
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    private var styled: AttributedString {
        var text = (try? AttributedString(
            markdown: markdown,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(markdown)
        let size = TypeScale.size(role, choice: AppFonts.choice)
        for run in text.runs {
            let isCode = run.inlinePresentationIntent?.contains(.code) == true
            if isCode {
                text[run.range].font = .system(size: size, design: .monospaced)
            } else if run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
                text[run.range].font = AppFonts.ui(role, weight: .semibold)
            } else {
                text[run.range].font = AppFonts.ui(role, weight: weight)
            }
        }
        return text
    }
}

private final class TokenDraft {
    var text = ""
    var saveInFlight = false
    weak var field: NSTextField?

    func current() -> String {
        if let editor = field?.currentEditor() {
            return editor.string
        }
        if let field {
            return field.stringValue
        }
        return text
    }
}

private struct SecureTokenField: NSViewRepresentable {
    var draft: TokenDraft
    var onSaveClick: () -> Void
    var onClearClick: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(draft: draft, onSaveClick: onSaveClick, onClearClick: onClearClick)
    }

    func makeNSView(context: Context) -> NSSecureTextField {
        let field = NSSecureTextField()
        field.placeholderString = "API token"
        field.delegate = context.coordinator
        field.isEditable = true
        field.isSelectable = true
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = NSFont(name: "PlusJakartaSans-Regular", size: 14) ?? .systemFont(ofSize: 14)
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        context.coordinator.field = field
        draft.field = field
        return field
    }

    func updateNSView(_ field: NSSecureTextField, context: Context) {
        context.coordinator.draft = draft
        context.coordinator.onSaveClick = onSaveClick
        context.coordinator.onClearClick = onClearClick
        context.coordinator.field = field
        draft.field = field
        guard field.currentEditor() == nil else { return }
        if field.stringValue != draft.text {
            field.stringValue = draft.text
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSecureTextField, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 380, height: 22)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var draft: TokenDraft
        var onSaveClick: () -> Void
        var onClearClick: () -> Void
        weak var field: NSTextField?

        init(draft: TokenDraft, onSaveClick: @escaping () -> Void, onClearClick: @escaping () -> Void) {
            self.draft = draft
            self.onSaveClick = onSaveClick
            self.onClearClick = onClearClick
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            draft.text = field.currentEditor()?.string ?? field.stringValue
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            draft.text = field.stringValue
            if clickEnded(on: "Save", notification: notification, field: field) {
                let save = onSaveClick
                DispatchQueue.main.async(execute: save)
            } else if clickEnded(on: "Clear token", notification: notification, field: field) {
                let clear = onClearClick
                DispatchQueue.main.async(execute: clear)
            }
        }

        private func clickEnded(on title: String, notification: Notification, field: NSTextField) -> Bool {
            guard let movement = notification.userInfo?["NSTextMovement"] as? NSNumber,
                  movement.intValue == NSTextMovement.other.rawValue,
                  let window = field.window,
                  let event = window.currentEvent,
                  event.type == .leftMouseDown || event.type == .leftMouseUp,
                  let content = window.contentView else { return false }
            let point = content.convert(event.locationInWindow, from: nil)
            var view = content.hitTest(point)
            while let current = view {
                if let button = current as? NSButton {
                    return button.title == title
                }
                view = current.superview
            }
            return false
        }
    }
}
