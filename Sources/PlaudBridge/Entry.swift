import AppKit

@main
struct Entry {
    static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        report("\(getpid())", to: "PLAUD_BRIDGE_PID_FILE")
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled], reason: "Talking to the recorder")
        Task {
            let code = await Commands().run(Array(CommandLine.arguments.dropFirst()))
            ProcessInfo.processInfo.endActivity(activity)
            report("\(code)", to: "PLAUD_BRIDGE_EXIT_FILE")
            exit(code)
        }
        application.run()
    }

    private static func report(_ text: String, to variable: String) {
        guard let path = ProcessInfo.processInfo.environment[variable] else { return }
        try? Data("\(text)\n".utf8).write(to: URL(filePath: path))
    }
}
