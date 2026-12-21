import SwiftUI

/// A small, nonmodal panel displayed only after an outage persists.
@MainActor
final class ConnectionGuideWindow {
    private var panel: NSPanel?

    func show(controller: Controller) {
        let view = ConnectionHelp(controller: controller) { [weak self] in self?.hide() }
            .padding(8)
            .frame(width: 382)
        let hosting = NSHostingController(rootView: view)
        let window = NSPanel(contentRect: .zero,
                             styleMask: [.titled, .closable, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.title = T("TimeBox connection")
        window.isReleasedWhenClosed = false
        window.contentViewController = hosting
        window.setContentSize(hosting.view.fittingSize)
        window.hidesOnDeactivate = false
        window.center()
        panel = window
        window.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}
