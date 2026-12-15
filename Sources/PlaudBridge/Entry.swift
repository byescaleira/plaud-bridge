import AppKit

@main
struct Entry {
    static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled], reason: "Talking to the recorder")
        Task {
            let code = await Commands().run(Array(CommandLine.arguments.dropFirst()))
            ProcessInfo.processInfo.endActivity(activity)
            report(code)
            exit(code)
        }
        application.run()
    }

    private static func report(_ code: Int32) {
        guard let path = ProcessInfo.processInfo.environment["PLAUD_BRIDGE_EXIT_FILE"] else {
            return
        }
        try? Data("\(code)\n".utf8).write(to: URL(filePath: path))
    }
}
