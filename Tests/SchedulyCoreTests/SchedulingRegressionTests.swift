import XCTest
@testable import SchedulyCore

final class SchedulingRegressionTests: XCTestCase {
    private func calendar(_ zone: String = "UTC") -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: zone)!
        return value
    }
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 12, calendar: Calendar? = nil) -> Date {
        (calendar ?? self.calendar()).date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }
    func testBusyAllDayBlocksEveryOpening() {
        let cal = calendar()
        let busy = [BusyInterval(start: date(7, 0), end: date(8, 0))]
        let prefs = SchedulingPreferences(searchDays: 1)
        XCTAssertTrue(SchedulingEngine.availableSlots(now: date(7, 8), busyIntervals: busy, preferences: prefs, calendar: cal).isEmpty)
    }
    func testFreeSpaceRespectsLongMeetingAndBuffer() {
        let busy = [BusyInterval(start: date(7, 10), end: date(7, 11))]
        let prefs = SchedulingPreferences(durationMinutes: 90, searchDays: 1, dayStartHour: 9, dayEndHour: 14, minimumLeadMinutes: 0, bufferMinutes: 15)
        let slots = SchedulingEngine.availableSlots(now: date(7, 8), busyIntervals: busy, preferences: prefs, calendar: calendar())
        XCTAssertEqual(slots.first?.start, date(7, 11, 30))
        XCTAssertTrue(slots.allSatisfy { $0.end.timeIntervalSince($0.start) == 90 * 60 })
    }
    func testOverlappingBusyIntervalsAndInvalidEvents() {
        let busy = [BusyInterval(start: date(7, 9), end: date(7, 11)), BusyInterval(start: date(7, 10), end: date(7, 12)), BusyInterval(start: date(7, 13), end: date(7, 12))]
        let prefs = SchedulingPreferences(searchDays: 1, dayEndHour: 14, minimumLeadMinutes: 0)
        let slots = SchedulingEngine.availableSlots(now: date(7, 8), busyIntervals: busy, preferences: prefs, calendar: calendar())
        XCTAssertEqual(slots.first?.start, date(7, 12))
        XCTAssertEqual(slots.last?.start, date(7, 13))
    }
    func testLateEveningIncludesTomorrow() {
        let slots = SchedulingEngine.availableSlots(now: date(7, 20, 45), busyIntervals: [], preferences: SchedulingPreferences(searchDays: 2), calendar: calendar())
        XCTAssertEqual(slots.first?.start, date(8, 9))
        XCTAssertTrue(slots.allSatisfy { $0.start >= date(8, 9) })
    }
    func testInvalidPreferencesReturnNoSlots() {
        for prefs in [SchedulingPreferences(durationMinutes: 0), SchedulingPreferences(searchDays: 0), SchedulingPreferences(dayStartHour: 21, dayEndHour: 9), SchedulingPreferences(incrementMinutes: 0), SchedulingPreferences(minimumLeadMinutes: -1), SchedulingPreferences(bufferMinutes: -1)] {
            XCTAssertTrue(SchedulingEngine.availableSlots(now: date(7, 8), busyIntervals: [], preferences: prefs, calendar: calendar()).isEmpty)
        }
    }
    func testQuarterHourTimeZoneKeepsLocalHalfHourGrid() {
        let cal = calendar("Asia/Kathmandu")
        let now = date(7, 8, calendar: cal)
        let prefs = SchedulingPreferences(searchDays: 1, dayEndHour: 12, minimumLeadMinutes: 0)
        let slots = SchedulingEngine.availableSlots(now: now, busyIntervals: [], preferences: prefs, calendar: cal)
        XCTAssertEqual(cal.component(.hour, from: slots.first!.start), 9)
        XCTAssertEqual(cal.component(.minute, from: slots.first!.start), 0)
        XCTAssertTrue(slots.allSatisfy { [0, 30].contains(cal.component(.minute, from: $0.start)) })
    }
    func testSpringDSTUsesWallClockHours() {
        let cal = calendar("America/New_York")
        let now = date(8, 0, month: 3, calendar: cal)
        let prefs = SchedulingPreferences(searchDays: 1, dayStartHour: 9, dayEndHour: 12, minimumLeadMinutes: 0)
        let slots = SchedulingEngine.availableSlots(now: now, busyIntervals: [], preferences: prefs, calendar: cal)
        XCTAssertEqual(cal.component(.hour, from: slots.first!.start), 9)
        XCTAssertEqual(cal.component(.hour, from: slots.last!.end), 12)
    }
    func testFallDSTUsesWallClockHours() {
        let cal = calendar("America/New_York")
        let now = date(1, 0, month: 11, calendar: cal)
        let prefs = SchedulingPreferences(searchDays: 1, dayStartHour: 9, dayEndHour: 12, minimumLeadMinutes: 0)
        let slots = SchedulingEngine.availableSlots(now: now, busyIntervals: [], preferences: prefs, calendar: cal)
        XCTAssertEqual(cal.component(.hour, from: slots.first!.start), 9)
        XCTAssertEqual(cal.component(.hour, from: slots.last!.end), 12)
    }
    func testMidnightBoundaryDoesNotSpillIntoNextDay() {
        let prefs = SchedulingPreferences(searchDays: 1, dayStartHour: 22, dayEndHour: 24, minimumLeadMinutes: 0)
        let slots = SchedulingEngine.availableSlots(now: date(7, 8), busyIntervals: [], preferences: prefs, calendar: calendar())
        XCTAssertEqual(slots.last?.end, date(8, 0))
    }
    func testSavedProposalRoundTripsAndDraftReflectsMeetingMode() throws {
        let inPerson = MeetingProposal(start: date(7, 16, 30), end: date(7, 17, 30), mode: .inPerson)
        let virtual = MeetingProposal(start: inPerson.start, end: inPerson.end, mode: .virtual)
        let restored = try JSONDecoder().decode(MeetingProposal.self, from: JSONEncoder().encode(inPerson))
        XCTAssertEqual(restored, inPerson)
        XCTAssertEqual(inPerson.durationMinutes, 60)
        let locale = Locale(identifier: "en_US")
        XCTAssertTrue(inPerson.draft(locale: locale, timeZone: TimeZone(secondsFromGMT: 0)!).contains("Monday"))
        XCTAssertTrue(inPerson.draft(locale: locale).contains("meet up"))
        XCTAssertTrue(virtual.draft(locale: locale).contains("video call"))
    }
}
