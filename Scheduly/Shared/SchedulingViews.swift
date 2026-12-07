import EventKit
import SwiftUI
import UIKit

enum FindTimeStyle {
    static let accent = Color(red: 0.29, green: 0.31, blue: 0.85)
}

struct DayPicker: View {
    let days: [CalendarAvailabilityStore.SlotDay]
    @Binding var selected: Date
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(days) { day in
                    let active = Calendar.current.isDate(day.date, inSameDayAs: selected)
                    Button { selected = day.date } label: {
                        VStack(spacing: 7) {
                            Text(day.date.formatted(.dateTime.weekday(.abbreviated))).font(.caption.weight(.medium))
                            Text(day.date.formatted(.dateTime.day())).font(.title3.bold())
                            Circle().fill(day.slots.isEmpty ? Color.clear : (active ? .white : FindTimeStyle.accent)).frame(width: 4, height: 4)
                        }
                        .frame(width: 48).padding(.vertical, 10)
                        .foregroundStyle(active ? .white : .primary)
                        .background(active ? FindTimeStyle.accent : Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(day.title), \(day.slots.count) openings")
                    .accessibilityAddTraits(active ? [.isSelected] : [])
                    .accessibilityIdentifier("day-\(Calendar.current.component(.day, from: day.date))")
                }
            }.padding(.vertical, 2)
        }
    }
}

struct TimeSlotGrid: View {
    let slots: [AvailableSlot]
    let select: (AvailableSlot) -> Void
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 10)], spacing: 10) {
            ForEach(slots) { slot in
                Button { select(slot) } label: {
                    VStack(spacing: 4) {
                        Text(slot.start.formatted(date: .omitted, time: .shortened)).font(.headline)
                        Text("to \(slot.end.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(FindTimeStyle.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(FindTimeStyle.accent.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Available \(slot.start.formatted(date: .complete, time: .shortened)) to \(slot.end.formatted(date: .omitted, time: .shortened))")
                .accessibilityIdentifier("slot-\(Int(slot.start.timeIntervalSince1970))")
            }
        }
    }
}

struct ProposalSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: CalendarAvailabilityStore
    let proposal: MeetingProposal
    var insertDraft: ((MeetingProposal) -> Void)? = nil
    @State private var title = "Catch up"
    @State private var location = ""
    @State private var calendarID = ""
    @State private var copied = false
    @State private var saved = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(proposal.mode.title, systemImage: proposal.mode.icon).font(.subheadline).foregroundStyle(FindTimeStyle.accent)
                        Text(proposal.start.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())).font(.title2.bold())
                        Text("\(proposal.start.formatted(date: .omitted, time: .shortened)) – \(proposal.end.formatted(date: .omitted, time: .shortened))").font(.title3.weight(.medium))
                        Text("\(proposal.durationMinutes) minutes · \(TimeZone.current.abbreviation() ?? TimeZone.current.identifier)").font(.subheadline).foregroundStyle(.secondary)
                    }.padding(.vertical, 8)
                }
                Section("Your message") {
                    Text(proposal.draft()).textSelection(.enabled).padding(.vertical, 6).accessibilityIdentifier("proposalDraft")
                    if let insertDraft {
                        Button { insertDraft(proposal) } label: { Label("Use this message", systemImage: "message.fill") }.accessibilityIdentifier("insertDraftButton")
                    } else {
                        Button {
                            UIPasteboard.general.string = proposal.draft()
                            store.remember(proposal)
                            copied = true
                        } label: { Label(copied ? "Copied" : "Copy message", systemImage: copied ? "checkmark" : "doc.on.doc") }
                        .accessibilityIdentifier("copyDraftButton")
                        ShareLink(item: proposal.draft()) { Label("Share message", systemImage: "square.and.arrow.up") }.accessibilityIdentifier("shareDraftButton")
                    }
                }
                Section {
                    if saved {
                        Label(store.isDemo ? "Saved in your demo calendar" : "Added to your calendar", systemImage: "checkmark.circle.fill").foregroundStyle(.green).accessibilityIdentifier("saveSuccess")
                    } else {
                        TextField("Event title", text: $title).accessibilityIdentifier("eventTitleField")
                        TextField(proposal.mode == .virtual ? "Meeting link (optional)" : "Place (optional)", text: $location)
                            .textInputAutocapitalization(proposal.mode == .virtual ? .never : .sentences)
                            .autocorrectionDisabled(proposal.mode == .virtual).accessibilityIdentifier("eventLocationField")
                        if !store.isDemo && !store.writableCalendars.isEmpty {
                            Picker("Save to", selection: $calendarID) {
                                Text("Default calendar").tag("")
                                ForEach(store.writableCalendars, id: \.calendarIdentifier) { Text($0.title).tag($0.calendarIdentifier) }
                            }
                        }
                        Button {
                            do {
                                try store.save(proposal, title: title, location: location, calendarID: calendarID.isEmpty ? nil : calendarID)
                                saved = true
                            } catch { self.error = error.localizedDescription }
                        } label: {
                            Label(store.isDemo ? "Confirmed · save in demo" : "Confirmed · add to calendar", systemImage: "calendar.badge.plus").fontWeight(.semibold)
                        }.accessibilityIdentifier("confirmEventButton")
                    }
                    if let error { Text(error).font(.footnote).foregroundStyle(.red).accessibilityIdentifier("saveError") }
                } header: { Text("After they say yes") } footer: {
                    Text(store.isDemo ? "Demo events stay inside FindTime. Nothing is added to a real calendar." : "Save only after your friend confirms. Sending a proposal doesn’t book anything.")
                }
            }
            .navigationTitle(saved ? "You’re all set" : "Propose a time").navigationBarTitleDisplayMode(.inline).tint(FindTimeStyle.accent)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("proposalDoneButton") } }
        }.onAppear { store.remember(proposal) }
    }
}

