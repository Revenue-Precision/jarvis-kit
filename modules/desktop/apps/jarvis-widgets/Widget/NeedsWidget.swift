// The Needs You widget: what is waiting on you, with each item's main button. It only shows what the app wrote
// (Shared/Store.swift) and decides nothing: a press is left for the app, which runs `jarvis-needs act <id> <key>`.
//   small    how many, and the first one
//   medium   the first three, each with its main button
//   large    the first six, each with its main button and Dismiss
// A click on a row (not on its button) opens where that item lives in Jarvis Chat: a session's conversation, an
// agent's chat, a chat that carries on from a report. A click anywhere else opens Jarvis Chat's For You view.
// The app does the opening (`jarvis-needs show`); the widget only says which row.
import AppIntents
import SwiftUI
import WidgetKit

struct PressIntent: AppIntent {
    static var title: LocalizedStringResource = "Answer a Needs You item"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Item") var item: String
    @Parameter(title: "Button") var key: String

    init() {}
    init(item: String, key: String) { self.item = item; self.key = key }

    func perform() async throws -> some IntentResult {
        Store.press(id: item, key: key)
        return .result()
    }
}

struct NeedsEntry: TimelineEntry {
    let date: Date
    let needs: Needs?
}

struct NeedsProvider: TimelineProvider {
    static let sample = Needs(count: 2, items: [
        NeedItem(id: "a", kind: "approval", title: "Send the weekly report?", detail: nil, source: "day wrap", age: "2m",
                 section: "wait", actions: [NeedAction(key: "approve", label: "Approve", primary: true)]),
        NeedItem(id: "b", kind: "session", title: "A session has a question", detail: nil, source: "jarvis-kit", age: "9m",
                 section: "wait", actions: [NeedAction(key: "open", label: "Open", primary: true)]),
        NeedItem(id: "c", kind: "job", title: "Research finished", detail: nil, source: "jobs", age: "1h",
                 section: "update", actions: [NeedAction(key: "read", label: "Read", primary: true)]),
    ], written: nil)

    func placeholder(in context: Context) -> NeedsEntry { NeedsEntry(date: .now, needs: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (NeedsEntry) -> Void) {
        completion(NeedsEntry(date: .now, needs: context.isPreview ? Self.sample : Store.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NeedsEntry>) -> Void) {
        // the app reloads the widget whenever the list changes; this is only the fallback
        completion(Timeline(entries: [NeedsEntry(date: .now, needs: Store.read())], policy: .after(.now + 900)))
    }
}

private let orange = Color(red: 1.0, green: 0.62, blue: 0.27)

struct NeedsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NeedsEntry

    private var needs: Needs { entry.needs ?? .empty }
    private var rows: Int { family == .systemLarge ? 6 : family == .systemMedium ? 3 : 1 }
    // nothing written for 10 minutes: the app isn't running, so say so instead of showing an old list as current
    private var stale: Bool {
        guard let written = entry.needs?.written else { return true }
        return entry.date.timeIntervalSince1970 - written > 600
    }

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
            header
            if entry.needs == nil || stale {
                note(entry.needs == nil ? "Waiting for Jarvis" : "Not updating", "Run: jarvis-widgets status")
            } else if needs.items.isEmpty {
                note("Nothing needs you", nil)
            } else {
                ForEach(needs.items.prefix(rows)) { row($0) }
                if needs.items.count > rows && family != .systemSmall {
                    Text("\(needs.items.count - rows) more").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // a click that isn't on a button or a row. The small widget has no rows to click: it opens its one item.
        .widgetURL(family == .systemSmall && !stale ? needs.items.first.map(place) ?? home : home)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("Needs you").font(.headline)
            Spacer(minLength: 0)
            if needs.count > 0 && !stale {
                Text("\(needs.count)").font(.headline).monospacedDigit().foregroundStyle(orange)
            }
        }
    }

    private func note(_ title: String, _ hint: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            if let hint { Text(hint).font(.caption2).foregroundStyle(.tertiary) }
        }
    }

    private var home: URL { URL(string: "jarvis-widgets://show")! }

    private func place(_ item: NeedItem) -> URL {
        var parts = URLComponents(string: "jarvis-widgets://show")!
        parts.queryItems = [URLQueryItem(name: "id", value: item.id)]
        return parts.url ?? home
    }

    private func row(_ item: NeedItem) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Link(destination: place(item)) {
                HStack(alignment: .center, spacing: 8) {
                    Circle().fill(item.waits ? orange : Color.secondary.opacity(0.4)).frame(width: 6, height: 6)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title).font(.subheadline).lineLimit(family == .systemSmall ? 3 : 1)
                        Text([item.source, item.age].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Open in Jarvis Chat: \(item.title)")
            if family != .systemSmall, let main = item.main {
                Button(intent: PressIntent(item: item.id, key: main.key)) {
                    Text(main.label).font(.caption).lineLimit(1)
                }
                .buttonStyle(.bordered).controlSize(.small).tint(item.waits ? orange : nil)
                .accessibilityLabel("\(main.label): \(item.title)")
            }
            if family == .systemLarge, item.main?.key != "dismiss", item.actions?.contains(where: { $0.key == "dismiss" }) == true {
                // a plain ✕: an SF Symbol in a borderless button is drawn as a grey square while the desktop is faded
                Button(intent: PressIntent(item: item.id, key: "dismiss")) {
                    Text("✕").font(.caption).foregroundStyle(.secondary).frame(width: 18, height: 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Dismiss: \(item.title)")
            }
        }
    }
}

struct NeedsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Store.kind, provider: NeedsProvider()) { entry in
            NeedsView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Needs You")
        .description("What is waiting on you in Jarvis, with its buttons.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct JarvisWidgetBundle: WidgetBundle {
    var body: some Widget { NeedsWidget() }
}
