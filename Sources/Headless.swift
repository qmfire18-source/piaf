// When the session is closed (VS Code too), the bar continues it with Claude Code's own command: claude --print --resume <session>.
// The answer is written in the same session: you find it there when you open it again.
import Foundation

enum Headless {
    struct Failure: LocalizedError { let text: String; var errorDescription: String? { text } }

    /// The claude command: installed for the terminal, or the copy inside the VS Code extension. Looked for again as long as it is missing.
    static var command: String? { if found == nil { found = search() }; return found }
    private static var found: String?
    private static func search() -> String? {
        let h = Paths.home.path, fm = FileManager.default
        let ext = [".vscode", ".vscode-insiders", ".cursor", ".windsurf"].flatMap { d -> [String] in
            let p = "\(h)/\(d)/extensions"
            return ((try? fm.contentsOfDirectory(atPath: p)) ?? []).filter { $0.hasPrefix("anthropic.claude-code-") }.sorted { $0.compare($1, options: .numeric) == .orderedDescending }.map { "\(p)/\($0)/resources/native-binary/claude" }
        }
        return ([ProcessInfo.processInfo.environment["PIAF_CLAUDE"] ?? "", "\(h)/.local/bin/claude", "\(h)/.claude/local/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "\(h)/.npm-global/bin/claude"] + ext).first { fm.isExecutableFile(atPath: $0) }
    }
    struct Answer { let id: String, refused: Bool }  // refused: Claude needed a permission that nobody could give

    /// Runs one message to its end, in a session that exists or in a new one with this id. It keeps the permission mode the session had, never « bypassPermissions ».
    @discardableResult static func run(_ text: String, session: String, new: Bool, folder: String, mode: String, done: @escaping (Result<Answer, Error>) -> Void) -> Process? {
        guard let c = command else { done(.failure(Failure(text: T("Claude Code was not found on this Mac.", "Claude Code est introuvable sur ce Mac.")))); return nil }
        let p = Process(), input = Pipe(), output = Pipe(); p.executableURL = URL(fileURLWithPath: c)
        p.arguments = ["--print", "--output-format", "json", new ? "--session-id" : "--resume", session] + (["acceptEdits", "auto", "plan"].contains(mode) ? ["--permission-mode", mode] : [])
        p.currentDirectoryURL = FileManager.default.fileExists(atPath: folder) ? URL(fileURLWithPath: folder) : Paths.home
        var e = ProcessInfo.processInfo.environment; e["PIAF"] = "1"; e["PATH"] = "\(URL(fileURLWithPath: c).deletingLastPathComponent().path):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        for k in e.keys where k == "CLAUDECODE" || k.hasPrefix("CLAUDE_CODE_") { e[k] = nil }
        p.environment = e; p.standardInput = input; p.standardOutput = output; p.standardError = FileHandle.nullDevice
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try p.run(); input.fileHandleForWriting.write(Data(text.utf8)); try? input.fileHandleForWriting.close()
                let d = output.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
                guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let id = j["session_id"] as? String else { throw Failure(text: T("Claude Code stopped before answering.", "Claude Code s'est arrêté avant de répondre.")) }
                if j["is_error"] as? Bool == true { throw Failure(text: j["result"] as? String ?? T("Claude Code could not answer.", "Claude Code n'a pas pu répondre.")) }
                done(.success(Answer(id: id, refused: (j["permission_denials"] as? [Any])?.isEmpty == false)))
            } catch { done(.failure(error)) }
        }
        return p
    }
}
