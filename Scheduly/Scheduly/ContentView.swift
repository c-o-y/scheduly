import EventKit
import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @StateObject private var store = CalendarAvailabilityStore()
    @State private var selectedDay = Calendar.current.startOfDay(for: Date())
    @State private var mode: MeetingMode = .inPerson
    @State private var proposal: MeetingProposal?
    @State private var showingSettings = false
    private var currentDay: CalendarAvailabilityStore.SlotDay? {
        store.groupedSlots.first { Calendar.current.isDate($0.date, inSameDayAs: selectedDay) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 25) {
                    hero
                    if store.isDemo { demoBanner }
                    controls
                    if let saved = store.lastSaved {
                        Label("\(store.isDemo ? "Demo event saved" : "Event saved") · \(saved.start.formatted(.dateTime.weekday(.abbreviated).hour().minute()))", systemImage: "checkmark.circle.fill")
                            .font(.subheadline).foregroundStyle(.green).accessibilityIdentifier("savedEventBanner")
                    }
                    if let pending = store.pending, pending.start > Date() {
                        Button { proposal = pending } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "message.badge").font(.title2)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Your last proposal").font(.headline)
                                    Text("\(pending.start.formatted(.dateTime.weekday(.abbreviated).hour().minute())) · review your proposal").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(); Image(systemName: "chevron.right").font(.caption)
                            }.padding(16).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
                        }.buttonStyle(.plain).accessibilityIdentifier("pendingProposalButton")
                    }
                    availability
                    Label("Your calendar stays yours", systemImage: "lock.shield")
                        .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 8)
                }.padding(22)
            }
            .background(Color(.systemGroupedBackground)).refreshable { store.refresh() }
            .navigationTitle("FindTime").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSettings = true } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel("Preferences").accessibilityIdentifier("settingsButton")
                }
            }
            .tint(FindTimeStyle.accent).task { store.refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    store.refresh()
                    if !store.groupedSlots.contains(where: { Calendar.current.isDate($0.date, inSameDayAs: selectedDay) }) {
                        selectedDay = Calendar.current.startOfDay(for: Date())
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in if !store.isDemo { store.refresh() } }
            .onChange(of: store.durationMinutes) { _, _ in store.updatePreferences() }
            .sheet(item: $proposal) { ProposalSheet(store: store, proposal: $0) }
            .sheet(isPresented: $showingSettings) { SchedulingSettingsView(store: store) }
        }
    }
    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "calendar.badge.clock").font(.title3)
                Text("LESS BACK-AND-FORTH").font(.caption2.weight(.bold)).tracking(1.6)
            }.foregroundStyle(FindTimeStyle.accent)
            Text("Find the hour.\nSend the text.")
                .font(.system(size: 36, weight: .bold, design: .rounded)).tracking(-1.2).fixedSize(horizontal: false, vertical: true)
            Text("Pick an opening. Make a plan.\nKeep the rest of your calendar private.")
                .font(.subheadline).foregroundStyle(.secondary).lineSpacing(4)
        }.padding(.top, 8)
    }
    private var demoBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "sparkles").padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text("Take it for a spin").font(.subheadline.weight(.semibold))
                Text("Sample calendar · no account needed").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Connect") { showingSettings = true }.font(.caption.weight(.semibold))
        }
        .padding(14).background(FindTimeStyle.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 16)).accessibilityIdentifier("demoBanner")
    }
    private var controls: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("HOW LONG?").font(.caption2.weight(.bold)).tracking(1.2).foregroundStyle(.secondary)
                Spacer()
                Picker("Meeting type", selection: $mode) {
                    ForEach(MeetingMode.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                }.pickerStyle(.menu).accessibilityIdentifier("meetingModePicker")
            }
            Picker("Duration", selection: $store.durationMinutes) {
                ForEach([30, 60, 90], id: \.self) { Text("\($0) min").tag($0) }
            }.pickerStyle(.segmented).accessibilityIdentifier("durationPicker")
        }
    }
    @ViewBuilder private var availability: some View {
        switch store.state {
        case .ready:
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("YOUR NEXT 7 DAYS").font(.caption2.weight(.bold)).tracking(1.2).foregroundStyle(.secondary)
                    Spacer()
                    Button { store.refresh() } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Refresh openings").accessibilityIdentifier("refreshButton")
                }
                DayPicker(days: store.groupedSlots, selected: $selectedDay)
                HStack(alignment: .firstTextBaseline) {
                    Text(currentDay?.title ?? "Your openings").font(.title3.bold())
                    Spacer()
                    Text("\(currentDay?.slots.count ?? 0) options").font(.caption).foregroundStyle(.secondary)
                }
                if let day = currentDay, !day.slots.isEmpty {
                    TimeSlotGrid(slots: day.slots) { proposal = MeetingProposal(start: $0.start, end: $0.end, mode: mode) }.accessibilityIdentifier("slotsGrid")
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "moon.zzz").font(.largeTitle).foregroundStyle(FindTimeStyle.accent)
                        Text("Nothing open here").font(.headline)
                        Text("Try another day, a shorter duration, or wider hours in Preferences.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }.frame(maxWidth: .infinity).padding(24).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
                }
                Text("\(store.bufferMinutes)-minute buffer after events · times in \(TimeZone.current.abbreviation() ?? TimeZone.current.identifier)").font(.caption).foregroundStyle(.secondary)
            }.accessibilityIdentifier("availabilitySection")
        case .loading:
            ProgressView("Finding your openings…").frame(maxWidth: .infinity).padding(30)
        case .notRequested, .denied, .failed:
            VStack(alignment: .leading, spacing: 14) {
                Text(store.state == .denied ? "Calendar access is off" : "Your free time, without the screenshots.").font(.title3.bold())
                Text("Connect the calendars on your iPhone to find openings. Event details stay on your device.").font(.subheadline).foregroundStyle(.secondary)
                if case .failed(let error) = store.state { Text(error).font(.footnote).foregroundStyle(.red) }
                Button(store.state == .denied ? "Open Settings" : "Connect my calendar") {
                    if store.state == .denied {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } else { Task { await store.requestAccess() } }
                }.buttonStyle(.borderedProminent).accessibilityIdentifier("permissionButton")
                Button("Try with a sample calendar") { store.useDemo() }.font(.subheadline)
            }.padding(20).frame(maxWidth: .infinity, alignment: .leading).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View { ContentView() }
}
