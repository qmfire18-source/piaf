// The bar itself, without a window: a text never leaves it before it is really on its way. tests/run.sh runs it in a throwaway home folder.
import AppKit

@MainActor func scenario(_ sound: String?) async -> Bool {
    let b = Bar(), id = "11111111-2222-3333-4444-555555555555", d = UserDefaults.standard, home = Paths.home, box = Paths.inbox.appendingPathComponent(id); var good = true
    for k in d.dictionaryRepresentation().keys { d.removeObject(forKey: k) }; d.set(true, forKey: "noBird")
    func ok(_ what: String, _ v: Bool) { print(v ? "ok   " : "WRONG", what, v ? "" : "\n      draft: \(b.draft) | notice: \(b.notice.text)"); if !v { good = false } }
    func state(_ s: String) async { try? "{\"pid\":\(getpid()),\"sessionId\":\"\(id)\",\"name\":\"Fix\",\"status\":\"\(s)\",\"entrypoint\":\"claude-vscode\",\"cwd\":\"/tmp\"}".write(to: home.appendingPathComponent(".claude/sessions/test.json"), atomically: true, encoding: .utf8); await look() }
    func look() async { b.refresh(force: true); try? await Task.sleep(for: .seconds(0.4)) }
    func box_() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: box.path)) ?? []).filter { $0.hasSuffix(".txt") } }
    b.chosen = id; await state("idle")
    b.draft = "Hello"; b.send()
    ok("bar: direct sending is off, the text stays and one button asks", b.draft == "Hello" && b.notice.button != "" && box_().isEmpty)
    b.notice.act(); await look()
    ok("bar: turned on, a session that does not listen yet: the text still stays", Mailbox.isOn && b.draft == "Hello" && b.notice.button != "" && box_().isEmpty)
    await state("busy")
    ok("bar: the session works again, the text leaves by itself", b.draft.isEmpty && box_().count == 1)
    let old = String(format: "%.3f.txt", Date.now.timeIntervalSince1970 - 20); try? FileManager.default.moveItem(at: box.appendingPathComponent(box_().first ?? "-"), to: box.appendingPathComponent(old)); await look(); await state("idle"); await look()
    ok("bar: nobody took it, the text comes back", b.draft == "Hello" && box_().isEmpty && b.notice.button != "")
    b.draft = "Hello you"; ok("bar: changed meanwhile, it no longer leaves by itself", b.notice.text.isEmpty)
    try? "\(getpid())\n".write(to: box.appendingPathComponent(".watch"), atomically: true, encoding: .utf8); await look()
    b.send(); ok("bar: at rest and listening, it goes at once", b.draft.isEmpty && box_().count == 1); await look()
    try? FileManager.default.createDirectory(at: box.appendingPathComponent("read"), withIntermediateDirectories: true); for f in box_() { try? FileManager.default.moveItem(at: box.appendingPathComponent(f), to: box.appendingPathComponent("read/" + f)) }
    await look(); ok("bar: taken, it says so", b.notice.text.contains("Claude") && b.shown.last?.text == "Hello you")
    // the real case of 24 December: the turn ends while agents still run, and Claude Code goes on saying « busy »
    let talk = home.appendingPathComponent(".claude/projects/-Users-me-site/\(id).jsonl")
    func write(_ l: String) async { if let h = try? FileHandle(forWritingTo: talk) { h.seekToEndOfFile(); h.write((l + "\n").data(using: .utf8)!); try? h.close() }; await look() }
    func end(_ m: String) -> String { "{\"type\":\"assistant\",\"timestamp\":\"2026-12-24T12:58:19.000Z\",\"message\":{\"id\":\"\(m)\",\"role\":\"assistant\",\"stop_reason\":\"end_turn\",\"content\":[{\"type\":\"text\",\"text\":\"Done \(m).\"}]}}" }
    b.beacon.silent = true; b.beacon.on = true; await write("{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":\"Go\"}}"); await state("busy"); await look()
    ok("bird: Claude works, the light is grey", b.beacon.calls.isEmpty && b.beacon.works.count == 1)
    await write(end("m7")); await look(); await look()
    ok("bird: the turn ends while a task goes on in the background, it says so", b.beacon.calls.first?.text == "Done m7." && b.beacon.shape == .telling)
    b.beacon.become(.small); for _ in 0 ..< 3 { await look() }; ok("bird: it says it once, and its light stays", b.beacon.calls.count == 1 && b.beacon.shape == .small)
    await write("{\"type\":\"user\",\"message\":{\"role\":\"user\",\"content\":\"<task-notification>x</task-notification>\"}}"); ok("bird: Claude works again, the bird stays with its grey light", b.beacon.calls.isEmpty && b.beacon.works.count == 1 && b.beacon.on)
    await write(end("m8")); await look(); await look(); ok("bird: and says it again at the next end", b.beacon.calls.first?.text == "Done m8.")
    b.beacon.on = false; await state("idle")
    if let sound, #available(macOS 26.0, *), Dictation.works {
        Dictation.file = URL(fileURLWithPath: sound); b.draft = "First."; b.dictate(); b.panel?.orderOut(nil)
        if let p = b.panel, let e = NSEvent.mouseEvent(with: .rightMouseDown, location: NSPoint(x: 30, y: 25), modifierFlags: [], timestamp: 0, windowNumber: p.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
            ok("menu: a right click on the bar has everything, the direct sending too", p.menuFor(e)?.items.contains { $0.title == T("Send straight into open sessions", "Envoi direct dans les discussions ouvertes") && $0.state == .on } == true)
        }
        for _ in 0 ..< 60 where b.draft.count < 30 { try? await Task.sleep(for: .seconds(0.1)) }
        ok("voice: what was written stays, the words go after", b.listening && b.draft.hasPrefix("First. ") && b.draft.count > 20)
        b.draft = "Corrected."; try? await Task.sleep(for: .seconds(5))
        ok("voice: corrected by hand, it still listens and keeps the correction", b.listening && b.draft.hasPrefix("Corrected. ") && b.draft.count > 18)
        let said = b.draft; b.send(); b.send(); for _ in 0 ..< 60 where b.listening { try? await Task.sleep(for: .seconds(0.1)) }; try? await Task.sleep(for: .seconds(0.2))
        let sent = box_().compactMap { try? String(contentsOf: box.appendingPathComponent($0), encoding: .utf8) }
        ok("voice: sent while listening, once, with the last words", b.draft.isEmpty && sent.count == 1 && sent[0].count >= said.count && sent[0].hasPrefix("Corrected. "))
        print("      heard:", sent.first ?? "")
    }
    return good
}
@main struct Main { static func main() { let a = NSApplication.shared; a.setActivationPolicy(.prohibited); Task { @MainActor in exit(await scenario(CommandLine.arguments.dropFirst().first) ? 0 : 1) }; a.run() } }
