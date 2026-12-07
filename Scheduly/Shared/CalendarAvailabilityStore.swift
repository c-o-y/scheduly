import Combine
import EventKit
import Foundation

@MainActor
final class CalendarAvailabilityStore: ObservableObject {
    enum State: Equatable {
        case notRequested, loading, denied, ready, failed(String)
    }

    struct SlotDay: Identifiable {
        let date: Date
        let slots: [AvailableSlot]
        var id: Date { date }
        var title: String {
            if Calendar.current.isDateInToday(date) { return "Today" }
            if Calendar.current.isDateInTomorrow(date) { return "Tomorrow" }
            return date.formatted(.dateTime.weekday(.wide))
        }
    }

    static let defaults = UserDefaults(suiteName: "group.com.avihanjain.scheduly") ?? .standard
    static let demoKey = "demoCalendarEnabled"
    @Published private(set) var state: State = .notRequested
    @Published private(set) var slots: [AvailableSlot] = []
    @Published private(set) var isDemo = false
    @Published private(set) var calendars: [EKCalendar] = []
    @Published private(set) var pending: MeetingProposal?
    @Published private(set) var lastSaved: MeetingProposal?
    @Published var durationMinutes = 60
    @Published var bufferMinutes = 15
    @Published var dayStartHour = 9
    @Published var dayEndHour = 21
    @Published var selectedCalendarIDs: Set<String> = []
    @Published var errorMessage: String?

