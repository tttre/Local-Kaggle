import Foundation

struct Entry: Codable {
    let date: Date
    let profile: String
    let draft: String
    let prompt: String
    func matches(_ term: String) -> Bool {
        term.isEmpty || [draft, prompt, profile].contains { $0.localizedCaseInsensitiveContains(term) }
    }
}

// Single-user store. An opt-in history is separate from the profile library.
final class Library {
    let folder: URL
    let prefs: UserDefaults
    var profiles = Profile.defaults
    var entries = [Entry]()
    var warning: String?
    private let io = DispatchQueue(label: "local.promptkit.history", qos: .utility)
    var active: Profile { profiles.first { $0.id == prefs.string(forKey: "profile") } ?? profiles[0] }
    var remember: Bool {
        get { prefs.bool(forKey: "history") }
        set { prefs.set(newValue, forKey: "history") }
    }
    var authorized: Bool { prefs.bool(forKey: "openai-permission-v1") }
    var mode: Engine {
        get {
            let selected = Engine(rawValue: prefs.string(forKey: "engine") ?? "") ?? .hybrid
            return selected == .cloud && !authorized ? .hybrid : selected
        }
        set {
            prefs.set(newValue.rawValue, forKey: "engine")
            if newValue != .cloud { prefs.removeObject(forKey: "openai-permission-v1") }
        }
    }

    init(folder: URL = LocalWorker.weights.deletingLastPathComponent().deletingLastPathComponent(),
         prefs: UserDefaults = .standard) {
        self.folder = folder
        self.prefs = prefs
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            let url = folder.appendingPathComponent("Profiles.json")
            if FileManager.default.fileExists(atPath: url.path) {
                let loaded = try JSONDecoder().decode([Profile].self, from: Data(contentsOf: url))
                if !loaded.isEmpty { profiles = loaded.map(Profile.upgraded) }
            }
            let history = folder.appendingPathComponent("History.json")
            if FileManager.default.fileExists(atPath: history.path) {
                entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: history))
            }
        } catch { warning = "Couldn’t load local data. Check Application Support/PromptKit." }
    }

    func select(_ id: String) { prefs.set(id, forKey: "profile") }

    func save(_ profile: Profile) throws {
        guard !profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw RewriteError("Choose a profile name.")
        }
        guard !profiles.contains(where: { $0.id != profile.id && $0.name.caseInsensitiveCompare(profile.name) == .orderedSame }) else {
            throw RewriteError("That name is already in use.")
        }
        var updated = profiles
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) { updated[index] = profile }
        else { updated.append(profile) }
        try writeProfiles(updated)
        select(profile.id)
    }

    func remove(_ id: String) throws {
        guard !Profile.defaults.contains(where: { $0.id == id }) else { return }
        let remaining = profiles.filter { $0.id != id }
        guard !remaining.isEmpty else { return }
        try writeProfiles(remaining)
        select(remaining[0].id)
    }

    private func writeProfiles(_ values: [Profile]) throws {
        try JSONEncoder().encode(values).write(to: folder.appendingPathComponent("Profiles.json"), options: .atomic)
        profiles = values
    }

    func record(_ item: Entry) {
        guard remember else { return }
        entries.insert(item, at: 0)
        if entries.count > 150 { entries.removeLast() }
        let snapshot = entries, url = folder.appendingPathComponent("History.json")
        io.async {
            do { try JSONEncoder().encode(snapshot).write(to: url, options: .atomic) }
            catch { DispatchQueue.main.async { self.warning = "Couldn’t save prompt history." } }
        }
    }

    func clearHistory() throws {
        let url = folder.appendingPathComponent("History.json")
        try io.sync {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        }
        entries.removeAll()
    }
    func flush() { io.sync {} }
}
