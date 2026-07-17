import UIKit
import UniformTypeIdentifiers

/// The darkroom's night slot: media shared from any app is dropped into
/// the App Group inbox; the main app collects it into the Lab on next open.
final class ShareViewController: UIViewController {
    private static let groupID = "group.blainemiller.revela"

    private let card = UIView()
    private let label = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.45)

        card.backgroundColor = UIColor(red: 0.13, green: 0.10, blue: 0.08, alpha: 1)
        card.layer.cornerRadius = 16
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        label.text = "Dropping at the darkroom…"
        label.textColor = UIColor(red: 0.94, green: 0.91, blue: 0.84, alpha: 1)
        label.font = UIFont(name: "Courier", size: 15) ?? .systemFont(ofSize: 15)
        label.numberOfLines = 0
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(label)

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 270),
            label.topAnchor.constraint(equalTo: card.topAnchor, constant: 24),
            label.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24),
            label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
        ])

        ingest()
    }

    private func ingest() {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            finish(count: 0); return
        }
        let providers = items.flatMap { $0.attachments ?? [] }
            .filter { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        guard !providers.isEmpty,
              let inbox = Self.inboxURL() else { finish(count: 0); return }

        let group = DispatchGroup()
        var saved = 0
        for provider in providers {
            group.enter()
            provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                defer { group.leave() }
                guard let url else { return }
                let dest = inbox.appendingPathComponent(
                    UUID().uuidString + "." + (url.pathExtension.isEmpty ? "jpg" : url.pathExtension))
                if (try? FileManager.default.copyItem(at: url, to: dest)) != nil {
                    saved += 1
                }
            }
        }
        group.notify(queue: .main) { [weak self] in
            self?.finish(count: saved)
        }
    }

    private func finish(count: Int) {
        label.text = count > 0
            ? "\(count == 1 ? "One negative" : "\(count) negatives") at the darkroom.\nOpen Revela to develop."
            : "Nothing Revela can develop here."
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }

    static func inboxURL() -> URL? {
        guard let container = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: groupID) else { return nil }
        let inbox = container.appendingPathComponent("DarkroomInbox", isDirectory: true)
        try? FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        return inbox
    }
}
