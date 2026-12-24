// The bar itself: a small window that stays above everything, on every space, without taking the focus of the app you are in.
import AppKit
import Carbon.HIToolbox
import SwiftUI

final class BarPanel: NSPanel {
    weak var bar: Bar?
    var asleep = true  // opening Piaf takes nothing from the app you are in
    override var canBecomeKey: Bool { !asleep }
    /// A menu bar app has no Edit menu: cut, copy, paste and undo are answered here.
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        let f = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard f == .command || f == [.command, .shift], let k = e.charactersIgnoringModifiers?.lowercased() else { return super.performKeyEquivalent(with: e) }
        if f == .command, let b = bar, b.command(k) { return true }
        let s: Selector? = switch k { case "x": #selector(NSText.cut(_:)); case "c": #selector(NSText.copy(_:)); case "v": #selector(NSText.paste(_:)); case "a": #selector(NSText.selectAll(_:)); case "z": Selector((f.contains(.shift) ? "redo:" : "undo:")); default: nil }
        return s.map { NSApp.sendAction($0, to: nil, from: self) } ?? false || super.performKeyEquivalent(with: e)
    }
}

/// The line above the text field: what happened, and at most one thing to do about it.
struct Notice { var text = "", button = "", act: @MainActor () -> Void = {} }

@MainActor final class Bar: NSObject, ObservableObject, NSWindowDelegate {
    @Published var sessions: [Session] = []
    @Published var chosen = UserDefaults.standard.string(forKey: "session") ?? ""
    @Published var messages: [Message] = []
    @Published var draft = "" { didSet { if listening, draft != heard { Task { await stopDictation(keep: true) } } } }  // corrected by hand: the keyboard wins
    @Published var expanded = false
    @Published var pinned = false  // lying on the desktop, under the windows, like a widget
    @Published var fresh: Message?  // the answer Claude just finished
    @Published var notice = Notice()
    @Published var focusRequest = 0
    @Published var running: [String: Process?] = [:]  // sessions the bar is continuing by itself
    @Published private var sent: [String: [Message]] = [:]  // what you wrote to them: the first one is being answered, the others wait
    @Published var listening = false
    @Published var preparing = false  // the microphone is not open yet
    @Published var typing = false  // the keyboard is here
    let meter = Meter()
    @Published var done: Set<String> = []  // finished, and you have not written since
    let beacon = Beacon()
    private var states: [String: Session] = [:], quiet: [String: Int] = [:]
    private var dictation: Any?, typed = "", heard = ""
    private var starting: [String: Session] = [:], stopped: Set<String> = [], picked: String?
    private var reveal = false  // show the last answer, not an empty bar
    var over = false  // the mouse is on the bar: nothing leaves by itself
    var reading = false  // you went back up in the conversation: nothing moves
    static let new = "new"

    private(set) var panel: BarPanel?
    private var item: NSStatusItem?, keys: [EventHotKeyRef?] = [], timer: Timer?, seen: (Int, Date)?, wasBusy = false, sinceSessions = 0, freshUntil = Date.distantPast
    private let queue = DispatchQueue(label: "piaf.read", qos: .userInitiated)
    private var barHeight: CGFloat = 56, placed = false
    private var defaults: UserDefaults { .standard }

    var session: Session? { sessions.first { $0.id == chosen } }
    var busy: Bool { session.map { $0.isBusy || running[$0.id] != nil } ?? false }
    /// The conversation, with what you just wrote and Claude Code has not written down yet.
    var shown: [Message] { messages + (session.flatMap { sent[$0.id] } ?? []).filter { m in !messages.contains { $0.mine && $0.text == m.text && $0.date > m.date.addingTimeInterval(-5) } } }
    var canStop: Bool { draft.isEmpty && session.map { running[$0.id] != nil } == true }
    /// Where a new session starts: the folder you picked, or the one of the most recent session.
    var folder: String { picked ?? sessions.first?.folder ?? NSHomeDirectory() }
    func say(_ t: String = "", _ b: String = "", _ act: @escaping @MainActor () -> Void = {}) { notice = Notice(text: t, button: b, act: act) }

