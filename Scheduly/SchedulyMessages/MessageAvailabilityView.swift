import Combine
import EventKit
import SwiftUI

struct MessageSlot: Identifiable, Equatable {
    let start: Date
    let end: Date
    var id: Date { start }
}

enum MeetingMode: String, CaseIterable, Identifiable {
    case inPerson
    case virtual

    var id: Self { self }
    var title: String { self == .inPerson ? "In person" : "Virtual" }
    var icon: String { self == .inPerson ? "person.2.fill" : "video.fill" }
}

@MainActor
final class MessageAvailabilityStore: ObservableObject {
    enum State {
        case loading
        case needsSetup
        case denied
        case ready
        case failed
    }

    struct Day: Identifiable {
        let date: Date
        let slots: [MessageSlot]
        var id: Date { date }

        var title: String {
            if Calendar.current.isDateInToday(date) { return "Today" }
            if Calendar.current.isDateInTomorrow(date) { return "Tomorrow" }
            return date.formatted(.dateTime.weekday(.wide))
        }
    }

    @Published private(set) var state: State = .loading
    @Published private(set) var slots: [MessageSlot] = []
    @Published var durationMinutes = 60
    @Published var bufferMinutes = 15

    var days: [Day] {
        let grouped = Dictionary(grouping: slots) { Calendar.current.startOfDay(for: $0.start) }
        return grouped.keys.sorted().map { Day(date: $0, slots: grouped[$0] ?? []) }
    }

    private let eventStore = EKEventStore()
    private var busy: [(start: Date, end: Date)] = []

    func requestAccess() async {
        state = .loading
        do {
            guard try await eventStore.requestFullAccessToEvents() else {
                state = .denied
                return
            }
            eventStore.reset()
            load()
        } catch {
            state = .failed
        }
    }

    func load() {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            slots = []
            busy = []
            let status = EKEventStore.authorizationStatus(for: .event)
            state = (status == .denied || status == .restricted) ? .denied : .needsSetup
            return
        }

        let now = Date()
        guard let end = Calendar.current.date(byAdding: .day, value: 7, to: now) else {
            state = .failed
            return
        }

        let predicate = eventStore.predicateForEvents(withStart: now, end: end, calendars: nil)
        busy = eventStore.events(matching: predicate)
            .filter { !$0.isAllDay && $0.availability != .free }
            .map { ($0.startDate, $0.endDate) }
        calculateSlots()
        state = .ready
    }

    func calculateSlots() {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            slots = []
            return
        }
        let now = Date()
        let calendar = Calendar.current
        let duration = TimeInterval(durationMinutes * 60)
        let increment: TimeInterval = 30 * 60
        let earliest = roundedUp(now.addingTimeInterval(60 * 60), by: increment)
        let firstDay = calendar.startOfDay(for: now)
        var results: [MessageSlot] = []

        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: firstDay),
                  let dayStart = calendar.date(byAdding: .hour, value: 9, to: day),
                  let dayEnd = calendar.date(byAdding: .hour, value: 21, to: day)
            else { continue }

            var start = roundedUp(max(dayStart, earliest), by: increment)
            while start.addingTimeInterval(duration) <= dayEnd {
                let slot = MessageSlot(start: start, end: start.addingTimeInterval(duration))
                let buffer = TimeInterval(bufferMinutes * 60)
                if !busy.contains(where: { slot.start < $0.end.addingTimeInterval(buffer) && slot.end > $0.start }) {
                    results.append(slot)
                }
                start = start.addingTimeInterval(increment)
            }
        }

        slots = results
    }

    func addInPersonEvent(start: Date, durationMinutes: Int) -> Bool {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            load()
            return false
        }
        let event = EKEvent(eventStore: eventStore)
        event.title = "In-person meeting"
        event.location = "In person"
        event.startDate = start
        event.endDate = start.addingTimeInterval(TimeInterval(durationMinutes * 60))
        event.calendar = eventStore.defaultCalendarForNewEvents

        do {
            try eventStore.save(event, span: .thisEvent, commit: true)
            load()
            return true
        } catch {
            return false
        }
    }

    private func roundedUp(_ date: Date, by increment: TimeInterval) -> Date {
        let value = date.timeIntervalSinceReferenceDate
        return Date(timeIntervalSinceReferenceDate: ceil(value / increment) * increment)
    }
}

