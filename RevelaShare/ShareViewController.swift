import UIKit
import UniformTypeIdentifiers

/// The darkroom's night slot: media shared from any app is dropped into
/// the App Group inbox; the main app collects it into the Lab on next open.
final class ShareViewController: UIViewController {
    private let card = UIView()
    private let label = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.45)

        card.backgroundColor = UIColor(red: 0.13, green: 0.10, blue: 0.08, alpha: 1)
        card.layer.cornerRadius = 16
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        label.text = String(localized: "Dropping at the darkroom…",
                            comment: "Share extension card while shared photos are being copied in")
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
            label.text = String(localized: "The darkroom slot is jammed —\nreinstall Revela and try again.",
                                comment: "Share extension error: the shared App Group container is unavailable")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: nil)
            }
            return
        }

        let group = DispatchGroup()
        let counter = SavedCounter()
        // Named so the app's drain (which sorts by name) hands the negatives
        // over in the order they were shared.
        let batch = Int(Date().timeIntervalSince1970 * 1000)
        for (position, provider) in providers.enumerated() {
            let prefix = String(format: "%013ld-%03ld-", batch, position)
            group.enter()
            // The abstract "public.image" often fails to LOAD even when the
            // provider conforms to it — load the provider's own concrete
            // image type instead, with a data-representation fallback.
            let typeID = provider.registeredTypeIdentifiers.first {
                UTType($0)?.conforms(to: .image) == true
            } ?? UTType.image.identifier

            provider.loadFileRepresentation(forTypeIdentifier: typeID) { url, _ in
                if let url, (DarkroomSlot.fileSize(url) ?? 0) <= DarkroomSlot.maxHandOverBytes {
                    let ext = DarkroomSlot.safeExtension(url.pathExtension)
                    let dest = inbox.appendingPathComponent(prefix + UUID().uuidString + "." + ext)
                    if (try? FileManager.default.copyItem(at: url, to: dest)) != nil {
                        counter.increment()
                        group.leave()
                        return
                    }
                }
                // Fallback: raw bytes
                provider.loadDataRepresentation(forTypeIdentifier: typeID) { data, _ in
                    defer { group.leave() }
                    guard let data, data.count <= DarkroomSlot.maxHandOverBytes else { return }
                    let ext = DarkroomSlot.safeExtension(UTType(typeID)?.preferredFilenameExtension ?? "jpg")
                    let dest = inbox.appendingPathComponent(prefix + UUID().uuidString + "." + ext)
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
            label.text = count == 1
                ? String(localized: "One negative dropped at the darkroom.\n\nRevela develops it the moment\nyou open it.",
                         comment: "Share extension: one photo was handed to Revela")
                : String(localized: "\(count) negatives dropped at the darkroom.\n\nRevela develops them the moment\nyou open it.",
                         comment: "Share extension: several photos were handed to Revela (count is always 2 or more)")
            openHostApp()
        } else if hadImages {
            label.text = String(localized: "Couldn't carry those in —\ntry sharing them again.",
                                comment: "Share extension error: the shared photos could not be copied")
        } else {
            label.text = String(localized: "Nothing Revela can develop here.",
                                comment: "Share extension: nothing shareable (no images) was handed over")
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
        let url = DarkroomSlot.labURL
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

    /// The fallback must reach the UIApplication itself — performing
    /// `openURL:` on the first responder that merely answers the selector
    /// does nothing while looking like success.
    private func responderChainOpen(_ url: URL) {
        let selector = NSSelectorFromString("openURL:")
        var responder: UIResponder? = self
        while let current = responder {
            if let app = current as? UIApplication, app.responds(to: selector) {
                _ = app.perform(selector, with: url)
                return
            }
            responder = current.next
        }
    }

    static func inboxURL() -> URL? {
        guard let inbox = DarkroomSlot.sharedInbox() else { return nil }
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
