import SwiftUI

struct ContentView: View {
    @StateObject private var calendarStore = CalendarAvailabilityStore()
    @AppStorage("preferredDuration") private var preferredDuration = 60
    @AppStorage("bufferMinutes") private var bufferMinutes = 15
    @State private var showingGoogleSetup = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemGroupedBackground).ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        hero
                        durationPicker
                        googleMeetCard
                        availabilityContent
                        privacyNote
                    }
                    .padding(20)
                }
            }
            .navigationTitle("FindTime")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                calendarStore.durationMinutes = preferredDuration
                calendarStore.bufferMinutes = bufferMinutes

                // If we haven't asked yet, prompt for access; otherwise refresh.
                switch calendarStore.state {
                case .notRequested:
                    await calendarStore.requestAccessAndRefresh()
                default:
                    await calendarStore.refreshIfAuthorized()
                }
            }
            .onChange(of: preferredDuration) { _, newValue in
                calendarStore.durationMinutes = newValue
                calendarStore.recalculate()
            }
            .onChange(of: bufferMinutes) { _, newValue in
                calendarStore.bufferMinutes = newValue
                calendarStore.recalculate()
            }
            .sheet(isPresented: $showingGoogleSetup) {
                GoogleCalendarSetupView()
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(.indigo)

            Text("Find the hour.\nSend the text.")
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .tracking(-0.8)

            Text("FindTime finds open time on calendars already connected to this iPhone. Event names and details stay on your device.")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var googleMeetCard: some View {
        Button {
            showingGoogleSetup = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "video.badge.plus")
                    .font(.title3)
                    .foregroundStyle(.indigo)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Google Meet links").font(.headline)
                    Text("Connect Google Calendar to create links after a time is confirmed.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .cardStyle()
        }
        .buttonStyle(.plain)
    }

    private var durationPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("TIME NEEDED")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Picker("Duration", selection: $preferredDuration) {
                Text("30 min").tag(30)
                Text("60 min").tag(60)
                Text("90 min").tag(90)
            }
            .pickerStyle(.segmented)
        }
    }

    @ViewBuilder
    private var availabilityContent: some View {
        switch calendarStore.state {
        case .notRequested:
            permissionCard
        case .loading:
            HStack(spacing: 12) {
                ProgressView()
                Text("Checking your calendar…").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 16)
        case .denied:
            VStack(alignment: .leading, spacing: 10) {
                Label("Calendar access is off", systemImage: "calendar.badge.exclamationmark")
                    .font(.headline)
                Text("Open Settings → Privacy & Security → Calendars and allow FindTime full access.")
                    .foregroundStyle(.secondary)
            }
            .cardStyle()
        case .ready:
            availableSlots
        case .failed(let message):
            VStack(alignment: .leading, spacing: 10) {
                Label("Couldn’t load your calendar", systemImage: "exclamationmark.triangle")
                    .font(.headline)
                Text(message).foregroundStyle(.secondary)
                Button("Try again") {
                    Task { await calendarStore.requestAccessAndRefresh() }
                }
            }
            .cardStyle()
        }
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Connect your calendar").font(.title3.weight(.semibold))
            Text("We use busy times only to calculate open slots. Nothing is sent anywhere in this prototype.")
                .foregroundStyle(.secondary)

            Button {
                Task { await calendarStore.requestAccessAndRefresh() }
            } label: {
                Text("Show my free time")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(.indigo)
        }
        .cardStyle()
    }

    private var availableSlots: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("YOUR OPENINGS")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    Task { await calendarStore.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("Refresh calendar")
            }

            if calendarStore.groupedSlots.isEmpty {
                Text("No open slots found in the next seven days.")
                    .foregroundStyle(.secondary)
                    .cardStyle()
            } else {
                ForEach(calendarStore.groupedSlots.prefix(7)) { day in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(day.title.uppercased())
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 10)], spacing: 10) {
                            ForEach(day.slots.prefix(6)) { slot in
                                SlotButton(slot: slot)
                            }
                        }
                    }
                }
            }
        }
    }

    private var privacyNote: some View {
        Label("Processed locally on this iPhone", systemImage: "lock.fill")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 4)
    }
}

private struct GoogleCalendarSetupView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 22) {
                Image(systemName: "calendar.badge.plus")
                    .font(.system(size: 42))
                    .foregroundStyle(.indigo)
                Text("Connect Google Calendar")
                    .font(.largeTitle.bold())
                Text("Availability already works through calendars on your iPhone. Google access is only needed to create a calendar event and Google Meet link after your friend confirms.")
                    .foregroundStyle(.secondary)
                Label("You’ll sign in on Google’s own consent screen.", systemImage: "safari")
                Label("FindTime will request calendar-event access, not your messages.", systemImage: "lock.shield")
                Label("Your Google OAuth client still needs to be configured before this button can go live.", systemImage: "wrench.and.screwdriver")
                Spacer()
                Button("Google setup not configured yet") {}
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                    .disabled(true)
                    .frame(maxWidth: .infinity)
            }
            .padding(24)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct SlotButton: View {
    let slot: AvailableSlot

    var body: some View {
        Button(action: {}) {
            VStack(spacing: 3) {
                Text(slot.start.formatted(date: .omitted, time: .shortened)).font(.headline)
                Text("to \(slot.end.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(.indigo.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

private extension View {
    func cardStyle() -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }
}

#Preview {
    ContentView()
}
