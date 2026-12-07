import SwiftUI

struct MessageAvailabilityView: View {
    @ObservedObject var store: CalendarAvailabilityStore
    @State private var mode: MeetingMode = .inPerson
    @State private var selectedDay = Calendar.current.startOfDay(for: Date())
    @State private var showingSettings = false
    @State private var pendingProposal: MeetingProposal?
    let selectSlot: (MeetingProposal) -> Void
    let expand: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack {
                    Label("FindTime", systemImage: "calendar.badge.clock").font(.headline).foregroundStyle(FindTimeStyle.accent)
                    if store.isDemo { Text("DEMO").font(.caption2.bold()).foregroundStyle(.secondary) }
                    Spacer()
                    Picker("Meeting type", selection: $mode) {
                        ForEach(MeetingMode.allCases) { Text($0.title).tag($0) }
                    }.pickerStyle(.menu)
                    Button { showingSettings = true; expand() } label: { Image(systemName: "slider.horizontal.3") }.accessibilityLabel("Preferences")
                    Button { expand() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }.accessibilityLabel("Expand FindTime")
                }
                Picker("Duration", selection: $store.durationMinutes) {
                    ForEach([30, 60, 90], id: \.self) { Text("\($0) min").tag($0) }
                }.pickerStyle(.segmented).accessibilityIdentifier("messageDurationPicker")
            }.padding(.horizontal, 14).padding(.vertical, 8)
            Divider()
            if let pending = store.pending, pending.start > Date() {
                Button { pendingProposal = pending; expand() } label: {
                    HStack {
                        Text("\(pending.start.formatted(.dateTime.weekday(.abbreviated).hour().minute())) · after they confirm").font(.caption)
                        Spacer()
                        Text("Add event").font(.caption.bold())
                    }.padding(.horizontal, 14).padding(.vertical, 8)
                }.accessibilityIdentifier("messagePendingProposal")
            }
            content
        }
        .tint(FindTimeStyle.accent).background(Color(.systemBackground))
        .onAppear { store.refresh() }
        .onChange(of: store.durationMinutes) { _, _ in store.updatePreferences() }
        .sheet(isPresented: $showingSettings) { SchedulingSettingsView(store: store) }
        .sheet(item: $pendingProposal) { ProposalSheet(store: store, proposal: $0, insertDraft: selectSlot) }
        .alert("Couldn’t draft the message", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK") { store.errorMessage = nil }
        } message: { Text(store.errorMessage ?? "Please try again.") }
    }

    @ViewBuilder private var content: some View {
        switch store.state {
        case .ready:
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    DayPicker(days: store.groupedSlots, selected: $selectedDay)
                    let slots = store.groupedSlots.first { Calendar.current.isDate($0.date, inSameDayAs: selectedDay) }?.slots ?? []
                    if slots.isEmpty {
                        Text("No openings here. Try another day or a shorter duration.").font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 12)
                    } else {
                        Text("TAP A TIME TO DRAFT A TEXT").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        TimeSlotGrid(slots: slots) { selectSlot(MeetingProposal(start: $0.start, end: $0.end, mode: mode)) }
                    }
                }.padding(14)
            }
        case .loading:
            ProgressView("Checking your calendar…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case .notRequested, .denied, .failed:
            VStack(spacing: 10) {
                Text("Find a time to catch up").font(.headline)
                Text("Connect your calendar or try sample openings. Nothing is sent until you tap Send.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Set up calendars") { showingSettings = true; expand() }.buttonStyle(.borderedProminent)
                Button("Try the demo") { store.useDemo() }
            }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
