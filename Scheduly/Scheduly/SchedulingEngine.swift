import Foundation

struct BusyInterval: Equatable, Sendable {
    let start: Date
    let end: Date
}

struct AvailableSlot: Identifiable, Equatable, Sendable {
    let start: Date
    let end: Date
    var id: Date { start }
}

struct SchedulingPreferences: Equatable, Sendable {
    var durationMinutes = 60
    var searchDays = 7
    var dayStartHour = 9
    var dayEndHour = 21
    var incrementMinutes = 30
    var minimumLeadMinutes = 60
    var bufferMinutes = 0
}

enum SchedulingEngine {
    static func availableSlots(
        now: Date,
        busyIntervals: [BusyInterval],
        preferences: SchedulingPreferences,
        calendar: Calendar = .current
    ) -> [AvailableSlot] {
        guard preferences.durationMinutes > 0,
              preferences.searchDays > 0,
              preferences.dayStartHour >= 0,
              preferences.dayEndHour <= 24,
              preferences.dayStartHour < preferences.dayEndHour,
              preferences.incrementMinutes > 0
        else { return [] }

        let duration = TimeInterval(preferences.durationMinutes * 60)
        let increment = TimeInterval(preferences.incrementMinutes * 60)
        let leadTime = TimeInterval(preferences.minimumLeadMinutes * 60)
        let buffer = TimeInterval(preferences.bufferMinutes * 60)
        let earliestStart = roundedUp(now.addingTimeInterval(leadTime), by: increment)
        let blocked = merge(busyIntervals.map {
            BusyInterval(
                start: $0.start,
                end: $0.end.addingTimeInterval(buffer)
            )
        })

        let firstDay = calendar.startOfDay(for: now)
        var results: [AvailableSlot] = []

        for offset in 0..<preferences.searchDays {
            guard let day = calendar.date(byAdding: .day, value: offset, to: firstDay),
                  let windowStart = calendar.date(byAdding: .hour, value: preferences.dayStartHour, to: day),
                  let windowEnd = calendar.date(byAdding: .hour, value: preferences.dayEndHour, to: day)
            else { continue }

            var candidateStart = roundedUp(max(windowStart, earliestStart), by: increment)

            while candidateStart.addingTimeInterval(duration) <= windowEnd {
                let candidate = AvailableSlot(start: candidateStart, end: candidateStart.addingTimeInterval(duration))
                if !blocked.contains(where: { candidate.start < $0.end && candidate.end > $0.start }) {
                    results.append(candidate)
                }
                candidateStart = candidateStart.addingTimeInterval(increment)
            }
        }

        return results
    }

    private static func roundedUp(_ date: Date, by increment: TimeInterval) -> Date {
        let value = date.timeIntervalSinceReferenceDate
        return Date(timeIntervalSinceReferenceDate: ceil(value / increment) * increment)
    }

    private static func merge(_ intervals: [BusyInterval]) -> [BusyInterval] {
        let valid = intervals.filter { $0.start < $0.end }.sorted { $0.start < $1.start }
        guard var current = valid.first else { return [] }
        var result: [BusyInterval] = []

        for interval in valid.dropFirst() {
            if interval.start <= current.end {
                current = BusyInterval(start: current.start, end: max(current.end, interval.end))
            } else {
                result.append(current)
                current = interval
            }
        }

        result.append(current)
        return result
    }
}
