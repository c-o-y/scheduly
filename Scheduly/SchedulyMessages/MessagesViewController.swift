import Messages
import SwiftUI
import UIKit

final class MessagesViewController: MSMessagesAppViewController {
    private var hostingController: UIHostingController<MessageAvailabilityView>?
    private let availabilityStore = MessageAvailabilityStore()

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        availabilityStore.load()
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        let rootView = MessageAvailabilityView(store: availabilityStore) { [weak self] slot, meetingMode in
            self?.draftMessage(for: slot, meetingMode: meetingMode)
        }
        let hostingController = UIHostingController(rootView: rootView)
        self.hostingController = hostingController

        addChild(hostingController)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hostingController.view)
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hostingController.didMove(toParent: self)
    }

    private func draftMessage(for slot: MessageSlot, meetingMode: MeetingMode) {
        let day = slot.start.formatted(.dateTime.weekday(.wide))
        let time = slot.start.formatted(date: .omitted, time: .shortened)
        let text: String
        switch meetingMode {
        case .inPerson:
            text = "Does \(day) at \(time) work in person?"
        case .virtual:
            text = "Does \(day) at \(time) work for a video call?"
        }
        activeConversation?.insertText(text) { [weak self] error in
            guard error == nil else { return }
            Task { @MainActor in self?.dismiss() }
        }
    }
}
