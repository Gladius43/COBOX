import AppKit
import Combine
import OSLog
import SwiftUI

/// Owns the menu bar button, and presents the same SwiftUI panel on click.
/// AppKit's status item is updated directly instead of depending on SwiftUI's
/// menu bar extra label observing changes to an application delegate.
@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private weak var controller: Controller?
    private var observation: AnyCancellable?
    private var lastState: TimeBoxConnectionState?
    private var lastTitle: String?
    private let logger = Logger(subsystem: "local.cobox.timebox", category: "status")

    init(controller: Controller) {
        self.controller = controller
        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover)
            button.imagePosition = .imageLeft
            button.imageHugsTitle = true
            button.imageScaling = .scaleNone
        }
        popover.behavior = .transient
        popover.delegate = self

        // @Published emits before its setter has finished. Schedule all reads
        // on the main queue so the button sees the settled state.
        observation = controller.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.update() }

        update()
    }

    private func update() {
        guard let controller, let button = statusItem.button else { return }
        let state = TimeBoxConnectionState(connected: controller.connected,
                                           connecting: controller.isConnecting,
                                           paused: controller.paused)
        let title = controller.menuBatteryLabel
        guard state != lastState || title != lastTitle else { return }

        if state != lastState {
            button.image = TimeBoxMenuIcon.image(for: state)
        }
        if title != lastTitle {
            button.imagePosition = title.isEmpty ? .imageOnly : .imageLeft
            button.attributedTitle = NSAttributedString(
                string: title,
                attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize,
                                                                     weight: .regular)]
            )
        }
        let batteryDescription = title.isEmpty ? state.title :
            state.title + ". " + T("TimeBox battery remaining") + " " + title
        button.toolTip = batteryDescription
        button.setAccessibilityLabel(batteryDescription)
        lastState = state
        lastTitle = title

        let labelMatches = button.attributedTitle.string == title
        logger.notice("status item updated state=\(String(describing: state), privacy: .public) batteryVisible=\(!title.isEmpty, privacy: .public) labelMatches=\(labelMatches, privacy: .public)")
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let controller, let button = statusItem.button else { return }

        let content = StatusPopoverContent(controller: controller) { [weak self] size in
            // The preference arrives during a SwiftUI layout pass. Defer the
            // popover resize until that pass completes.
            DispatchQueue.main.async { self?.resizePopover(to: size) }
        }
        let hosting = NSHostingController(rootView: content)
        hosting.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
        popover.contentViewController = hosting
        popover.contentSize = hosting.sizeThatFits(in: NSSize(width: 372, height: 1600))
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        hosting.view.window?.makeKey()
    }

    private func resizePopover(to size: NSSize) {
        guard popover.isShown, size.width > 0, size.height > 0,
              size.width.isFinite, size.height.isFinite else { return }
        let rounded = NSSize(width: ceil(size.width), height: ceil(size.height))
        guard rounded != popover.contentSize else { return }
        popover.contentSize = rounded
    }

    func popoverDidClose(_ notification: Notification) {
        // Release the hosting controller so it does not keep the app
        // controller alive through the panel.
        popover.contentViewController = nil
    }
}

private struct StatusPopoverContent: View {
    let controller: Controller
    let sizeChanged: (CGSize) -> Void

    var body: some View {
        Panel(controller: controller)
            .fixedSize(horizontal: false, vertical: true)
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(key: StatusPopoverSizeKey.self,
                                           value: geometry.size)
                }
            }
            .onPreferenceChange(StatusPopoverSizeKey.self, perform: sizeChanged)
    }
}

private struct StatusPopoverSizeKey: PreferenceKey {
    static let defaultValue = CGSize.zero

    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}
