// Reads what was said in a session: your messages and Claude's, without the tool calls in between.
import Foundation

struct Message: Identifiable, Equatable { let id: String, mine: Bool, text: String, date: Date; var delivered = true, cut = false }

enum Transcript {
    private static var cache: [String: (end: UInt64, list: [Message])] = [:]
    private static let dates: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()

    static func file(_ id: String) -> URL? {
        let p = Paths.claude.appendingPathComponent("projects")
        return ((try? FileManager.default.contentsOfDirectory(at: p, includingPropertiesForKeys: nil)) ?? []).map { $0.appendingPathComponent(id + ".jsonl") }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// The last messages. After the first call, only the new lines of the file are read. Call it on one queue only.
    static func read(_ id: String, _ f: URL) -> [Message] {
        guard let h = try? FileHandle(forReadingFrom: f) else { return [] }
        defer { try? h.close() }
        let end = (try? h.seekToEnd()) ?? 0
        var list: [Message] = [], done: UInt64 = 0
        func lines(from: UInt64, cut: Bool) -> [Data] {
            try? h.seek(toOffset: from); let d = (try? h.read(upToCount: Int(end - from))) ?? Data()
            guard let n = d.lastIndex(of: 10) else { done = from; return [] }
            done = from + UInt64(d.distance(from: d.startIndex, to: n)) + 1
            return d[..<n].split(separator: 10).dropFirst(cut ? 1 : 0).map { Data($0) }
        }
        if let c = cache[id], c.end <= end { list = c.list; add(lines(from: c.end, cut: false), to: &list) } else {
            var back: UInt64 = 1_500_000  // tool results fill most of the file: go back until there is enough to read
            while true {
                list = []; let from = end > back ? end - back : 0; add(lines(from: from, cut: from > 0), to: &list)
                if list.count >= 24 || from == 0 || back > 30_000_000 { break }
                back *= 3
            }
        }
        list = Array(list.suffix(40)); cache[id] = (done, list)
        let sent = Mailbox.messages(id)
        return Array((list.map { unquoted($0, sent) } + sent).sorted { $0.date < $1.date }.suffix(40))
    }

    /// An answer begins with a copy of the message written here, for the window of the session, which does not show it. The bar does: it leaves the copy out.
    static func unquoted(_ m: Message, _ sent: [Message]) -> Message {
        guard !m.mine, m.text.hasPrefix(">") else { return m }
        func plain(_ t: String) -> String { String(t.lowercased().filter { $0.isLetter || $0.isNumber }.prefix(24)) }
        let lines = m.text.components(separatedBy: "\n"), quote = lines.prefix { $0.hasPrefix(">") }, start = plain(quote.joined())
        let rest = lines.dropFirst(quote.count).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !start.isEmpty, !rest.isEmpty, sent.contains(where: { plain($0.text) == start }) else { return m }
        return Message(id: m.id, mine: false, text: rest, date: m.date, delivered: m.delivered, cut: m.cut)
    }

    static func add(_ lines: [Data], to list: inout [Message]) {
        let notTyped = ["<", "[", "This session is being continued", "Tool loaded", "Base directory", "Caveat:", "Another Claude session"]
        for x in lines where x.count < 6_000_000 {
            guard let j = try? JSONSerialization.jsonObject(with: x) as? [String: Any], j["isSidechain"] as? Bool != true, j["isMeta"] as? Bool != true, let kind = j["type"] as? String else { continue }
            var parts: [String] = [], mine = true
            switch kind {
            case "queue-operation": if j["operation"] as? String == "enqueue", let c = j["content"] as? String { parts = [c] }
            case "attachment":  // typed while Claude was working
                guard let a = j["attachment"] as? [String: Any], a["type"] as? String == "queued_command" else { continue }
                parts = (a["prompt"] as? String).map { [$0] } ?? ((a["prompt"] as? [[String: Any]]) ?? []).compactMap { $0["text"] as? String }
            case "user", "assistant":
                guard let c = (j["message"] as? [String: Any])?["content"] else { continue }
                mine = kind == "user"
                // « updates » are the progress notes that Claude Code shows to the user
                parts = (c as? String).map { [$0] } ?? ((c as? [[String: Any]]) ?? []).compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : j["thinkingDisplay"] as? String == "updates" ? $0["thinking"] as? String : nil }
            default: continue
            }
            parts = parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { t in !t.isEmpty && !(mine && notTyped.contains { t.hasPrefix($0) }) }
            let t = parts.joined(separator: "\n")
            if t.isEmpty || list.suffix(12).contains(where: { $0.mine == mine && $0.text == t }) { continue }
            list.append(Message(id: j["uuid"] as? String ?? "\(j["timestamp"] ?? "")\(t.hashValue)", mine: mine, text: String(t.prefix(6000)), date: dates.date(from: j["timestamp"] as? String ?? "") ?? .distantPast, cut: t.count > 6000))
        }
    }
}

