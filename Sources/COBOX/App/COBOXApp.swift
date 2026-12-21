import AppKit

@main
struct COBOXApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let controller = Controller()
        application.delegate = controller

        // NSApplication's delegate is weak. Keep the controller alive for
        // the entire event loop, including every status item subscription.
        withExtendedLifetime(controller) {
            application.run()
        }
    }
}