struct MessageAvailabilityView: View {
    @ObservedObject var store: MessageAvailabilityStore
    @AppStorage("bufferMinutes") private var bufferMinutes = 15
    @AppStorage("pendingStart") private var pendingStart = 0.0
    @AppStorage("pendingDuration") private var pendingDuration = 60
    @AppStorage("pendingMeetingMode") private var pendingMeetingMode = MeetingMode.inPerson.rawValue
    @State private var meetingMode: MeetingMode = .inPerson
    let selectSlot: (MessageSlot, MeetingMode) -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            if pendingStart > Date().timeIntervalSince1970 {
                pendingProposal
            }
            Divider()
            content
        }
        .background(Color(.systemBackground))
        .onAppear {
            store.bufferMinutes = bufferMinutes
            store.load()
        }
        .onChange(of: store.durationMinutes) { _, _ in store.calculateSlots() }
        .onChange(of: bufferMinutes) { _, newValue in
            store.bufferMinutes = newValue
            store.calculateSlots()
        }
    }

    private var pendingProposal: some View {
        let date = Date(timeIntervalSince1970: pendingStart)
        let mode = MeetingMode(rawValue: pendingMeetingMode) ?? .inPerson

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("AFTER THEY CONFIRM")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                Text("\(date.formatted(.dateTime.weekday(.abbreviated).hour().minute())) · \(mode.title)")
                    .font(.caption.weight(.semibold))
            }
            Spacer()
            if mode == .inPerson {
                Button("Add event") {
                    if store.addInPersonEvent(start: date, durationMinutes: pendingDuration) {
                        pendingStart = 0
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
            } else {
                Text("Connect Google in app")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.indigo)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var header: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                Label("FindTime", systemImage: "calendar.badge.clock")
                .font(.headline)
                .foregroundStyle(.indigo)

                Spacer()

                Picker("Meeting type", selection: $meetingMode) {
                    ForEach(MeetingMode.allCases) { mode in
                        Label(mode.title, systemImage: mode.icon).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(.primary)

                Menu {
                    Picker("Buffer after events", selection: $bufferMinutes) {
                        Text("No buffer").tag(0)
                        Text("5 minutes").tag(5)
                        Text("10 minutes").tag(10)
                        Text("15 minutes").tag(15)
                        Text("30 minutes").tag(30)
                    }
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Buffer after events")
            }

            Picker("Duration", selection: $store.durationMinutes) {
                Text("30m").tag(30)
                Text("60m").tag(60)
                Text("90m").tag(90)
            }
            .pickerStyle(.segmented)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var content: some View {
        switch store.state {
        case .loading:
            ProgressView("Checking your calendar…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .needsSetup:
            VStack(spacing: 8) {
                Image(systemName: "calendar.badge.clock").font(.title2)
                Text("Connect your calendar").font(.headline)
                Text("FindTime uses your busy times to find openings. Calendar details stay on your device.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Allow calendar access") {
                    Task { await store.requestAccess() }
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .denied:
            VStack(spacing: 8) {
                Text("Calendar access is off").font(.headline)
                Text("In Settings → Privacy & Security → Calendars, allow FindTime full access, then return here.")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                Button("Check again") { store.load() }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            VStack(spacing: 8) {
                Text("Calendar unavailable").font(.headline)
                Button("Try again") { Task { await store.requestAccess() } }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .ready:
            if store.days.isEmpty {
                ContentUnavailableView("No openings", systemImage: "calendar.badge.exclamationmark")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(store.days) { day in
                            VStack(alignment: .leading, spacing: 7) {
                                Text(day.title.uppercased())
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.secondary)

                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 8)], spacing: 8) {
                                    ForEach(day.slots.prefix(6)) { slot in
                                        Button {
                                            pendingStart = slot.start.timeIntervalSince1970
                                            pendingDuration = store.durationMinutes
                                            pendingMeetingMode = meetingMode.rawValue
                                            selectSlot(slot, meetingMode)
                                        } label: {
                                            Text(slot.start.formatted(date: .omitted, time: .shortened))
                                                .font(.subheadline.weight(.semibold))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 9)
                                                .background(.indigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .padding(14)
                }
            }
        }
    }
}
