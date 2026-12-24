// Finds the Claude Code sessions of this Mac: the open ones (Claude Code keeps a small file for each) and the recent ones.
// Read only. Nothing leaves the computer.
import Foundation

struct Session: Identifiable, Equatable {
    var id, title, folder, app: String  // folder: full path
    var date: Date
    var mode = ""
    var isOpen = false, isBusy = false
    var goesOn = false  // your turn, while tasks go on in the background
    var asks = false  // stopped on a question or a permission
    var turns = 0  // how many answers of Claude have come to their end
    var pid: Int32 = 0
}

enum Paths {
    static let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PIAF_HOME"] ?? NSHomeDirectory())
    static let claude = home.appendingPathComponent(".claude")
    static let inbox = home.appendingPathComponent("Library/Application Support/Piaf/inbox")
}

enum Sessions {
    private struct Known { var date: Date; var title, folder, source, mode: String; var end: UInt64 = 0, over = false, turns = 0, last = "" }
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
                               app: source.contains("desktop") ? "Claude" : source.contains("vscode") ? "VS Code" : source.hasPrefix("sdk") ? "Piaf" : "Terminal", date: d, mode: k.mode, isOpen: o != nil, isBusy: o?["status"] as? String == "busy" && !k.over, goesOn: o?["status"] as? String == "busy" && k.over, asks: !["busy", "idle", nil].contains(o?["status"] as? String), turns: k.turns, pid: Int32(o?["pid"] as? Int ?? 0)))
        }
        return out.sorted { ($0.isOpen ? 1 : 0, $0.date) > ($1.isOpen ? 1 : 0, $1.date) }
    }

    /// The title, folder and origin, and whether Claude has finished its turn: Claude Code says « busy » as long as a task runs in the background, even when the answer is there
    /// and it is your turn. Read at the end of the file (and at its start when the end does not say); then only the new lines.
    private static func describe(_ f: URL, _ d: Date, before: Known?) -> Known {
        var k = before ?? Known(date: d, title: "", folder: "", source: "", mode: ""); k.date = d
        guard let h = try? FileHandle(forReadingFrom: f) else { return k }
        defer { try? h.close() }
        let end = (try? h.seekToEnd()) ?? 0
        func part(_ from: UInt64, _ n: Int) -> Data { try? h.seek(toOffset: from); return (try? h.read(upToCount: n)) ?? Data() }
        let known = k.end > 0 && k.end <= end, from = known ? k.end : end > 600_000 ? end - 600_000 : 0, new = part(from, Int(end - from))
        if let n = new.lastIndex(of: 10) { k.end = from + UInt64(new.distance(from: new.startIndex, to: n)) + 1; read(new[..<n], &k) }
        if !known, from > 0, k.title.isEmpty || k.source.hasPrefix("sdk") {
            var s = Known(date: d, title: k.title, folder: k.folder, source: "", mode: ""); read(part(0, 600_000), &s)
            if k.title.isEmpty { k.title = s.title }; if k.folder.isEmpty { k.folder = s.folder }; if !s.source.isEmpty { k.source = s.source }
        }
        return k
    }
    private static func read(_ d: Data, _ k: inout Known) {
        for line in d.split(separator: 10) {
            guard line.count < 60_000 else {  // a picture, a long result: only its kind matters
                let head = String(decoding: line.prefix(600), as: UTF8.self); if head.contains("\"type\":\"user\""), !head.contains("\"isSidechain\":true") { k.over = false }; continue
            }
            guard let j = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
            k.folder = j["cwd"] as? String ?? k.folder; k.mode = j["permissionMode"] as? String ?? k.mode
            // a session continued by the bar itself (« sdk-cli ») is still the session of the person who opened it
            if let s = j["entrypoint"] as? String, k.source.isEmpty || !s.hasPrefix("sdk") { k.source = s }
            if let t = j["customTitle"] as? String ?? j["aiTitle"] as? String { k.title = t }
            guard j["isSidechain"] as? Bool != true, let kind = j["type"] as? String else { continue }  // a subagent: not this turn
            let m = j["message"] as? [String: Any]
            switch kind {
            case "user":
                let t = m?["content"] as? String ?? (m?["content"] as? [[String: Any]])?.first?["text"] as? String ?? ""
                if j["isMeta"] as? Bool == true || t.hasPrefix("<command-") || t.hasPrefix("<local-command") { continue }  // not a message to Claude
                k.over = t.hasPrefix("[Request interrupted")
            case "api-request", "call-started": k.over = false
            case "assistant":
                guard let r = m?["stop_reason"] as? String else { continue }; if ["tool_use", "pause_turn"].contains(r) { k.over = false; continue }
                guard ((m?["content"] as? [[String: Any]]) ?? []).contains(where: { $0["type"] as? String == "text" }) else { continue }  // still thinking
                let i = m?["id"] as? String ?? ""; if !k.over || i != k.last { k.turns += 1 }; k.over = true; k.last = i
            case "system": if ["stop_hook_summary", "turn_duration"].contains(j["subtype"] as? String) { if !k.over { k.turns += 1 }; k.over = true }
            default: break
            }
        }
    }
}
