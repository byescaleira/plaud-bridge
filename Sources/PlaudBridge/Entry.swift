import AppKit

enum LaunchMode: Equatable {
    case menuBar
    case command([String])

    init(arguments: [String], environment: [String: String], isTerminal: Bool) {
        let isScript = environment["PLAUD_BRIDGE_EXIT_FILE"] != nil
        self = arguments.isEmpty && !isScript && !isTerminal ? .menuBar : .command(arguments)
    }
}

@main
struct Entry {
    static func main() {
        let isTerminal = [STDIN_FILENO, STDOUT_FILENO, STDERR_FILENO].contains { isatty($0) == 1 }
        let mode = LaunchMode(
            arguments: Array(CommandLine.arguments.dropFirst()),
            environment: ProcessInfo.processInfo.environment, isTerminal: isTerminal)
        switch mode {
        case .menuBar: BridgeApp.start()
        case .command(let arguments): run(arguments)
        }
    }

    private static func run(_ arguments: [String]) {
        setvbuf(stdout, nil, _IOLBF, 0)
        report("\(getpid())", to: "PLAUD_BRIDGE_PID_FILE")
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled], reason: "Talking to the recorder")
        Task {
            let code = await Commands().run(arguments)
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
