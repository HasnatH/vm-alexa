import AppKit
import SwiftUI

struct WindowOpenReader: NSViewRepresentable {
    var onOpen: () -> Void

    func makeNSView(context: Context) -> OpenDetectingView {
        let view = OpenDetectingView()
        view.onOpen = onOpen
        return view
    }

    func updateNSView(_ nsView: OpenDetectingView, context: Context) {
        nsView.onOpen = onOpen
    }
}

final class OpenDetectingView: NSView {
    var onOpen: () -> Void = {}
    private var observers: [NSObjectProtocol] = []
    private var wasOpen = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        guard let window else { return }
        let names: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didResignKeyNotification,
            NSWindow.didChangeOcclusionStateNotification
        ]
        for name in names {
            observers.append(
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    self?.consider()
                }
            )
        }
        consider()
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    private func consider() {
        guard let window else { return }
        let open = window.occlusionState.contains(.visible)
        if open && !wasOpen {
            onOpen()
        }
        wasOpen = open
    }
}