struct SchedulingSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @ObservedObject var store: CalendarAvailabilityStore
    var body: some View {
        NavigationStack {
            Form {
                Section("Calendar") {
                    if store.isDemo {
                        Label("Sample calendar", systemImage: "sparkles").foregroundStyle(FindTimeStyle.accent)
                        Text("Try every step with sample busy times. Your real calendar stays untouched.").font(.footnote).foregroundStyle(.secondary)
                    } else if store.hasAccess {
                        Label("Calendars connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    if store.isDemo || !store.hasAccess {
                        Button("Connect my calendar") { Task { await store.requestAccess() } }.accessibilityIdentifier("connectCalendarButton")
                    }
                    if !store.isDemo { Button("Try the demo calendar") { store.useDemo() } }
                    if store.isDemo && store.hasAccess { Button("Use connected calendars") { store.useConnectedCalendars() } }
                    if store.state == .denied {
                        Button("Open calendar permissions") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                    }
                }
                if !store.isDemo && !store.calendars.isEmpty {
                    Section {
                        ForEach(store.calendars, id: \.calendarIdentifier) { calendar in
                            Toggle(calendar.title, isOn: Binding(
                                get: { store.selectedCalendarIDs.isEmpty || store.selectedCalendarIDs.contains(calendar.calendarIdentifier) },
                                set: { enabled in
                                    var selected = store.selectedCalendarIDs.isEmpty ? Set(store.calendars.map(\.calendarIdentifier)) : store.selectedCalendarIDs
                                    if enabled { selected.insert(calendar.calendarIdentifier) } else { selected.remove(calendar.calendarIdentifier) }
                                    if !selected.isEmpty { store.selectedCalendarIDs = selected; store.updatePreferences() }
                                }))
                        }
                    } header: { Text("Count as busy") } footer: { Text("Keep at least one calendar selected. Busy all-day events block the day; events marked free don’t block time.") }
                }
                Section("When you’re available") {
                    Picker("From", selection: $store.dayStartHour) {
                        ForEach(0..<store.dayEndHour, id: \.self) { Text(hourLabel($0)).tag($0) }
                    }.accessibilityIdentifier("dayStartPicker")
                    Picker("Until", selection: $store.dayEndHour) {
                        ForEach((store.dayStartHour + 1)...24, id: \.self) { Text(hourLabel($0)).tag($0) }
                    }.accessibilityIdentifier("dayEndPicker")
                    Picker("Buffer after events", selection: $store.bufferMinutes) {
                        ForEach([0, 5, 10, 15, 30], id: \.self) { Text($0 == 0 ? "None" : "\($0) minutes").tag($0) }
                    }.accessibilityIdentifier("bufferPicker")
                }
                Section("Using FindTime in iMessage") {
                    Text("Open a conversation, tap +, then More, and choose FindTime. Pick an opening to draft a text. You choose when to send it.")
                }
                Section("Google, Outlook & iCloud") {
                    Text("FindTime checks calendars already synced to your iPhone. Add your account in Settings → Apps → Calendar → Calendar Accounts.")
                    Text("For a video call, paste an existing meeting link when saving. Automatic Google Meet creation isn’t connected.").font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Label("Your calendar stays on this iPhone", systemImage: "lock.shield")
                    Text("No accounts, uploads, or chat-history access. Only the message you choose is shared.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Preferences").navigationBarTitleDisplayMode(.inline).tint(FindTimeStyle.accent)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onChange(of: store.dayStartHour) { _, _ in store.updatePreferences() }
            .onChange(of: store.dayEndHour) { _, _ in store.updatePreferences() }
            .onChange(of: store.bufferMinutes) { _, _ in store.updatePreferences() }
        }
    }
    private func hourLabel(_ hour: Int) -> String {
        if hour == 24 { return "Midnight" }
        return Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date())!.formatted(date: .omitted, time: .shortened)
    }
}