    private let eventStore = EKEventStore()
    private var busyIntervals: [BusyInterval] = []
    private var savedDemo: [MeetingProposal] = []
    private var savedIDs: Set<String> = []
    private let defaults: UserDefaults

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults ?? Self.defaults
        let defaults = self.defaults
        durationMinutes = defaults.object(forKey: "preferredDuration") as? Int ?? 60
        bufferMinutes = defaults.object(forKey: "bufferMinutes") as? Int ?? 15
        dayStartHour = defaults.object(forKey: "dayStartHour") as? Int ?? 9
        dayEndHour = defaults.object(forKey: "dayEndHour") as? Int ?? 21
        selectedCalendarIDs = Set(defaults.stringArray(forKey: "selectedCalendarIDs") ?? [])
        pending = decode(MeetingProposal.self, key: "pendingProposal")
        savedDemo = decode([MeetingProposal].self, key: "savedDemoProposals") ?? []
        savedIDs = Set(defaults.stringArray(forKey: "savedProposalIDs") ?? [])
    }

    var groupedSlots: [SlotDay] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: slots) { cal.startOfDay(for: $0.start) }
        let today = cal.startOfDay(for: Date())
        return (0..<7).compactMap { offset in
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { return nil }
            return SlotDay(date: day, slots: grouped[day] ?? [])
        }
    }

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    var writableCalendars: [EKCalendar] { calendars.filter(\.allowsContentModifications) }

    func refresh() {
        reloadPreferences()
        savedIDs = Set(defaults.stringArray(forKey: "savedProposalIDs") ?? [])
        pending = decode(MeetingProposal.self, key: "pendingProposal")
        if let proposal = pending, proposal.start <= Date() { clearPending() }
        let demo: Bool
        if let chosen = defaults.object(forKey: Self.demoKey) as? Bool {
            demo = chosen
        } else {
            #if targetEnvironment(simulator)
            demo = true
            #else
            demo = false
            #endif
        }
        if demo { loadDemo(); return }
        isDemo = false
        guard hasAccess else {
            slots = []
            busyIntervals = []
            calendars = []
            let status = EKEventStore.authorizationStatus(for: .event)
            state = (status == .denied || status == .restricted || status == .writeOnly) ? .denied : .notRequested
            return
        }
        state = .loading
        eventStore.reset()
        calendars = eventStore.calendars(for: .event)
        let included = calendars.filter { selectedCalendarIDs.contains($0.calendarIdentifier) }
        let chosen = selectedCalendarIDs.isEmpty ? nil : included
        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: 7, to: Calendar.current.startOfDay(for: now))!
        let queryStart = now.addingTimeInterval(-TimeInterval(bufferMinutes) * 60)
        let events = chosen?.isEmpty == true ? [] : eventStore.events(matching: eventStore.predicateForEvents(withStart: queryStart, end: end, calendars: chosen))
        busyIntervals = events.filter { $0.availability != .free && $0.status != .canceled }
            .map { BusyInterval(start: $0.startDate, end: $0.endDate) }
        recalculate()
        state = .ready
    }

    func requestAccess() async {
        state = .loading
        do {
            let granted = try await eventStore.requestFullAccessToEvents()
            defaults.set(false, forKey: Self.demoKey)
            if granted { refresh() } else { slots = []; isDemo = false; state = .denied }
        } catch { state = .failed(error.localizedDescription) }
    }

    func useDemo() {
        defaults.set(true, forKey: Self.demoKey)
        refresh()
    }

    func useConnectedCalendars() { defaults.set(false, forKey: Self.demoKey); refresh() }

    func updatePreferences() {
        defaults.set(durationMinutes, forKey: "preferredDuration")
        defaults.set(bufferMinutes, forKey: "bufferMinutes")
        defaults.set(dayStartHour, forKey: "dayStartHour")
        defaults.set(dayEndHour, forKey: "dayEndHour")
        defaults.set(Array(selectedCalendarIDs), forKey: "selectedCalendarIDs")
        refresh()
    }

    func recalculate() {
        var preferences = SchedulingPreferences()
        preferences.durationMinutes = durationMinutes
        preferences.bufferMinutes = bufferMinutes
        preferences.dayStartHour = dayStartHour
        preferences.dayEndHour = dayEndHour
        slots = SchedulingEngine.availableSlots(now: Date(), busyIntervals: busyIntervals, preferences: preferences)
    }

    func remember(_ proposal: MeetingProposal) { pending = proposal; encode(proposal, key: "pendingProposal") }
    func clearPending() { pending = nil; defaults.removeObject(forKey: "pendingProposal") }

    func save(_ proposal: MeetingProposal, title: String, location: String, calendarID: String?) throws {
        guard proposal.start > Date() else { throw SaveError.past }
        refresh()
        guard !savedIDs.contains(proposal.id.uuidString) else { throw SaveError.duplicate }
        var validation = SchedulingPreferences()
        validation.durationMinutes = proposal.durationMinutes
        validation.bufferMinutes = bufferMinutes
        // Lead time and preferred hours help choose a proposal; an agreed time
        // stays bookable until it starts, provided no event has occupied it.
        validation.minimumLeadMinutes = 0
        validation.dayStartHour = 0
        validation.dayEndHour = 24
        let available = SchedulingEngine.availableSlots(now: Date(), busyIntervals: busyIntervals, preferences: validation)
        guard available.contains(where: { $0.start == proposal.start && $0.end == proposal.end }) else { throw SaveError.conflict }
        if isDemo {
            savedDemo.append(proposal)
            encode(savedDemo, key: "savedDemoProposals")
        } else {
            guard hasAccess else { throw SaveError.permission }
            let destination = writableCalendars.first { $0.calendarIdentifier == calendarID }
                ?? eventStore.defaultCalendarForNewEvents
                ?? writableCalendars.first
            guard let destination, destination.allowsContentModifications else { throw SaveError.noCalendar }
            let event = EKEvent(eventStore: eventStore)
            event.title = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Catch up" : title
            event.startDate = proposal.start
            event.endDate = proposal.end
            event.location = location.isEmpty ? proposal.mode.title : location
            if proposal.mode == .virtual, let url = URL(string: location), url.scheme == "https" { event.url = url }
            event.calendar = destination
            try eventStore.save(event, span: .thisEvent, commit: true)
        }
        savedIDs.insert(proposal.id.uuidString)
        defaults.set(Array(savedIDs), forKey: "savedProposalIDs")
        clearPending()
        lastSaved = proposal
        refresh()
    }

    private func loadDemo() {
        isDemo = true
        calendars = []
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        busyIntervals = (0..<7).flatMap { offset -> [BusyInterval] in
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { return [] }
            let blocks = offset % 2 == 0 ? [(9, 11), (12, 13), (15, 16)] : [(10, 12), (14, 15), (18, 19)]
            return blocks.compactMap { startHour, endHour in
                guard let start = cal.date(bySettingHour: startHour, minute: 0, second: 0, of: day),
                      let end = cal.date(bySettingHour: endHour, minute: 0, second: 0, of: day) else { return nil }
                return BusyInterval(start: start, end: end)
            }
        }
        savedDemo = decode([MeetingProposal].self, key: "savedDemoProposals") ?? []
        busyIntervals += savedDemo.map { BusyInterval(start: $0.start, end: $0.end) }
        recalculate()
        state = .ready
    }

    private func encode<T: Encodable>(_ value: T, key: String) { if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) } }
    private func decode<T: Decodable>(_ type: T.Type, key: String) -> T? { guard let data = defaults.data(forKey: key) else { return nil }; return try? JSONDecoder().decode(type, from: data) }

    private func reloadPreferences() {
        let duration = defaults.object(forKey: "preferredDuration") as? Int ?? 60
        durationMinutes = [30, 60, 90].contains(duration) ? duration : 60
        let buffer = defaults.object(forKey: "bufferMinutes") as? Int ?? 15
        bufferMinutes = [0, 5, 10, 15, 30].contains(buffer) ? buffer : 15
        dayStartHour = min(23, max(0, defaults.object(forKey: "dayStartHour") as? Int ?? 9))
        dayEndHour = min(24, max(dayStartHour + 1, defaults.object(forKey: "dayEndHour") as? Int ?? 21))
        selectedCalendarIDs = Set(defaults.stringArray(forKey: "selectedCalendarIDs") ?? [])
    }

    enum SaveError: LocalizedError {
        case past, duplicate, conflict, permission, noCalendar
        var errorDescription: String? {
            switch self {
            case .past: return "This time has passed. Choose another opening."
            case .duplicate: return "This event has already been saved."
            case .conflict: return "This time is no longer available. Refresh and choose another opening."
            case .permission: return "Allow full calendar access before saving an event."
            case .noCalendar: return "No writable calendar is available. Add a calendar account in Settings."
            }
        }
    }
}
