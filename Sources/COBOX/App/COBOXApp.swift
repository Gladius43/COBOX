import SwiftUI

@main
struct COBOXApp: App {
    @NSApplicationDelegateAdaptor(Controller.self) var controller
    var body: some Scene {
        MenuBarExtra {
            Panel(controller: controller)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: controller.paused ? "pause.circle" :
                      (controller.connected ? "square.grid.3x3.fill" : "wifi.slash"))
                Text(controller.barLabel).monospacedDigit()
            }
            .accessibilityLabel(T("COBOX. Weekly Codex quota remaining") + " " + controller.barLabel)
        }
        .menuBarExtraStyle(.window)
    }
}
