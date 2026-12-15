import AppKit
import Observation
import UserNotifications

enum NoticePermission {
    case notAsked
    case allowed
    case denied
}

protocol NoticeCenter {
    func permission() async -> NoticePermission
    func ask() async
    func show(title: String, body: String, opensNotes: Bool) async
}

@Observable
final class NoteAnnouncer {
    private(set) var isDenied = false

    private let center: any NoticeCenter

    init(center: any NoticeCenter) {
        self.center = center
    }

    func refresh() async {
        isDenied = await center.permission() == .denied
    }

    func announce(_ notice: Notice) async {
        if case .note = notice, await center.permission() == .notAsked { await center.ask() }
        await refresh()
        guard await center.permission() == .allowed else { return }
        switch notice {
        case .note(let startedAt):
            await center.show(
                title: MenuText.noteReady.localized, body: RecordingText.day(startedAt),
                opensNotes: true)
        case .recordingWithoutNote(let startedAt):
            await center.show(
                title: MenuText.recordingWithoutNote.localized,
                body: RecordingText.day(startedAt), opensNotes: false)
        case .problem(let problem):
            let hint =
                problem.title == .openWhisprNeedsYou
                ? MenuText.recordingsStillSaved.localized : problem.hint
            await center.show(
                title: problem.title.localized, body: hint ?? "", opensNotes: false)
        }
    }
}

final class SystemNotices: NSObject, NoticeCenter, UNUserNotificationCenterDelegate {
    private nonisolated static let notePrefix = "note-"

    private let center = UNUserNotificationCenter.current()

    override init() {
        super.init()
        center.delegate = self
    }

    func permission() async -> NoticePermission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }

    func ask() async {
        _ = try? await center.requestAuthorization(options: .alert)
    }

    func show(title: String, body: String, opensNotes: Bool) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let identifier = (opensNotes ? Self.notePrefix : "") + UUID().uuidString
        try? await center.add(
            UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let identifier = response.notification.request.identifier
        if identifier.hasPrefix(Self.notePrefix) { await SystemPlaces.openOpenWhispr() }
    }
}
