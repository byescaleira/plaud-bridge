import Foundation
import Observation
import ServiceManagement

protocol LoginService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginService {}

@Observable
final class LoginItem {
    private static let installedPath = "/Applications/plaud-bridge.app"
    private static let key = "registeredToOpenAtLogin"

    private let service: any LoginService
    private let defaults: UserDefaults

    let isAvailable: Bool
    private(set) var isEnabled = false
    private(set) var needsApproval = false

    init(
        service: any LoginService = SMAppService.mainApp, defaults: UserDefaults = .standard,
        path: String = Bundle.main.bundlePath
    ) {
        self.service = service
        self.defaults = defaults
        isAvailable = path == Self.installedPath
    }

    func registerOnce() {
        if isAvailable, !defaults.bool(forKey: Self.key) { setEnabled(true) }
        refresh()
    }

    func setEnabled(_ enabled: Bool) {
        if enabled { try? service.register() } else { try? service.unregister() }
        refresh()
        if !enabled || isEnabled || needsApproval { defaults.set(true, forKey: Self.key) }
    }

    func refresh() {
        guard isAvailable else { return }
        isEnabled = service.status == .enabled
        needsApproval = service.status == .requiresApproval
    }
}
