import UIKit
import UniformTypeIdentifiers

/// The darkroom's night slot: media shared from any app is dropped into
/// the App Group inbox; the main app collects it into the Lab on next open.
final class ShareViewController: UIViewController {
    private static let groupID = "group.com.blaineam.revela"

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
            finish(count: 0, hadImages: false); return
        }
        let providers = items.flatMap { $0.attachments ?? [] }
            .filter { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        guard !providers.isEmpty else { finish(count: 0, hadImages: false); return }
        guard let inbox = Self.inboxURL() else {
            label.text = "The darkroom slot is jammed —\nreinstall Revela and try again."
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: nil)
            }
            return
        }

        let group = DispatchGroup()
        let counter = SavedCounter()
        for provider in providers {
            group.enter()
            // The abstract "public.image" often fails to LOAD even when the
            // provider conforms to it — load the provider's own concrete
            // image type instead, with a data-representation fallback.
            let typeID = provider.registeredTypeIdentifiers.first {
                UTType($0)?.conforms(to: .image) == true
            } ?? UTType.image.identifier

            provider.loadFileRepresentation(forTypeIdentifier: typeID) { url, _ in
                if let url {
                    let ext = url.pathExtension.isEmpty ? "jpg" : url.pathExtension
                    let dest = inbox.appendingPathComponent(UUID().uuidString + "." + ext)
                    if (try? FileManager.default.copyItem(at: url, to: dest)) != nil {
                        counter.increment()
                        group.leave()
                        return
                    }
                }
                // Fallback: raw bytes
                provider.loadDataRepresentation(forTypeIdentifier: typeID) { data, _ in
                    defer { group.leave() }
                    guard let data else { return }
                    let ext = UTType(typeID)?.preferredFilenameExtension ?? "jpg"
                    let dest = inbox.appendingPathComponent(UUID().uuidString + "." + ext)
                    if (try? data.write(to: dest)) != nil {
                        counter.increment()
                    }
                }
            }
        }
        group.notify(queue: .main) { [weak self] in
            self?.finish(count: counter.value, hadImages: true)
        }
    }

    private func finish(count: Int, hadImages: Bool) {
        if count > 0 {
            label.text = "\(count == 1 ? "One negative" : "\(count) negatives") dropped at the darkroom.\n\nRevela develops them the moment\nyou open it."
            openHostApp()
        } else if hadImages {
            label.text = "Couldn't carry those in —\ntry sharing them again."
        } else {
            label.text = "Nothing Revela can develop here."
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }

    /// Best effort to walk the user straight into the darkroom. Share
    /// extensions have no sanctioned way to launch their app — try the
    /// context first (some hosts honor it), then the responder-chain door.
    /// If neither works, the card already told them the negatives are safe.
    private func openHostApp() {
        guard let url = URL(string: "revela://lab") else { return }
        if let context = extensionContext {
            context.open(url) { [weak self] opened in
                if !opened {
                    DispatchQueue.main.async { self?.responderChainOpen(url) }
                }
            }
        } else {
            responderChainOpen(url)
        }
    }

    private func responderChainOpen(_ url: URL) {
        let selector = NSSelectorFromString("openURL:")
        var responder: UIResponder? = self
        while let current = responder {
            if current.responds(to: selector) {
                current.perform(selector, with: url)
                return
            }
            responder = current.next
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


/// Thread-safe tally for the concurrent provider loads.
private final class SavedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int { lock.lock(); defer { lock.unlock() }; return count }
    func increment() { lock.lock(); count += 1; lock.unlock() }
}
