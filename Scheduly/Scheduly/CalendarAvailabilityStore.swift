import Combine
import EventKit
import Foundation

@MainActor
final class CalendarAvailabilityStore: ObservableObject {
    enum State: Equatable {
        case notRequested
        case loading
        case denied
        case ready
        case failed(String)
    }

    struct SlotDay: Identifiable {
        let date: Date
        let slots: [AvailableSlot]
        var id: Date { date }

        var title: String {
            if Calendar.current.isDateInToday(date) { return "Today" }
            if Calendar.current.isDateInTomorrow(date) { return "Tomorrow" }
            return date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        }
    }

    @Published private(set) var state: State = .notRequested
    @Published private(set) var slots: [AvailableSlot] = []
    var durationMinutes = 60
    var bufferMinutes = 15

    var groupedSlots: [SlotDay] {
        let grouped = Dictionary(grouping: slots) { Calendar.current.startOfDay(for: $0.start) }
        return grouped.keys.sorted().map { SlotDay(date: $0, slots: grouped[$0] ?? []) }
    }

    private let eventStore = EKEventStore()
    private var busyIntervals: [BusyInterval] = []

    func refreshIfAuthorized() async {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess, .authorized:
            await refresh()
        case .denied, .restricted, .writeOnly:
            state = .denied
        case .notDetermined:
            state = .notRequested
        @unknown default:
            state = .notRequested
        }
    }

    func requestAccessAndRefresh() async {
        state = .loading
        do {
            let granted = try await eventStore.requestFullAccessToEvents()
            guard granted else {
                state = .denied
                return
            }
            await refresh()
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func refresh() async {
        state = .loading
        let now = Date()
        guard let end = Calendar.current.date(byAdding: .day, value: 7, to: now) else {
            state = .failed("Couldn’t calculate the next seven days.")
            return
        }

        let predicate = eventStore.predicateForEvents(withStart: now, end: end, calendars: nil)
        busyIntervals = eventStore.events(matching: predicate)
            .filter { !$0.isAllDay && $0.availability != .free }
            .map { BusyInterval(start: $0.startDate, end: $0.endDate) }

        recalculate()
        state = .ready
    }

    func recalculate() {
        var preferences = SchedulingPreferences()
        preferences.durationMinutes = durationMinutes
        preferences.bufferMinutes = bufferMinutes
        slots = SchedulingEngine.availableSlots(now: Date(), busyIntervals: busyIntervals, preferences: preferences)
    }
}
