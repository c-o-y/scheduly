import XCTest
@testable import SchedulyCore

final class SchedulingEngineTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    func testReturnsOnlyFullNonOverlappingSlots() throws {
        let now = date(2026, 9, 2, 8, 0)
        let busy = [BusyInterval(start: date(2026, 9, 2, 10, 0), end: date(2026, 9, 2, 11, 0))]
        let preferences = SchedulingPreferences(
            durationMinutes: 60,
            searchDays: 1,
            dayStartHour: 9,
            dayEndHour: 13,
            incrementMinutes: 30,
            minimumLeadMinutes: 0
        )

        let slots = SchedulingEngine.availableSlots(
            now: now,
            busyIntervals: busy,
            preferences: preferences,
            calendar: calendar
        )

        XCTAssertEqual(slots.map(\.start), [
            date(2026, 9, 2, 9, 0),
            date(2026, 9, 2, 11, 0),
            date(2026, 9, 2, 11, 30),
            date(2026, 9, 2, 12, 0)
        ])
    }

    func testAppliesLeadTimeAndRoundsToIncrement() throws {
        let now = date(2026, 9, 2, 10, 10)
        let preferences = SchedulingPreferences(
            durationMinutes: 30,
            searchDays: 1,
            dayStartHour: 9,
            dayEndHour: 13,
            incrementMinutes: 30,
            minimumLeadMinutes: 60
        )

        let slots = SchedulingEngine.availableSlots(
            now: now,
            busyIntervals: [],
            preferences: preferences,
            calendar: calendar
        )

        XCTAssertEqual(slots.first?.start, date(2026, 9, 2, 11, 30))
    }

    func testBufferBlocksTimeAfterEvents() throws {
        let now = date(2026, 9, 2, 8, 0)
        let busy = [BusyInterval(start: date(2026, 9, 2, 10, 0), end: date(2026, 9, 2, 11, 0))]
        let preferences = SchedulingPreferences(
            durationMinutes: 30,
            searchDays: 1,
            dayStartHour: 9,
            dayEndHour: 12,
            incrementMinutes: 30,
            minimumLeadMinutes: 0,
            bufferMinutes: 30
        )

        let slots = SchedulingEngine.availableSlots(
            now: now,
            busyIntervals: busy,
            preferences: preferences,
            calendar: calendar
        )

        XCTAssertEqual(slots.map(\.start), [
            date(2026, 9, 2, 9, 0),
            date(2026, 9, 2, 9, 30),
            date(2026, 9, 2, 11, 30)
        ])
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        ))!
    }
}
