import Foundation

public enum MeetingMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case inPerson, virtual
    public var id: Self { self }
    public var title: String { self == .inPerson ? "In person" : "Video call" }
    public var icon: String { self == .inPerson ? "person.2" : "video" }
}

public struct MeetingProposal: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let start: Date
    public let end: Date
    public let mode: MeetingMode
    public var durationMinutes: Int { Int(end.timeIntervalSince(start) / 60) }

    public init(start: Date, end: Date, mode: MeetingMode, id: UUID = UUID()) {
        self.id = id
        self.start = start
        self.end = end
        self.mode = mode
    }

    public func draft(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let format = DateFormatter()
        format.locale = locale
        format.timeZone = timeZone
        format.setLocalizedDateFormatFromTemplate("EEEE")
        let day = format.string(from: start)
        format.setLocalizedDateFormatFromTemplate("jmm")
        let when = "\(day) at \(format.string(from: start))"
        return mode == .inPerson
            ? "Does \(when) work to meet up?"
            : "Does \(when) work for a video call?"
    }
}
