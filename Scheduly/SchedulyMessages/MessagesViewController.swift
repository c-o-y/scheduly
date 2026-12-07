import Messages
import SwiftUI
import UIKit

final class MessagesViewController: MSMessagesAppViewController {
    private var hostingController: UIHostingController<MessageAvailabilityView>?
    private let availabilityStore = CalendarAvailabilityStore()
    private var inserting = false

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        availabilityStore.refresh()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let rootView = MessageAvailabilityView(store: availabilityStore, selectSlot: { [weak self] proposal in
            self?.draftMessage(proposal)
        }, expand: { [weak self] in self?.requestPresentationStyle(.expanded) })
        let host = UIHostingController(rootView: rootView)
        hostingController = host
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)
    }

    private func draftMessage(_ proposal: MeetingProposal) {
        guard !inserting else { return }
        guard let conversation = activeConversation else {
            availabilityStore.errorMessage = "Open a Messages conversation, then choose FindTime again."
            return
        }
        inserting = true
        conversation.insertText(proposal.draft()) { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.inserting = false
                if let error { self.availabilityStore.errorMessage = error.localizedDescription; return }
                self.availabilityStore.remember(proposal)
                self.dismiss()
            }
        }
    }
}
