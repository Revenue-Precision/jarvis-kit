// What the app and the widget share: the Needs You list as the app last wrote it, and the presses the widget leaves
// for the app. Both live in the app group's folder (~/Library/Group Containers/<team>.com.jarvis.widgets), the one
// place a sandboxed widget and the app can both reach.
//   needs.json     {count, items:[{id, kind, title, detail, source, age, section, actions:[{key,label,primary}]}], written}
//   presses/*.json {id, key}   one file per button pressed in the widget; the app runs it and deletes the file
import Foundation

struct NeedAction: Codable, Hashable {
    var key: String
    var label: String
    var primary: Bool?
}

struct NeedItem: Codable, Hashable, Identifiable {
    var id: String
    var kind: String?
    var title: String
    var detail: String?
    var source: String?
    var age: String?
    var section: String?
    var actions: [NeedAction]?

    var waits: Bool { section == "wait" }
    var main: NeedAction? { actions?.first(where: { $0.primary == true }) ?? actions?.first }
}

struct Needs: Codable, Hashable {
    var count: Int
    var items: [NeedItem]
    var written: Double?   // seconds since 1970, set by the app

    static let empty = Needs(count: 0, items: [], written: nil)
}

struct Press: Codable {
    var id: String
    var key: String
}

enum Store {
    static let kind = "JarvisNeeds"

    static var group: String { Bundle.main.object(forInfoDictionaryKey: "JarvisGroup") as? String ?? "" }

    static var folder: URL? {
        guard !group.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }

    static var needsFile: URL? { folder?.appendingPathComponent("needs.json") }

    static var presses: URL? {
        guard let dir = folder?.appendingPathComponent("presses", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func read() -> Needs? {
        guard let file = needsFile, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Needs.self, from: data)
    }

    static func write(_ needs: Needs) {
        guard let file = needsFile, let data = try? JSONEncoder().encode(needs) else { return }
        try? data.write(to: file, options: .atomic)
    }

    // The widget's side of a press: leave it for the app, and take the item off the list now so the click shows at
    // once. If the answer didn't take, the app's next list brings it back (the tray does the same).
    static func press(id: String, key: String) {
        guard let dir = presses, let data = try? JSONEncoder().encode(Press(id: id, key: key)) else { return }
        try? data.write(to: dir.appendingPathComponent(UUID().uuidString + ".json"), options: .atomic)
        guard var needs = read(), needs.items.contains(where: { $0.id == id }) else { return }
        needs.items.removeAll { $0.id == id }
        needs.count = max(0, needs.count - 1)
        write(needs)
    }
}
