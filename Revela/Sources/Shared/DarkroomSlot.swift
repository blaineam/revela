import Foundation

/// The night slot between the share extension and the app: one App Group,
/// one inbox folder inside it, one door to knock on. Compiled into BOTH
/// targets (see project.yml), so the two sides can't drift apart.
enum DarkroomSlot {
    /// Must match `com.apple.security.application-groups` in both targets'
    /// entitlements (generated from project.yml).
    static let appGroupID = "group.com.blaineam.revela"

    static let inboxFolderName = "DarkroomInbox"

    /// The app's URL scheme (CFBundleURLTypes in project.yml).
    static let urlScheme = "revela"

    /// revela://lab — the extension knocks here after a drop-off.
    static let labURL = URL(string: "\(urlScheme)://lab")!

    /// Largest single hand-over either side will load into memory (bytes).
    /// A hostile or broken sender must not be able to jetsam the app by
    /// dropping an enormous file into the inbox or the URL handler.
    static let maxHandOverBytes = 200 * 1024 * 1024

    /// A filename extension that is safe to append to a path: short and
    /// strictly alphanumeric, otherwise the fallback.
    static func safeExtension(_ raw: String, fallback: String = "jpg") -> String {
        let ok = !raw.isEmpty && raw.count <= 8
            && raw.unicodeScalars.allSatisfy { $0.isASCII && CharacterSet.alphanumerics.contains($0) }
        return ok ? raw.lowercased() : fallback
    }

    /// File size in bytes, or nil when unreadable.
    static func fileSize(_ url: URL) -> Int? {
        (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
    }

    /// The inbox inside a given App Group container.
    static func inbox(in container: URL) -> URL {
        container.appendingPathComponent(inboxFolderName, isDirectory: true)
    }

    /// The inbox in this process's App Group container, or nil when the
    /// group isn't in the signed entitlements.
    static func sharedInbox(fileManager: FileManager = .default) -> URL? {
        fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
            .map(inbox(in:))
    }
}
