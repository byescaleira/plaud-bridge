import Foundation

enum RecordingText {
    static func duration(_ length: TimeInterval) -> String {
        Duration.seconds(length.rounded()).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2))
    }

    static func day(
        _ startedAt: Date, now: Date = .now, timeZone: TimeZone = .current,
        locale: Locale = .current
    ) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let wallClock = now.addingTimeInterval(TimeInterval(timeZone.secondsFromGMT(for: now)))
        let time = text(startedAt, .init(date: .omitted, time: .shortened), locale)
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: startedAt),
            to: calendar.startOfDay(for: wallClock)
        ).day
        switch days {
        case 0: return "\(MenuText.today.localized), \(time)"
        case 1: return "\(MenuText.yesterday.localized), \(time)"
        default:
            let day = Date.FormatStyle().day().month(.abbreviated)
            return "\(text(startedAt, day, locale)), \(time)"
        }
    }

    private static func text(
        _ date: Date, _ style: Date.FormatStyle, _ locale: Locale
    ) -> String {
        var style = style
        style.timeZone = .gmt
        style.locale = locale
        return date.formatted(style)
    }
}
