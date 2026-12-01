import Foundation

struct QuickAddSnapshot: Codable {
    let label: String
    let amount: String
    let expiresAt: Int64?

    private static let group = "group.com.apsarawallet.app.widgets"

    var expiration: Date? {
        expiresAt.map { Date(timeIntervalSince1970: Double($0) / 1_000) }
    }

    static func read() -> QuickAddSnapshot? {
        guard let url = try? snapshotURL(),
              let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(Self.self, from: data),
              snapshot.expiration.map({ $0 > .now }) ?? true else {
            return nil
        }
        return snapshot
    }

    static func write(_ snapshot: QuickAddSnapshot?) throws {
        let url = try snapshotURL()
        if let snapshot {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try JSONEncoder().encode(snapshot).write(
                to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } else {
            do {
                try FileManager.default.removeItem(at: url)
            } catch CocoaError.fileNoSuchFile {
                // The widget is already clear.
            }
        }
    }

    private static func snapshotURL() throws -> URL {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: group
        ) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return container.appendingPathComponent("Library/Caches/quick-add-amount.json")
    }
}
