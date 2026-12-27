import Foundation

/// Reads and writes the ledger file in the folder that the app and the widget share.
enum LedgerStore {
    static let addURL = URL(string: "dailycalc://add")!

    /// Nil when the app was signed without an App Group. The app still works then, but the widget can't see the numbers.
    static let sharedFolder: URL? = groupIDs.lazy
        .compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
        .first

    /// The group from the project first, then the ones in the signing profile.
    /// Services such as appdb sign the app again and may give the group another name.
    private static var groupIDs: [String] {
        let own = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String
        return [own].compactMap { $0 } + profileGroupIDs.sorted()
    }

    private static var profileGroupIDs: [String] {
        // The profile is a signed file with a readable property list inside.
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let list = try? PropertyListSerialization.propertyList(
                from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let entitlements = list["Entitlements"] as? [String: Any]
        else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }

    private static var privateFile: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ledger.json")
    }

    static var file: URL {
        sharedFolder?.appendingPathComponent("ledger.json") ?? privateFile
    }

    /// Returns nil when nothing has been saved yet. Throws when a file exists but can't be read,
    /// so the app never replaces real data with an empty start.
    static func load() throws -> Ledger? {
        if !FileManager.default.fileExists(atPath: file.path) {
            // An earlier install without an App Group kept the file privately. Bring it along.
            guard file != privateFile, FileManager.default.fileExists(atPath: privateFile.path) else { return nil }
            try FileManager.default.copyItem(at: privateFile, to: file)
        }
        return try JSONDecoder().decode(Ledger.self, from: Data(contentsOf: file))
    }

    static func save(_ ledger: Ledger) throws {
        // Readable while the phone is locked, so Apple Pay taps and the Lock Screen widget keep working.
        try JSONEncoder().encode(ledger)
            .write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func delete() throws {
        for url in Set([file, privateFile]) where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}
