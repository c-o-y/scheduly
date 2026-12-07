import Foundation

private final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey key: String) -> Any? { values[key] }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func removeObject(forKey key: String) { values.removeValue(forKey: key) }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func stringArray(forKey key: String) -> [String]? { values[key] as? [String] }
}

@main
struct AvailabilityStoreChecks {
    @MainActor static func main() throws {
        let defaults = MemoryDefaults(suiteName: "FindTimeInMemoryChecks")!
        defaults.set(true, forKey: CalendarAvailabilityStore.demoKey)
        let store = CalendarAvailabilityStore(defaults: defaults)
        store.refresh()
        precondition(store.state == .ready && store.isDemo && !store.slots.isEmpty, "Demo must load without Calendar authorization")
        store.durationMinutes = 90
        store.updatePreferences()
        precondition(!store.slots.isEmpty && store.slots.allSatisfy { $0.end.timeIntervalSince($0.start) == 90 * 60 }, "Duration changes must keep demo slots")
        let slot = store.slots.first!
        let proposal = MeetingProposal(start: slot.start, end: slot.end, mode: .inPerson)
        store.remember(proposal)
        let reopened = CalendarAvailabilityStore(defaults: defaults)
        reopened.refresh()
        precondition(reopened.pending == proposal && reopened.durationMinutes == 90, "App and extension must share preferences and pending proposal")
        store.durationMinutes = 30
        store.updatePreferences()
        try store.save(proposal, title: "Test catch up", location: "", calendarID: nil)
        precondition(store.pending == nil && store.lastSaved == proposal, "A confirmed proposal must save and clear pending state")
        precondition(!store.slots.contains { $0.start < proposal.end && $0.end > proposal.start }, "Saved demo events must block future slots")
        reopened.refresh()
        precondition(reopened.durationMinutes == 30, "An active extension must reload preference changes from the app")
        precondition(reopened.pending == nil, "Clearing a proposal must reach the other process")
        precondition(!reopened.slots.contains { $0.start < proposal.end && $0.end > proposal.start }, "Saved demo events must survive a refresh")
        do {
            try reopened.save(proposal, title: "Duplicate", location: "", calendarID: nil)
            preconditionFailure("Duplicate or conflicting saves must fail")
        } catch {}
        let stale = MeetingProposal(start: Date().addingTimeInterval(-3600), end: Date().addingTimeInterval(-1800), mode: .virtual)
        store.remember(stale)
        store.refresh()
        precondition(store.pending == nil, "Expired proposals must be cleared")
        precondition(store.groupedSlots.count == 7, "Show seven days even when some have no slots")
        print("Availability store: 11 integration checks passed (in-memory demo; no personal calendars read or modified).")
    }
}
