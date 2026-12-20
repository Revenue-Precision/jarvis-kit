// Jarvis Widgets, the app: it has no window and no Dock icon. It keeps the widget's copy of the Needs You list fresh
// and runs the buttons pressed in the widget. The widget is sandboxed and can run nothing itself, so:
//   the list     `jarvis-needs list --json`, written to the shared folder (Shared/Store.swift) whenever Jarvis's state
//                folders change, and once a minute for what has no file to watch (jobs, pull requests): the same
//                rhythm as the Needs You tray. The widget is reloaded only when the list is different.
//   a press      a file the widget leaves in presses/: run as `jarvis-needs act <id> <key>`, but only for an item and a
//                button that are on the list the app last wrote, so the folder can't be used to run anything else.
//   a click      on a row, or on the widget itself: macOS opens the app with jarvis-widgets://show?id=<item>. The
//                app runs `jarvis-needs show <id>`, which opens where that item lives in Jarvis Chat (a session's
//                conversation, an agent's chat, a report) and changes nothing; without an item, the For You view.
// `jarvis-widgets` starts it (a LaunchAgent keeps it running) and says whether it is working.
import AppKit
import WidgetKit

let home = FileManager.default.homeDirectoryForCurrentUser
let needsCommand = home.appendingPathComponent(".local/bin/jarvis-needs").path
let stateDir = home.appendingPathComponent(".local/state/jarvis")
let work = DispatchQueue(label: "com.jarvis.widgets.work")

func log(_ text: String) { FileHandle.standardError.write(Data(("jarvis-widgets: " + text + "\n").utf8)) }

// Runs jarvis-needs and gives back what it printed; nil when it failed or took longer than half a minute.
func needsCommandRun(_ args: [String]) -> Data? {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: needsCommand)
    task.arguments = args
    var env = ProcessInfo.processInfo.environment
    env["PATH"] = "\(home.path)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    task.environment = env
    let out = Pipe()
    task.standardOutput = out
    task.standardError = FileHandle.nullDevice
    do { try task.run() } catch { log("can't run \(needsCommand): \(error.localizedDescription)"); return nil }
    let timeout = DispatchWorkItem { if task.isRunning { task.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: timeout)
    let data = out.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    timeout.cancel()
    return task.terminationStatus == 0 ? data : nil
}

var shown: Needs?   // the list as last written, without its time

func refresh() {
    guard let data = needsCommandRun(["list", "--json"]), var needs = try? JSONDecoder().decode(Needs.self, from: data) else { return }
    needs.written = nil
    // the widget takes a pressed item off its copy at once, so compare with the file too, not only with memory
    var onDisk = Store.read(); onDisk?.written = nil
    let changed = needs != shown || needs != onDisk
    shown = needs
    needs.written = Date().timeIntervalSince1970
    Store.write(needs)
    if changed { WidgetCenter.shared.reloadTimelines(ofKind: Store.kind) }
}

// Runs what was pressed in the widget (usually nothing), then fetches the list.
func runPresses() {
    let files = Store.presses.flatMap { try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) } ?? []
    for file in files {
        defer { try? FileManager.default.removeItem(at: file) }
        guard let data = try? Data(contentsOf: file), let press = try? JSONDecoder().decode(Press.self, from: data) else { continue }
        guard let item = shown?.items.first(where: { $0.id == press.id }),
              item.actions?.contains(where: { $0.key == press.key }) == true else {
            log("ignored a press that isn't on the list: \(press.id) \(press.key)"); continue
        }
        if needsCommandRun(["act", press.id, press.key]) == nil { log("jarvis-needs act \(press.id) \(press.key) failed") }
    }
    refresh()
}

// One call a moment after a folder changes, however many files changed in it.
final class Watcher {
    private var sources: [DispatchSourceFileSystemObject] = []
    private var pending = false

    init(_ dirs: [URL], _ then: @escaping () -> Void) {
        for dir in dirs {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let fd = open(dir.path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: work)
            source.setEventHandler { [weak self] in
                guard let self, !self.pending else { return }
                self.pending = true
                work.asyncAfter(deadline: .now() + 0.6) { self.pending = false; then() }
            }
            source.setCancelHandler { close(fd) }
            source.resume()
            sources.append(source)
        }
    }
}

guard Store.folder != nil else { log("no shared folder (app group \(Store.group)): the app isn't signed as built"); exit(1) }

let stateWatcher = Watcher(["notify", "sessions", "needs", "permissions"].map { stateDir.appendingPathComponent($0) }, refresh)
let pressWatcher = Watcher([Store.presses].compactMap { $0 }, runPresses)
let timer = DispatchSource.makeTimerSource(queue: work)
timer.schedule(deadline: .now() + 60, repeating: 60)
timer.setEventHandler { runPresses() }   // also picks up a press whose folder event was missed
timer.resume()
work.async { runPresses() }

// macOS "opens" the app for a click on the widget that isn't on a button: with the row's URL, or as a plain reopen.
// The app has no window of its own, so it shows where the click points: the item's place in Jarvis Chat.
final class Clicks: NSObject, NSApplicationDelegate {
    private var last = Date.distantPast
    private func show(_ id: String?) {
        guard Date().timeIntervalSince(last) > 1 else { return }   // one click can arrive as both a URL and a reopen
        last = Date()
        work.async {
            // only an item that is on the list the app last wrote; anything else opens the For You view
            let known = id.flatMap { id in shown?.items.contains(where: { $0.id == id }) == true ? id : nil }
            if needsCommandRun(["show"] + (known.map { [$0] } ?? [])) == nil { log("jarvis-needs show failed") }
        }
    }
    func application(_ application: NSApplication, open urls: [URL]) {
        let id = urls.first.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?
            .queryItems?.first(where: { $0.name == "id" })?.value
        show(id)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { show(nil); return false }
}

let app = NSApplication.shared
let clicks = Clicks()
app.delegate = clicks
app.setActivationPolicy(.accessory)
app.run()