/// Messages on their way to a session. hook/piaf-hook.sh hands them to Claude Code, then moves them to « read ».
enum Mailbox {
    /// The hook of the app and what removes it, copied where settings.json points to, so that they outlive an update or a move of the app.
    static func prepare() {
        let fm = FileManager.default, d = Paths.inbox.deletingLastPathComponent()
        try? fm.createDirectory(at: Paths.inbox, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        for n in ["piaf-hook.sh", "settings.js"] {
            let to = d.appendingPathComponent(n)
            guard let from = Bundle.main.resourceURL?.appendingPathComponent(n), let new = try? Data(contentsOf: from), new != (try? Data(contentsOf: to)) else { continue }
            try? new.write(to: to, options: .atomic); try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: to.path)
        }
    }
    /// The hooks of this version are all there, the one that listens after an error included.
    static var isComplete: Bool {
        let s = (try? Data(contentsOf: Paths.claude.appendingPathComponent("settings.json"))).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        return ((s?["hooks"] as? [String: Any])?["StopFailure"]).map { "\($0)".contains("piaf-hook.sh") } ?? false
    }
    static var isOn: Bool { (try? String(contentsOf: Paths.claude.appendingPathComponent("settings.json"), encoding: .utf8))?.contains("piaf-hook.sh") ?? false }

    /// Is the hook of this session waiting for a message? It is, from the end of an answer until the next message.
    static func listens(_ id: String) -> Bool { (try? String(contentsOf: Paths.inbox.appendingPathComponent(id + "/.watch"), encoding: .utf8)).flatMap { pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines)) }.map { kill($0, 0) == 0 } ?? false }
    /// The messages that nobody took in ten seconds. Moving the file away first makes sure that the hook does not deliver it too.
    static func takeBack(_ id: String) -> [String] {
        messages(id).filter { !$0.delivered && $0.date < .now - 10 }.sorted { $0.date < $1.date }.compactMap { m in
            let f = Paths.inbox.appendingPathComponent(id + "/" + String(format: "%.3f", m.date.timeIntervalSince1970) + ".txt"), to = f.appendingPathExtension("back")
            guard (try? FileManager.default.moveItem(at: f, to: to)) != nil else { return nil }; try? FileManager.default.removeItem(at: to); return m.text
        }
    }

    static func post(_ text: String, to id: String) throws {
        let box = Paths.inbox.appendingPathComponent(id), name = String(format: "%.3f", Date.now.timeIntervalSince1970), tmp = box.appendingPathComponent("." + name)
        try FileManager.default.createDirectory(at: box, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try text.write(to: tmp, atomically: false, encoding: .utf8)
        try FileManager.default.moveItem(at: tmp, to: box.appendingPathComponent(name + ".txt"))  // seen only once complete
    }

    static func messages(_ id: String) -> [Message] {
        let box = Paths.inbox.appendingPathComponent(id)
        return [("read", true), ("", false)].flatMap { sub, delivered in
            ((try? FileManager.default.contentsOfDirectory(at: box.appendingPathComponent(sub), includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "txt" }.compactMap { f in
                guard let s = Double(f.deletingPathExtension().lastPathComponent), let t = try? String(contentsOf: f, encoding: .utf8) else { return nil }
                return Message(id: "m\(s)", mine: true, text: t, date: Date(timeIntervalSince1970: s), delivered: delivered)
            }
        }
    }
}

/// English, or French on a Mac in French.
let french = Locale.preferredLanguages.first?.hasPrefix("fr") ?? false
func T(_ en: String, _ fr: String) -> String { french ? fr : en }
