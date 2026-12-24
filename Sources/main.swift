// Piaf: talk to your Claude Code sessions from any screen of your Mac.
//   piaf                             the bar
//   piaf --list                        the sessions it sees
//   piaf --read <session>              the messages it reads in one of them
//   piaf --send <session> "text"       continues a closed session, as the bar does
//   piaf --transcribe f.aiff          what the dictation hears in a sound file
//   piaf --picture f.png [full|desk|answer|write|note|long] a picture of the bar, to check the design
import AppKit
import SwiftUI

final class Delegate: NSObject, NSApplicationDelegate {
    @MainActor let bar = Bar()
    func applicationDidFinishLaunching(_ n: Notification) { MainActor.assumeIsolated { bar.start() } }
    /// piaf://show, piaf://session/<id>
    func application(_ a: NSApplication, open urls: [URL]) { MainActor.assumeIsolated { if let u = urls.first, u.host == "session" { bar.choose(u.lastPathComponent) }; bar.show() } }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows v: Bool) -> Bool { MainActor.assumeIsolated { bar.show() }; return false }
}

@MainActor func picture(_ v: NSView, _ size: NSSize, _ path: String) {
    v.frame = NSRect(origin: .zero, size: size); let w = NSWindow(contentRect: v.frame, styleMask: .borderless, backing: .buffered, defer: false); w.appearance = NSApp.appearance; w.isOpaque = false; w.backgroundColor = .clear; w.contentView = v
    v.layoutSubtreeIfNeeded(); RunLoop.main.run(until: .now + 1)
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    r.size = size; v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
}
let args = CommandLine.arguments
switch args.count > 1 ? args[1] : "" {
case "--list": for s in Sessions.all() { print(s.id, s.isBusy ? "busy" : s.isOpen ? "open" : "closed", s.app, URL(fileURLWithPath: s.folder).lastPathComponent, s.title, separator: " | ") }
case "--read" where args.count > 2: if let f = Transcript.file(args[2]) { for m in Transcript.read(args[2], f) { print(m.mine ? "ME    " : "CLAUDE", m.delivered ? " " : "…", m.text.replacingOccurrences(of: "\n", with: " ").prefix(150)) } }
case "--send" where args.count > 3:  // to a closed session, or « new » in the current folder
    let s = Sessions.all(limit: 200).first { $0.id == args[2] }, wait = DispatchSemaphore(value: 0)
    if s?.isOpen == true { print("open: write to it from the bar"); exit(1) }
    Headless.run(args[3], session: args[2] == "new" ? UUID().uuidString.lowercased() : args[2], new: args[2] == "new", folder: s?.folder ?? FileManager.default.currentDirectoryPath, mode: s?.mode ?? "") { r in switch r { case .success(let a): print(a.id); case .failure(let e): print("failed:", e.localizedDescription) }; wait.signal() }
    wait.wait()
case "--transcribe" where args.count > 2:  // a sound file, through the same path as the microphone
    if #available(macOS 26.0, *) {
        let d = Dictation(), wait = DispatchSemaphore(value: 0)
        Task.detached { do { try await d.read(URL(fileURLWithPath: args[2])); print(await d.stop()) } catch { print("failed:", error) }; wait.signal() }
        while wait.wait(timeout: .now()) == .timedOut { RunLoop.main.run(until: .now + 0.05) }
    }
