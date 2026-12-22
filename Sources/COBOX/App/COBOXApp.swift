import AppKit

@main
struct COBOXApp {
    @MainActor
    static func main() {
        if CommandLine.arguments.dropFirst().first == "task" {
            do {
                let args = Array(CommandLine.arguments.dropFirst(2))
                let id = try TaskReporter().run(args, now: Date())
                if args.first == "start" { print(id) }
                return
            } catch {
                FileHandle.standardError.write(Data((TaskReporter.usage + "\n").utf8))
                exit(2)
            }
        }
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