    // MARK: Window

    func start() {
        let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        i.button?.image = NSImage(systemSymbolName: "bird.fill", accessibilityDescription: "Piaf"); i.button?.toolTip = T("Talk to Claude", "Parler à Claude")
        i.button?.target = self; i.button?.action = #selector(clicked); i.button?.sendAction(on: [.leftMouseUp, .rightMouseUp]); item = i
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, e, me in
            let b = Unmanaged<Bar>.fromOpaque(me!).takeUnretainedValue(); var k = EventHotKeyID()
            GetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &k)
            let voice = k.id == 2; DispatchQueue.main.async { MainActor.assumeIsolated { voice ? b.talk() : b.toggle(byKey: true) } }; return noErr
        }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), nil)
        register()
        beacon.answer = { [weak self] c in
            guard let self else { return }; if self.session?.id != c.id { self.choose(c.id) }; self.beacon.forget(c.id)
            if c.asks { self.open(); return }
            self.reveal = true; if self.pinned { self.float(); self.called = true }; self.show()
        }
        schedule()
        Mailbox.prepare()
        if defaults.object(forKey: "visible") == nil || defaults.bool(forKey: "visible") { show(keyboard: false) }
        NSApp.deactivate(); DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated { self.panel?.asleep = false } }
        if Headless.command == nil { say(T("Piaf needs Claude Code.", "Piaf a besoin de Claude Code."), T("Get it", "L'installer")) { NSWorkspace.shared.open(URL(string: "https://code.claude.com")!) } }
    }

    // MARK: Shortcuts

    var shortcut: String { defaults.string(forKey: "shortcut") ?? "⌃⌥C" }
    var knowsShortcut: Bool { defaults.bool(forKey: "called") }
    private func register() {
        keys.forEach { if let k = $0 { UnregisterEventHotKey(k) } }; keys = [nil, nil]
        let p = shortcut == "⌃⌘P", t = GetApplicationEventTarget()
        let r = RegisterEventHotKey(UInt32(p ? kVK_ANSI_P : kVK_ANSI_C), UInt32(controlKey | (p ? cmdKey : optionKey)), EventHotKeyID(signature: 0x50494146, id: 1), t, 0, &keys[0])
        RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x50494146, id: 2), t, 0, &keys[1])
        if r != noErr { say(T("Another app already uses \(shortcut). Right-click the bird in the menu bar to pick the other shortcut.", "Une autre app utilise déjà \(shortcut). Clic droit sur l'oiseau de la barre des menus pour prendre l'autre raccourci.")) }
    }
    @objc private func pickShortcut(_ i: NSMenuItem) { defaults.set(i.title, forKey: "shortcut"); register(); objectWillChange.send() }
    /// ⌘D, ⌘E, ⌘O in the bar.
    func command(_ k: String) -> Bool {
        switch k { case "d": dictate(); case "e": if pinned { float(); show() } else { expand(!expanded) }; case "o": open(); default: return false }
        return true
    }
    /// The voice shortcut: calls the bar and listens; pressed again, it stops.
    func talk() { if !listening, !preparing, pinned { float(); called = true }; dictate() }

    @objc private func clicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp else { return toggle() }
        let m = NSMenu()
        m.addItem(withTitle: panel?.isVisible == true ? T("Hide", "Cacher") : T("Show", "Afficher"), action: #selector(toggleVisible), keyEquivalent: "").target = self
        m.addItem(withTitle: pinned ? T("Float above the windows", "Détacher, au-dessus des fenêtres") : T("Back to its place on the desktop", "Ranger à sa place sur le bureau"), action: #selector(togglePinned), keyEquivalent: "").target = self
        if !pinned, panel?.isVisible == true { m.addItem(withTitle: T("Make this its place on the desktop", "En faire sa place sur le bureau"), action: #selector(settleHere), keyEquivalent: "").target = self }
        let b = m.addItem(withTitle: T("The bird lands when Claude is done", "L'oiseau se pose quand Claude a fini"), action: #selector(toggleBird), keyEquivalent: ""); b.target = self; b.state = defaults.bool(forKey: "noBird") ? .off : .on
        let d = m.addItem(withTitle: T("Send straight into open sessions", "Envoyer directement dans les discussions ouvertes"), action: #selector(toggleDirect), keyEquivalent: ""); d.target = self; d.state = Mailbox.isOn ? .on : .off
        let k = NSMenu(); for t in ["⌃⌥C", "⌃⌘P"] { let x = k.addItem(withTitle: t, action: #selector(pickShortcut(_:)), keyEquivalent: ""); x.target = self; x.state = t == shortcut ? .on : .off }
        m.addItem(withTitle: T("Shortcut", "Raccourci"), action: nil, keyEquivalent: "").submenu = k
        m.addItem(.separator()); m.addItem(withTitle: T("Quit Piaf", "Quitter Piaf"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item?.menu = m; item?.button?.performClick(nil); item?.menu = nil
    }
    @objc private func toggleVisible() { panel?.isVisible == true ? hide() : show() }
    /// Asks first: this is the only thing that changes a file of Claude Code.
    @objc private func toggleDirect() {
        let on = Mailbox.isOn, a = NSAlert(); a.messageText = on ? T("Stop sending straight into open sessions?", "Ne plus envoyer directement dans les discussions ouvertes ?") : T("Send straight into open sessions?", "Envoyer directement dans les discussions ouvertes ?")
        a.informativeText = on ? T("Piaf removes its three hooks from ~/.claude/settings.json. Your text will be copied, to paste in the session.", "Piaf retire ses trois crochets de ~/.claude/settings.json. Ton texte sera copié, à coller dans la discussion.")
            : T("Piaf adds three hooks to ~/.claude/settings.json, next to yours, so that Claude Code picks up what you write here. A copy of the file is kept beside it. It changes no permission. Sessions already open need to be opened again once.", "Piaf ajoute trois crochets à ~/.claude/settings.json, à côté des tiens, pour que Claude Code prenne ce que tu écris ici. Une copie du fichier est gardée à côté. Aucune autorisation ne change. Les discussions déjà ouvertes sont à rouvrir une fois.")
        a.addButton(withTitle: on ? T("Turn off", "Désactiver") : T("Turn on", "Activer")); a.addButton(withTitle: T("Cancel", "Annuler")); NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn, let js = Bundle.main.path(forResource: "settings", ofType: "js") else { return }
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript"); p.arguments = ["-l", "JavaScript", js, on ? "remove" : "add"]; try? p.run(); p.waitUntilExit()
        if Mailbox.isOn == on { say(T("~/.claude/settings.json could not be changed.", "Impossible de modifier ~/.claude/settings.json.")) } else { say(on ? "" : T("On. Open your sessions again once.", "Activé. Rouvre tes discussions une fois.")) }
    }
    @objc private func toggleBird() { let off = !defaults.bool(forKey: "noBird"); defaults.set(off, forKey: "noBird"); if off { done.forEach(beacon.forget) } }
    @objc private func togglePinned() { if pinned { float(); show() } else { show(keyboard: false); pin() } }
    @objc private func settleHere() { guard let p = panel else { return }; var r = p.frame; if !expanded { r.size.height = 300 }; defaults.set(NSStringFromRect(r), forKey: "place"); pin() }
    /// The shortcut: brings the keyboard to the bar, or gives it back. Called from its place on the desktop, the bar goes back there.
    func toggle(byKey: Bool = false) {
        if byKey, !knowsShortcut { defaults.set(true, forKey: "called") }
        if let p = panel, p.isVisible, p.isKeyWindow, !pinned { if called { pin() } else { release() } }
        else { if let i = session?.id, done.contains(i) { reveal = true }; if pinned { float(); called = true }; show() }
    }

    // MARK: Its place on the desktop

    private var called = false, moving = false
    @Published var inSight = true  // nothing moves when nobody can see it
    func windowDidChangeOcclusionState(_ n: Notification) { let v = panel?.occlusionState.contains(.visible) ?? false; if v != inSight { inSight = v } }
    /// Is there a window over this part of the desktop?
    private func covered(_ r: NSRect) -> Bool {
        let top = NSScreen.screens.first?.frame.maxY ?? 0, q = CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height)
        return ((CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []).contains { w in
            guard w[kCGWindowLayer as String] as? Int == 0, let b = w[kCGWindowBounds as String] as? NSDictionary, let c = CGRect(dictionaryRepresentation: b) else { return false }
            return c.intersects(q)
        }
    }
    private func glide(_ p: NSPanel, to r: NSRect, _ then: @escaping @MainActor () -> Void) {
        moving = true
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.42; c.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.1, 1); c.allowsImplicitAnimation = true
            p.animator().setFrame(r, display: true); p.animator().alphaValue = 1
        }, completionHandler: { MainActor.assumeIsolated { self.moving = false; p.invalidateShadow(); then() } })
    }
    private var place: NSRect {
        if let s = defaults.string(forKey: "place") { let k = NSRectFromString(s); if k.width >= 300, NSScreen.screens.contains(where: { $0.frame.contains(k) }) { return k } }
        let e = NSScreen.main?.visibleFrame ?? .zero; return NSRect(x: e.minX + 8, y: e.minY + 8, width: 344, height: 300)
    }
    /// Lies down on the desktop, under every window, with the conversation in view.
    func pin() {
        guard let p = panel, !pinned else { return }
        if listening || preparing { Task { await stopDictation() } }
        called = false; fresh = nil; defaults.set(true, forKey: "pinned"); defaults.set(true, forKey: "visible"); snap?.cancel()
        withAnimation(.smooth(duration: 0.4)) { pinned = true; expanded = true }
        let home = place, hidden = covered(home); p.minSize = NSSize(width: 300, height: 40)
        glide(p, to: home) {  // it flies above the windows, then goes under them
            guard self.pinned else { return }
            guard hidden else { self.dress(p); p.orderFrontRegardless(); return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; p.animator().alphaValue = 0 }, completionHandler: { MainActor.assumeIsolated { if self.pinned { self.dress(p); p.orderOut(nil); p.orderFrontRegardless() }; p.alphaValue = 1 } })
        }
    }
    /// Leaves the desktop for the top of everything: as a bar where it last was, or right where it is when it is being dragged.
    func float(here: Bool = false) {
        guard let p = panel, pinned else { return }
        called = false; defaults.set(false, forKey: "pinned")
        guard !here else { pinned = false; dress(p); return }
        if covered(p.frame) { p.alphaValue = 0 }
        withAnimation(.smooth(duration: 0.4)) { pinned = false; expanded = false }
        dress(p); p.orderFrontRegardless(); var r = floating; r.size.height = barHeight
        glide(p, to: r) { if !self.pinned, !self.expanded { self.fit(self.barHeight) } }
    }
    private func dress(_ p: NSPanel) {
        p.level = pinned ? NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1) : .floating
        p.collectionBehavior = pinned ? [.canJoinAllSpaces, .stationary, .ignoresCycle] : [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.hasShadow = !pinned; p.minSize = NSSize(width: pinned ? 300 : 340, height: 40)
    }
    func windowWillMove(_ n: Notification) { if pinned, !moving, NSEvent.pressedMouseButtons != 0 { float(here: true) } }

    func show(keyboard: Bool = true) {
        defaults.set(true, forKey: "visible")
        if panel == nil { build() }
        panel?.orderFrontRegardless()
        if keyboard { panel?.asleep = false; panel?.makeKey(); focusRequest += 1 }
        refresh(force: true); schedule()
    }
    func hide() { defaults.set(false, forKey: "visible"); panel?.orderOut(nil); schedule() }
    /// Stays on screen, but the keyboard goes back to the app behind.
    func release() { if listening || preparing { Task { await stopDictation() } }; fresh = nil; panel?.orderOut(nil); panel?.orderFrontRegardless() }

    private func build() {
        pinned = defaults.bool(forKey: "pinned"); expanded = pinned
        let p = BarPanel(contentRect: pinned ? place : floating, styleMask: [.nonactivatingPanel, .borderless, .resizable], backing: .buffered, defer: false)
        p.hidesOnDeactivate = false; p.isMovableByWindowBackground = true; p.isReleasedWhenClosed = false
        p.isOpaque = false; p.backgroundColor = .clear; p.appearance = NSAppearance(named: .darkAqua); dress(p); p.delegate = self
        p.bar = self; let v = NSHostingView(rootView: BarView(bar: self)); v.sizingOptions = []; p.contentView = v; panel = p; placed = true
    }
    private var floating: NSRect {
        if let s = defaults.string(forKey: "frame") { let k = NSRectFromString(s); if k.width >= 340, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(k) }) { return k } }
        let e = NSScreen.main?.visibleFrame ?? .zero; return NSRect(x: e.maxX - 560 - 16, y: e.minY + 16, width: 560, height: barHeight)
    }
    /// The bar is as tall as its content: more lines, or an answer to read. It grows away from the closest edge of the screen.
    func fit(_ h: CGFloat) { barHeight = h; if !expanded, !moving { resize(to: NSSize(width: panel?.frame.width ?? 520, height: h), animate: false) } }
    func expand(_ on: Bool) {
        guard on != expanded, let p = panel else { return }
        if expanded { defaults.set(Double(p.frame.height), forKey: "height") }
        if !on, let g = grown, g.to == p.frame { grown = nil; expanded = false; fresh = nil; p.setFrame(NSRect(x: g.from.minX, y: g.from.midY > (p.screen?.visibleFrame.midY ?? 0) ? g.from.maxY - barHeight : g.from.minY, width: g.from.width, height: barHeight), display: true, animate: true); focusRequest += 1; return }
        let before = p.frame; defer { grown = on ? (before, p.frame) : nil; focusRequest += 1 }  // closed again, the bar goes back where it was
        expanded = on; fresh = nil; let h = defaults.double(forKey: "height")
        resize(to: NSSize(width: on ? p.frame.width : max(p.frame.width, floating.width), height: on ? max(320, h == 0 ? 520 : h) : barHeight), animate: true)
    }
    private var grown: (from: NSRect, to: NSRect)?
    private func resize(to s: NSSize, animate: Bool) {
        guard let p = panel, let e = (p.screen ?? NSScreen.main)?.visibleFrame, s != p.frame.size else { return }
        var r = p.frame, h = min(s.height, e.height - 20)
        if h.isNaN { h = r.height }
        if r.midY > e.midY { r.origin.y = r.maxY - h }
        r.size = NSSize(width: s.width, height: h); r.origin.y = min(max(r.minY, e.minY), e.maxY - h); p.setFrame(r, display: true, animate: animate); p.invalidateShadow()
    }
    private var snap: DispatchWorkItem?
    func windowDidMove(_ n: Notification) { settle() }
    func windowDidBecomeKey(_ n: Notification) { typing = true }
    func windowDidResignKey(_ n: Notification) { typing = false }
    func windowDidEndLiveResize(_ n: Notification) { settle() }
    /// Dropped near an edge, it lines up 16 points from it. Its place is remembered.
    private func settle() {
        guard placed, !pinned, !moving else { return }; snap?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, !self.pinned, let p = self.panel, NSEvent.pressedMouseButtons == 0, let e = p.screen?.visibleFrame else { return }
            var r = p.frame
            if abs(r.minX - e.minX) < 30 { r.origin.x = e.minX + 16 } else if abs(e.maxX - r.maxX) < 30 { r.origin.x = e.maxX - r.width - 16 }
            if abs(r.minY - e.minY) < 30 { r.origin.y = e.minY + 16 } else if abs(e.maxY - r.maxY) < 30 { r.origin.y = e.maxY - r.height - 16 }
            if r != p.frame { p.setFrame(r, display: true, animate: true) }
            if !self.expanded { self.defaults.set(NSStringFromRect(r), forKey: "frame") }
        }
        snap = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: w)
    }

    // MARK: Session

    func choose(_ id: String) { chosen = id; defaults.set(id, forKey: "session"); messages = []; seen = nil; say(); fresh = nil; wasBusy = false; reveal = false; reading = false; refresh(force: true); focusRequest += 1 }

    private func schedule() {
        timer?.invalidate()
        guard panel?.isVisible == true else {  // hidden: only watches for the end of a turn
            timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }; return
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
    }
    func refresh(force: Bool = false) {
        if fresh != nil, !over, Date.now > freshUntil { fresh = nil }
        sinceSessions += 1
        if force || sinceSessions >= 2 {
            sinceSessions = 0
            look { if force { self.read(force: true) } }
        }
        if !force { read(force: false) }
    }
    private func look(then: @escaping @MainActor () -> Void = {}) {
        let keep = chosen
        queue.async { let l = Sessions.all(keep: keep); DispatchQueue.main.async { MainActor.assumeIsolated {
            for x in l where self.starting[x.id] != nil { self.starting[x.id] = nil }
            let all = self.starting.values + l; if all != self.sessions { self.sessions = all }
            // the bar never changes session by itself, except when its own is gone
            if self.chosen != Self.new, self.session == nil, let f = all.first { self.chosen = f.id; self.seen = nil; self.messages = []; self.wasBusy = false }
            self.watch(l); then()
        } } }
    }
    /// Which sessions have just stopped working? One that starts again at once (a background task came back) is not reported.
    private func watch(_ l: [Session]) {
        for s in l where s.isOpen {
            let before = states[s.id]; states[s.id] = s
            if s.isBusy { quiet[s.id] = nil; rest(s.id); continue }
            if let b = before, b.isBusy || b.since != s.since || b.asks != s.asks { quiet[s.id] = 0 }
            guard let n = quiet[s.id] else { continue }
            if n < 1 { quiet[s.id] = n + 1 } else { quiet[s.id] = nil; signal(s) }
        }
        for id in done where !l.contains(where: { $0.id == id }) { rest(id) }
    }
    private func rest(_ id: String) { if done.contains(id) { done.remove(id) }; beacon.forget(id); light() }
    private func signal(_ s: Session) {
        done.insert(s.id); light(); guard !defaults.bool(forKey: "noBird") else { return }
        queue.async {
            let t = Transcript.file(s.id).map { Transcript.read(s.id, $0) }?.last { !$0.mine }?.text ?? ""
            let plain = t.components(separatedBy: "\n").first { $0.count > 3 && !$0.hasPrefix("|") && !$0.hasPrefix("#") && !$0.hasPrefix("```") } ?? ""
            DispatchQueue.main.async { MainActor.assumeIsolated { if self.done.contains(s.id) { self.beacon.call(Call(id: s.id, title: s.title, text: plain.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: ""), asks: s.asks, app: s.app)) } } }
        }
    }
    private func light() { item?.button?.contentTintColor = done.isEmpty ? nil : .systemGreen }
    private func read(force: Bool) {
        guard let s = session else { return }
        let id = s.id, waiting = messages.contains { !$0.delivered }, before = seen
        queue.async {
            guard let f = Transcript.file(id), let a = try? FileManager.default.attributesOfItem(atPath: f.path), let n = a[.size] as? Int, let d = a[.modificationDate] as? Date else { return }
            if !force, !waiting, let b = before, b == (n, d) { DispatchQueue.main.async { MainActor.assumeIsolated { self.finished() } }; return }
            let l = Transcript.read(id, f)
            DispatchQueue.main.async { MainActor.assumeIsolated {
                guard self.session?.id == id else { return }
                self.seen = (n, d); if l != self.messages { self.messages = l }
                if waiting, l.allSatisfy(\.delivered) { self.say() }
                if self.reveal { self.reveal = false; if !self.expanded, let m = l.last(where: { !$0.mine }) { self.fresh = m; self.freshUntil = .distantFuture } }
                self.finished()
            } }
        }
    }
    /// Claude has just stopped working: its answer shows above the bar for a moment.
    private func finished() {
        if wasBusy, !busy, !expanded || pinned, let m = messages.last, !m.mine { fresh = m; freshUntil = .now + 20 }
        wasBusy = busy
    }

    // MARK: Sending

    func send() {
        if listening { Task { await stopDictation(); send() }; return }
        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }
        say(); fresh = nil; reading = false
        guard let s = session, s.isOpen else { return continueAlone(t) }  // closed, or new: no need for VS Code
        if s.asks { say(T("Claude is waiting for your choice in \(s.app).", "Claude attend ton choix dans \(s.app)."), T("Open", "Ouvrir")) { self.open() }; return }
        rest(s.id)
        if Mailbox.isOn {
            do { try Mailbox.post(t, to: s.id) } catch { say(T("Not sent: ", "Pas parti : ") + error.localizedDescription); return }
            draft = ""; read(force: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 25) { MainActor.assumeIsolated {
                guard self.session?.id == s.id, self.messages.contains(where: { !$0.delivered }) else { return }
                self.say(self.busy ? T("Claude will take it after its current step.", "Claude le prendra après l'étape en cours.")
                    : T("This session has not picked up the message yet. Restart it once if it was open before Piaf was installed.", "La discussion n'a pas encore pris le message. Si elle était ouverte avant l'installation de Piaf, ferme-la et rouvre-la une fois."))
            } }
        } else {
            // Without the hook, an open session gets the text by hand.
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string); open(); draft = ""
            say(T("Copied. In \(s.app): ⌘V, then Return.", "Copié. Dans \(s.app) : ⌘V, puis Entrée."), T("Send from here", "Envoyer d'ici")) { self.toggleDirect() }
        }
    }
    /// A closed session, or a new one: Claude Code answers without a window. What you write meanwhile goes right after.
    private func continueAlone(_ t: String) {
        guard Headless.command != nil else { say(T("Piaf needs Claude Code.", "Piaf a besoin de Claude Code."), T("Get it", "L'installer")) { NSWorkspace.shared.open(URL(string: "https://code.claude.com")!) }; return }
        let s = session ?? Session(id: UUID().uuidString.lowercased(), title: String(t.replacingOccurrences(of: "\n", with: " ").prefix(40)), folder: folder, app: "Piaf", date: .now), new = session == nil
        if new { Sessions.born[s.id] = s.title; starting[s.id] = s; sessions.insert(s, at: 0); chosen = s.id; defaults.set(s.id, forKey: "session"); messages = []; seen = nil; picked = nil }
        draft = ""; rest(s.id); sent[s.id, default: []].append(Message(id: UUID().uuidString, mine: true, text: t, date: .now, delivered: running[s.id] == nil))
        if running[s.id] == nil { answer(s, new: new) }
    }
    private func answer(_ s: Session, new: Bool) {
        guard let m = sent[s.id]?.first else { return }
        sent[s.id]?[0].delivered = true; wasBusy = true; running[s.id] = .some(nil)
        let p = Headless.run(m.text, session: s.id, new: new, folder: s.folder, mode: s.mode) { r in
            DispatchQueue.main.async { MainActor.assumeIsolated {
                self.running[s.id] = nil; let here = self.session?.id == s.id, cut = self.stopped.remove(s.id) != nil
                switch r {
                case .success(let a):
                    self.sent[s.id]?.removeFirst()
                    if a.refused, here { self.say(T("Claude needed a permission it cannot ask for here.", "Claude avait besoin d'une autorisation qu'il ne peut pas demander ici."), T("Open", "Ouvrir")) { self.open() } }
                    if self.sent[s.id]?.isEmpty == false { self.answer(s, new: false) } else { self.sent[s.id] = nil; self.signal(s) }
                case .failure(let e):  // what was not answered comes back in the bar
                    let back = (self.sent[s.id] ?? []).dropFirst(cut ? 1 : 0).map(\.text); self.sent[s.id] = nil; self.starting[s.id] = nil
                    if here { self.draft = (back + (self.draft.isEmpty ? [] : [self.draft])).joined(separator: "\n\n"); self.say(cut ? T("Stopped.", "Arrêté.") : T("Not answered: ", "Sans réponse : ") + e.localizedDescription) }
                }
                self.refresh(force: true)
            } }
        }
        if let p { running[s.id] = p }
    }
    func stop() { if let i = session?.id, let p = running[i] ?? nil { stopped.insert(i); p.interrupt() } }

    /// Opens the session where it lives: its app, or the documented link of the Claude Code extension for VS Code.
    func open() {
        let s = session
        if s?.app == "Claude", let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop") { NSWorkspace.shared.openApplication(at: u, configuration: .init()); return }
        if s?.app == "Terminal", s?.isOpen == true {  // the window that runs it: go up from the process to its app
            var pid = s?.pid ?? 0
            for _ in 0 ..< 12 where pid > 1 {
                if let a = NSRunningApplication(processIdentifier: pid), a.activationPolicy == .regular { a.activate(); return }
                var k = kinfo_proc(), n = MemoryLayout<kinfo_proc>.stride, m: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
                guard sysctl(&m, 4, &k, &n, nil, 0) == 0, n > 0 else { return }; pid = k.kp_eproc.e_ppid
            }
            return
        }
        // VS Code, or the editor made from it that you have
        let editor = ["vscode", "cursor", "windsurf"].first { NSWorkspace.shared.urlForApplication(toOpen: URL(string: $0 + "://file")!) != nil } ?? "vscode"
        var c = URLComponents(string: editor + "://anthropic.claude-code/open")!
        c.queryItems = s.map { [URLQueryItem(name: "session", value: $0.id)] }
        if let u = c.url { NSWorkspace.shared.open(u) }
    }
    /// A link in an answer: a page, or a file of the project, opened at its line in VS Code.
    func follow(_ u: URL) -> OpenURLAction.Result {
        guard u.scheme == nil else { return .systemAction }
        let path = u.path.hasPrefix("/") ? u.path : (session?.folder ?? folder) + "/" + u.path, n = u.fragment?.drop { !$0.isNumber }.prefix { $0.isNumber } ?? ""
        var c = URLComponents(); c.scheme = "vscode"; c.host = "file"; c.path = path + (n.isEmpty ? "" : ":\(n)")
        if let v = c.url { NSWorkspace.shared.open(v) }; return .handled
    }
    func pickFolder() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.directoryURL = URL(fileURLWithPath: folder); p.prompt = T("Start here", "Commencer ici"); NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK, let u = p.url else { return }; picked = u.path; choose(Self.new); show()
    }
    /// Starts or stops the microphone. The words are added after what is already written.
    func dictate() {
        if listening || preparing { Task { await stopDictation() }; return }
        show(); say()
        guard #available(macOS 26.0, *), Dictation.works else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { NSApp.sendAction(Selector(("startDictation:")), to: nil, from: nil) }; return }
        let d = Dictation(); dictation = d; preparing = true
        d.onText = { [weak self] t in guard let self, self.listening else { return }; self.write(self.typed + t.trimmingCharacters(in: .whitespaces)) }
        d.onLevel = { [weak self] l in self?.meter.level = l }
        d.onInstall = { [weak self] in self?.say(T("First time: installing your language…", "Première fois : installation de ta langue…")) }
        Task {
            do {
                try await d.start(); guard dictation as? Dictation === d else { _ = await d.stop(); return }  // stopped meanwhile
                typed = draft.isEmpty || draft.hasSuffix(" ") || draft.hasSuffix("\n") ? draft : draft + " "; heard = draft; preparing = false; listening = true; say()
            } catch { if dictation as? Dictation === d { preparing = false; dictation = nil; say(error.localizedDescription) } }
        }
    }
    private func write(_ t: String) { heard = t; draft = t }  // the words heard so far
    private func stopDictation(keep: Bool = false) async {
        guard #available(macOS 26.0, *), let d = dictation as? Dictation else { return }
        dictation = nil; if keep || preparing { listening = false; preparing = false }
        let t = await d.stop().trimmingCharacters(in: .whitespaces)
        if listening { if !t.isEmpty { write(typed + t) }; listening = false }; meter.level = 0; focusRequest += 1
    }
}