case "--bird" where args.count > 2:  // --bird f.png [folded]: the bird, for the design; --bird f.png icon: the picture of the app
    MainActor.assumeIsolated {
        let a = NSApplication.shared; a.appearance = NSAppearance(named: .darkAqua); let b = Beacon(), mode = args.count > 3 ? args[3] : ""
        b.notch = CGSize(width: 179, height: 32); b.landed = true; b.telling = mode != "folded"
        b.calls = [Call(id: "1", title: T("Fix the login page", "Corriger la page de connexion"), text: T("Found it: an invisible layer covers the button on small screens. I removed it and the 24 tests pass.", "Trouvé : un calque invisible couvre le bouton sur les petits écrans. Je l'ai retiré et les 24 tests passent."))] + (mode == "many" ? [Call(id: "2", title: T("Weekly newsletter", "Newsletter de la semaine")), Call(id: "3", title: T("Speed up the search", "Accélérer la recherche"), asks: true)] : [])
        let icon = mode == "icon", size = icon ? NSSize(width: 512, height: 512) : NSSize(width: 520, height: 236)
        let v = icon ? NSHostingView(rootView: AnyView(ZStack { RoundedRectangle(cornerRadius: 92, style: .continuous).fill(LinearGradient(colors: [Color(white: 0.2), Color(white: 0.05)], startPoint: .top, endPoint: .bottom)).frame(width: 412, height: 412); Bird(size: 322, moving: false).offset(x: 4, y: 2); Circle().fill(Color(red: 0.2, green: 0.84, blue: 0.44)).frame(width: 34, height: 34).shadow(color: Color(red: 0.2, green: 0.84, blue: 0.44), radius: 22).offset(x: 138, y: -138) }.frame(width: 512, height: 512))) : NSHostingView(rootView: AnyView(BeaconView(b: b)))
        picture(v, size, args[2])
    }
case "--picture" where args.count > 2:  // [full|desk|answer|write|note|long]
    MainActor.assumeIsolated {
        let a = NSApplication.shared; a.appearance = NSAppearance(named: .darkAqua); let b = Bar(), mode = args.count > 3 ? args[3] : ""
        b.sessions = [Session(id: "1", title: T("Fix the login page", "Corriger la page de connexion"), folder: "website", app: "VS Code", date: .now, isOpen: true, isBusy: mode == "full")]; b.chosen = "1"
        b.messages = [Message(id: "a", mine: true, text: T("The sign-in button does nothing on iPhone. Can you look?", "Le bouton de connexion ne fait rien sur iPhone. Tu peux regarder ?"), date: .now),
                      Message(id: "b", mine: false, text: T("Found it: an invisible layer covers the button on small screens. I removed it and the **24 tests** pass.", "Trouvé : un calque invisible couvre le bouton sur les petits écrans. Je l'ai retiré et les **24 tests** passent."), date: .now),
                      Message(id: "c", mine: true, text: T("Great, ship it.", "Parfait, mets en ligne."), date: .now)]
        if mode == "long" { b.messages = [Message(id: "d", mine: false, text: "## Three fixes\n\nThe page is **live**. What changed:\n- the button in [login.css](src/login.css#L42)\n- the error message\n  - in English and in French\n1. first, `npm test`\n2. then the build\n\n```\nnpm run build --workspace=website --mode=production\n24 passed\n```\n\n| Page | Before | After |\n|---|---|---|\n| Login | 1.8 s | 0.4 s |\n| Home | 2.1 s | 0.6 s |", date: .now)]; b.done = ["1"] }
        b.expanded = ["full", "desk", "long"].contains(mode); b.pinned = mode == "desk"; if mode == "answer" { b.fresh = b.messages[1] }
        if mode == "write" { b.draft = T("On the login page, the button still jumps when the keyboard opens. Keep the same height on iPhone, and tell me what you changed before you ship it", "Sur la page de connexion, le bouton saute encore quand le clavier s'ouvre. Garde la même hauteur sur iPhone, et dis-moi ce que tu as changé avant de mettre en ligne") }
        if mode == "note" { b.say(T("Copied. In VS Code: ⌘V, then Return.", "Copié. Dans VS Code : ⌘V, puis Entrée."), T("Send from here", "Envoyer d'ici")) }
        let size = mode == "desk" ? NSSize(width: 344, height: 275) : NSSize(width: 560, height: ["full": 440, "long": 480, "answer": 122, "write": 112, "note": 80][mode] ?? 52), v = NSHostingView(rootView: BarView(bar: b, still: true).frame(width: size.width, height: size.height))
        picture(v, size, args[2])
    }
case let c where c.hasPrefix("--"): print("usage: piaf [--list | --read <session> | --send <session|new> \"text\" | --transcribe <sound file> | --picture <f.png> [full|desk|answer|write|note|long]]"); exit(2)
default:
    let a = NSApplication.shared, d = Delegate(); a.delegate = d; a.setActivationPolicy(.accessory); a.run()
}
