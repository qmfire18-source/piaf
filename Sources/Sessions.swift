// Finds the Claude Code sessions of this Mac: the open ones (Claude Code keeps a small file for each) and the recent ones.
// Read only. Nothing leaves the computer.
import Foundation

struct Session: Identifiable, Equatable {
    var id, title, folder, app: String  // folder: full path
    var date: Date
    var mode = ""
    var isOpen = false, isBusy = false
    var asks = false  // stopped on a question or a permission
    var since = 0.0  // when Claude Code last changed the state
    var pid: Int32 = 0
}

enum Paths {
    static let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PIAF_HOME"] ?? NSHomeDirectory())
    static let claude = home.appendingPathComponent(".claude")
    static let inbox = home.appendingPathComponent("Library/Application Support/Piaf/inbox")
}

enum Sessions {
    private struct Known { var date: Date; var title, folder, source, mode: String }
    private static var known: [String: Known] = [:]
    /// The sessions started from the bar, with the first words you wrote: Claude Code gives them no title.
    static var born: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "born") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "born") }
    }

    /// Open sessions first, then the ones used in the last 7 days, and always « keep ». Call it on one queue only.
    static func all(limit: Int = 14, keep: String = "") -> [Session] {
        let fm = FileManager.default, born = born
        var open: [String: [String: Any]] = [:]
        for f in (try? fm.contentsOfDirectory(at: Paths.claude.appendingPathComponent("sessions"), includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "json" {
            guard let d = try? Data(contentsOf: f), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let id = j["sessionId"] as? String,
                  j["entrypoint"] as? String != "sdk-cli", let pid = j["pid"] as? Int, kill(pid_t(pid), 0) == 0 else { continue }
            open[id] = j
        }
        var files: [(url: URL, date: Date)] = []
        for p in (try? fm.contentsOfDirectory(at: Paths.claude.appendingPathComponent("projects"), includingPropertiesForKeys: nil)) ?? [] where !p.lastPathComponent.contains("-private-tmp") {
            for f in (try? fm.contentsOfDirectory(at: p, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where f.pathExtension == "jsonl" {
                guard let d = try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { continue }
                let id = f.deletingPathExtension().lastPathComponent
                if open[id] != nil || id == keep || Date.now.timeIntervalSince(d) < 7 * 86400 { files.append((f, d)) }
            }
        }
        var out: [Session] = []
        for (f, d) in files.sorted(by: { $0.date > $1.date }) {
            let id = f.deletingPathExtension().lastPathComponent, o = open[id]
            if o == nil, out.count >= limit, id != keep { continue }
            if known[id]?.date != d { known[id] = describe(f, d, before: known[id]) }
            guard let k = known[id] else { continue }
            if o == nil, born[id] == nil, k.title.isEmpty || k.source.hasPrefix("sdk") || k.source == "cli-print" { continue }  // started by a program, not by a person
            let source = o?["entrypoint"] as? String ?? k.source
            out.append(Session(id: id, title: o?["name"] as? String ?? (k.title.isEmpty ? born[id] ?? T("Untitled", "Sans titre") : k.title), folder: o?["cwd"] as? String ?? k.folder,
                               app: source.contains("desktop") ? "Claude" : source.contains("vscode") ? "VS Code" : source.hasPrefix("sdk") ? "Piaf" : "Terminal", date: d, mode: k.mode, isOpen: o != nil, isBusy: o?["status"] as? String == "busy", asks: !["busy", "idle", nil].contains(o?["status"] as? String), since: o?["statusUpdatedAt"] as? Double ?? 0, pid: Int32(o?["pid"] as? Int ?? 0)))
        }
        return out.sorted { ($0.isOpen ? 1 : 0, $0.date) > ($1.isOpen ? 1 : 0, $1.date) }
    }

    /// The title, folder and origin, read at the end of the file (or at its start when the end does not say).
    private static func describe(_ f: URL, _ d: Date, before: Known?) -> Known {
        var k = before ?? Known(date: d, title: "", folder: "", source: "", mode: ""); k.date = d
        guard let h = try? FileHandle(forReadingFrom: f) else { return k }
        defer { try? h.close() }
        let end = (try? h.seekToEnd()) ?? 0
        for start in [end > 600_000 ? end - 600_000 : 0, 0] {
            try? h.seek(toOffset: start); let part = (try? h.read(upToCount: 600_000)) ?? Data()
            for line in part.split(separator: 10) where line.count < 60_000 {
                guard let j = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
                k.folder = j["cwd"] as? String ?? k.folder; k.mode = j["permissionMode"] as? String ?? k.mode
                // a session continued by the bar itself (« sdk-cli ») is still the session of the person who opened it
                if let s = j["entrypoint"] as? String, k.source.isEmpty || !s.hasPrefix("sdk") { k.source = s }
                if let t = j["customTitle"] as? String ?? j["aiTitle"] as? String { k.title = t }
            }
            if !k.title.isEmpty && !k.source.hasPrefix("sdk") || start == 0 { break }
        }
        return k
    }
}
