import Foundation

public struct BusyInterval: Equatable, Sendable {
    public let start: Date
    public let end: Date

    public init(start: Date, end: Date) {
        self.start = start
        self.end = end
    }
}

public struct AvailableSlot: Identifiable, Equatable, Sendable {
    public var id: Date { start }
    public let start: Date
    public let end: Date

    public init(start: Date, end: Date) {
        self.start = start
        self.end = end
    }
}

public struct SchedulingPreferences: Equatable, Sendable {
    public var durationMinutes: Int
    public var searchDays: Int
    public var dayStartHour: Int
    public var dayEndHour: Int
    public var incrementMinutes: Int
    public var minimumLeadMinutes: Int
    public var bufferMinutes: Int

    public init(
        durationMinutes: Int = 60,
        searchDays: Int = 7,
        dayStartHour: Int = 9,
        dayEndHour: Int = 21,
        incrementMinutes: Int = 30,
        minimumLeadMinutes: Int = 60,
        bufferMinutes: Int = 0
    ) {
        self.durationMinutes = durationMinutes
        self.searchDays = searchDays
        self.dayStartHour = dayStartHour
        self.dayEndHour = dayEndHour
        self.incrementMinutes = incrementMinutes
        self.minimumLeadMinutes = minimumLeadMinutes
        self.bufferMinutes = bufferMinutes
    }
}

public enum SchedulingEngine {
    public static func availableSlots(
        now: Date,
        busyIntervals: [BusyInterval],
        preferences: SchedulingPreferences,
        calendar: Calendar = .current
    ) -> [AvailableSlot] {
        guard
            preferences.durationMinutes > 0,
            preferences.searchDays > 0,
            preferences.dayStartHour >= 0,
            preferences.dayEndHour <= 24,
            preferences.dayStartHour < preferences.dayEndHour,
            preferences.incrementMinutes > 0,
            preferences.minimumLeadMinutes >= 0,
            preferences.bufferMinutes >= 0
        else { return [] }

        let duration = TimeInterval(preferences.durationMinutes) * 60
        let increment = TimeInterval(preferences.incrementMinutes) * 60
        let leadTime = TimeInterval(preferences.minimumLeadMinutes) * 60
        let buffer = TimeInterval(preferences.bufferMinutes) * 60
        let earliestStart = roundedUp(now.addingTimeInterval(leadTime), by: increment, calendar: calendar)

        let blocked = merge(
            busyIntervals.compactMap { interval in
                guard interval.start < interval.end else { return nil }
                return BusyInterval(
                    start: interval.start,
                    end: interval.end.addingTimeInterval(buffer)
                )
            }
        )

        let firstDay = calendar.startOfDay(for: now)
        var results: [AvailableSlot] = []

        for offset in 0..<preferences.searchDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: firstDay),
                  let windowStart = calendar.date(bySettingHour: preferences.dayStartHour, minute: 0, second: 0, of: day),
                  let windowEnd = preferences.dayEndHour == 24
                    ? calendar.date(byAdding: .day, value: 1, to: day)
                    : calendar.date(bySettingHour: preferences.dayEndHour, minute: 0, second: 0, of: day)
            else { continue }

            var candidateStart = max(windowStart, earliestStart)
            candidateStart = roundedUp(candidateStart, by: increment, calendar: calendar)

            while candidateStart.addingTimeInterval(duration) <= windowEnd {
                let candidate = AvailableSlot(
                    start: candidateStart,
                    end: candidateStart.addingTimeInterval(duration)
                )

                let overlapsBusyTime = blocked.contains {
                    candidate.start < $0.end && candidate.end > $0.start
                }

                if !overlapsBusyTime {
                    results.append(candidate)
                }

                candidateStart = candidateStart.addingTimeInterval(increment)
            }
        }

        return results
    }

    private static func roundedUp(_ date: Date, by increment: TimeInterval, calendar: Calendar) -> Date {
        let midnight = calendar.startOfDay(for: date)
        let elapsed = date.timeIntervalSince(midnight)
        return midnight.addingTimeInterval(ceil(elapsed / increment) * increment)
    }

    private static func merge(_ intervals: [BusyInterval]) -> [BusyInterval] {
        let sorted = intervals.sorted { $0.start < $1.start }
        guard var current = sorted.first else { return [] }
        var merged: [BusyInterval] = []

        for interval in sorted.dropFirst() {
            if interval.start <= current.end {
                current = BusyInterval(start: current.start, end: max(current.end, interval.end))
            } else {
                merged.append(current)
                current = interval
            }
        }

        merged.append(current)
        return merged
    }
}
