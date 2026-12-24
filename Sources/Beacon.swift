// The bird at the top of the screen, beside the notch. It is always there: still when nothing happens, with a grey light while Claude works,
// and with a green one when Claude has finished (white when it needs an answer), which it also says. A click opens it: the last sessions and their answers.
import AppKit
import SwiftUI

struct Call: Identifiable, Equatable { let id: String, title: String; var text = "", asks = false, app = "VS Code" }  // id: the session
struct Row: Identifiable, Equatable { let id: String, title: String, detail: String; var state = State.closed; enum State { case done, asks, works, open, closed } }

@MainActor final class Beacon: ObservableObject {
    enum Shape { case small, telling, open }
    @Published var shape = Shape.small
    @Published var calls: [Call] = []  // finished, the latest first
    @Published var rows: [Row] = []  // the last sessions
    @Published var focus: String?  // the one whose answer is shown
    @Published var texts: [String: String] = [:]  // the last answers
    @Published var intro = false  // the first time, it says what its light means
    @Published var over = false { didSet { if !over, oldValue, shape == .telling { fold(after: 1.5) } } }
    @Published var notch = CGSize(width: 0, height: 24)
    @Published var side: CGFloat = 1  // right of the notch, or left (-1) when icons of the menu bar are there
    var answer: (Call) -> Void = { _ in }, visit: (String) -> Void = { _ in }, ask: (String) -> Void = { _ in }, fill: () -> Void = {}, menu: () -> NSMenu? = { nil }
    static let big = CGSize(width: 520, height: 460), wing: CGFloat = 44
    var silent = false  // no window, for the tests
    private var panel: MenuPanel?, host: NSView?, folding: DispatchWorkItem?, clicks: [Any] = [], mid: CGFloat = 0, top: CGFloat = 0
    var works: [Row] { rows.filter { $0.state == .works } }
    var shown: Row? { rows.first { $0.id == focus } ?? rows.first }

    /// On, it stays: nothing but this setting takes it away.
    var on = false { didSet { guard on != oldValue else { return }; if on { show(); if !UserDefaults.standard.bool(forKey: "birdKnown") { UserDefaults.standard.set(true, forKey: "birdKnown"); intro = true; become(.telling); fold(after: 15) } } else { become(.small); panel?.orderOut(nil) } } }

    func call(_ c: Call) {
        guard on else { return }; intro = false
        withAnimation(.easeOut(duration: 0.2)) { calls.removeAll { $0.id == c.id }; calls.insert(c, at: 0) }
        if shape != .open { show(); become(.telling); fold(after: 9) }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: (c.asks ? T("Claude needs your answer, ", "Claude attend ta réponse, ") : T("Claude is done, ", "Claude a fini, ")) + c.title, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
    /// You wrote to it, or you have seen the answer: the light goes out, the bird stays.
    func forget(_ id: String) {
        guard calls.contains(where: { $0.id == id }) else { return }
        if calls.count == 1, shape == .telling { become(.small) }
        withAnimation(.easeInOut(duration: 0.3)) { calls.removeAll { $0.id == id } }
    }
    func update(_ l: [Row]) {
        guard l != rows else { return }; rows = l; texts = texts.filter { t in l.contains { $0.id == t.key } }
        if shape == .open, let r = shown { ask(r.id) }
    }
    /// A click on the bird: opens it, or folds it.
    func toggle() { if shape == .open { return become(.small) }; intro = false; focus = calls.first?.id ?? works.first?.id ?? rows.first?.id; if let f = focus { ask(f) }; become(.open); fill() }
    func pick(_ id: String) { withAnimation(.easeOut(duration: 0.2)) { focus = id }; ask(id) }

    func become(_ s: Shape) {
        folding?.cancel(); guard s != shape else { return }
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if s != .small { frame(big: true) } else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { if self.shape == .small { self.intro = false; self.frame(big: false) } } }
        withAnimation(calm ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: s == .small ? 0.95 : 0.76)) { shape = s }
        clicks.forEach(NSEvent.removeMonitor); clicks = []; guard s == .open else { return }  // a click anywhere else folds it
        clicks = [NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in MainActor.assumeIsolated { self?.become(.small) } },
                  NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] e in MainActor.assumeIsolated { if let s = self, e.window !== s.panel { s.become(.small) } }; return e }].compactMap { $0 }
    }
    private func fold(after s: Double) {
        folding?.cancel(); let w = DispatchWorkItem { [weak self] in guard let self, !self.over, self.shape == .telling else { return }; self.become(.small) }
        folding = w; DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }

    // MARK: Its place

    /// Beside the notch if there is one, else in the middle of the menu bar. It takes the side that the icons of the menu bar leave free.
    func show() {
        guard on, !silent, let s = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.screens.first else { return }
        let l = s.auxiliaryTopLeftArea?.maxX, r = s.auxiliaryTopRightArea?.minX, has = s.safeAreaInsets.top > 0
        let n = has ? CGSize(width: (r ?? 0) - (l ?? 0), height: s.safeAreaInsets.top) : CGSize(width: 0, height: 26), m = l.flatMap { l in r.map { ($0 + l) / 2 } } ?? s.frame.midX
        let edge = m + n.width / 2, taken = has && ((CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]]) ?? []).contains { w in
            guard w[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.statusWindow)), let b = w[kCGWindowBounds as String] as? NSDictionary, let q = CGRect(dictionaryRepresentation: b) else { return false }
            return q.height < 60 && q.minY < 10 && q.maxX > edge + 1 && q.minX < edge + Self.wing
        }
        if panel == nil { build() }
        panel?.collectionBehavior = has || !calls.isEmpty ? [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle] : [.canJoinAllSpaces, .stationary, .ignoresCycle]  // never over a film
        let d: CGFloat = taken ? -1 : 1; if notch != n { notch = n }; if side != d { side = d }
        mid = m; top = s.frame.maxY; frame(big: shape != .small); if panel?.isVisible != true { panel?.orderFrontRegardless() }
    }
    /// Folded, the window is no larger than the bird: nothing else of the menu bar is under it.
    private func frame(big: Bool) {
        guard let p = panel, let h = host else { return }; let b = Self.big, all = NSRect(x: mid - b.width / 2, y: top - b.height, width: b.width, height: b.height)
        let g: CGFloat = 14, w = notch.width + Self.wing, x = mid - w / 2 + (notch.width > 0 ? side * Self.wing / 2 : 0), r = big ? all : NSRect(x: x - g, y: top - notch.height - g, width: w + 2 * g, height: notch.height + g)
        guard p.frame != r else { return }
        p.setFrame(r, display: false); h.setFrameOrigin(NSPoint(x: all.minX - r.minX, y: r.height - b.height)); p.displayIfNeeded()
    }
    private func build() {
        let p = MenuPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 2)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false; p.appearance = NSAppearance(named: .darkAqua)
        let v = NSHostingView(rootView: BeaconView(b: self)); v.sizingOptions = []; v.safeAreaRegions = []; v.frame = NSRect(origin: .zero, size: Self.big); let c = NSView(); c.addSubview(v)
        p.contentView = c; p.menuFor = { [weak self] _ in self?.menu() }; panel = p; host = v
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.show() } }
        // a menu of another app that reaches as far as the bird: it steps aside while the menus are open
        for (n, a) in [("begin", 0.0), ("end", 1.0)] {
            DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.HIToolbox.\(n)MenuTrackingNotification"), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated {
                guard let s = self, let p = s.panel, a == 1 || s.shape == .small && !MenuPanel.tracking && NSEvent.mouseLocation.y > s.top - s.notch.height - 2 else { return }
                if p.alphaValue != a { p.alphaValue = a; p.ignoresMouseEvents = a == 0 }
            } }
        }
    }
}

struct BeaconView: View {
    @ObservedObject var b: Beacon
    var still = false
    private let green = Color(red: 0.2, green: 0.84, blue: 0.44), grey = Color(white: 0.6)
    private var call: Call? { b.calls.first }
    private var light: Color? { call.map { $0.asks ? .white : green } ?? (b.works.isEmpty ? nil : grey) }  // nothing happens: no light

    var body: some View {
        let small = b.shape == .small, w: CGFloat = small ? b.notch.width + Beacon.wing : b.shape == .open ? 460 : 440, r: CGFloat = small ? 11 : 26
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: r, bottomTrailingRadius: r, style: .continuous)
        let hugs = small && b.notch.width > 0, l = hugs && call == nil ? nil : light  // around the camera: a line only when Claude is done
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                switch b.shape {
                case .small: perched.transition(.opacity)
                case .telling: message.padding(.top, b.notch.width > 0 ? b.notch.height : 4).transition(.opacity)
                case .open: open.padding(.top, b.notch.width > 0 ? b.notch.height : 6).transition(.opacity)
                }
            }
            .frame(width: w).background { shape.fill(.black) }
            .overlay {
                if let l {
                    if hugs { shape.stroke(line(l), lineWidth: 10).mask(alignment: b.side > 0 ? .leading : .trailing) { Rectangle().frame(width: b.notch.width - r) } }
                    else { shape.stroke(line(l), lineWidth: 1.2) }
                }
            }
            .clipShape(shape).background { if hugs, let l { shape.inset(by: -1).fill(line(l)) } }
            .shadow(color: call == nil ? .clear : light!.opacity(small ? 0.3 : 0.42), radius: small ? 8 : 20, y: hugs ? 0 : small ? 2 : 3)
            .offset(x: small && b.notch.width > 0 ? b.side * Beacon.wing / 2 : 0).onHover { b.over = $0 }
            Spacer(minLength: 0)
        }.frame(width: Beacon.big.width, height: Beacon.big.height, alignment: .top).foregroundStyle(.white)
    }
    /// Around the camera, the line is drawn outside the black and goes on under the camera: they touch, whatever the real edge of the camera is.
    private func line(_ l: Color) -> LinearGradient {
        let small = b.shape == .small
        return LinearGradient(colors: [.clear, l.opacity(call == nil ? 0.25 : small ? 0.95 : 0.55)], startPoint: UnitPoint(x: 0.5, y: small ? 0.3 : 0.45), endPoint: .bottom)
    }
    private var perched: some View {
        Button { b.toggle() } label: {
            HStack(spacing: 3) {
                Bird(size: 23, moving: !still && !(call == nil && b.works.isEmpty)).opacity(light == nil ? 0.8 : 1)
                if let l = light { lamp(l, 7) }
            }.frame(width: Beacon.wing, height: b.notch.width > 0 ? b.notch.height - 0.5 : b.notch.height).contentShape(Rectangle())  // macOS rounds the height of the camera housing up
        }.buttonStyle(.plain).ring(RoundedRectangle(cornerRadius: 10)).help(call.map { head + ", " + $0.title } ?? head).accessibilityLabel(head)
            .frame(maxWidth: .infinity, alignment: b.notch.width == 0 ? .center : b.side > 0 ? .trailing : .leading)
    }
    private func lamp(_ c: Color, _ d: CGFloat) -> some View { Circle().fill(c).frame(width: d, height: d).shadow(color: call == nil ? .clear : c, radius: 4) }
    private var head: String { call.map { $0.asks ? T("Claude needs your answer", "Claude attend ta réponse") : T("Claude is done", "Claude a fini") } ?? (b.works.isEmpty ? T("Claude is at rest", "Rien en cours") : T("Claude is working", "Claude travaille")) }
    private func pill(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Text(t).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 13).padding(.vertical, 7).background(Capsule().fill(.white)).contentShape(Capsule()) }.buttonStyle(.plain).ring(Capsule())
    }

    /// What it says by itself, for a moment: Claude is done.
    @ViewBuilder private var message: some View {
        let others = b.intro ? [] : Array(b.calls.dropFirst().prefix(2))
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 13) {
                Bird(size: 46, hello: true, moving: !still).padding(.leading, -5)
                VStack(alignment: .leading, spacing: 3) {
                    if b.intro {
                        Text(T("Hello, I live here now", "Bonjour, j'habite ici")).font(.system(size: 14, weight: .semibold))
                        Text(T("Grey light: Claude is working. Green: it is done. Click me to see your sessions, right-click me for the settings.", "Lumière grise : Claude travaille. Verte : il a fini. Clique sur moi pour voir tes discussions, clic droit pour les réglages.")).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.88)).lineSpacing(1.5).fixedSize(horizontal: false, vertical: true)
                    } else {
                        HStack(spacing: 7) { Text(head).font(.system(size: 14, weight: .semibold)); if let l = light { lamp(l, 7) } }
                        Text(call?.title ?? "").font(.system(size: 11.5)).foregroundStyle(Color.dim).lineLimit(1)
                        if let t = call?.text, !t.isEmpty { Text(t).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.88)).lineLimit(2).lineSpacing(1.5).padding(.top, 2) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if let c = call, !b.intro { pill(c.asks ? T("Open", "Ouvrir") : T("Answer", "Répondre")) { b.answer(c) }.padding(.top, 3) }
            }.padding(.horizontal, 20).padding(.top, 10).contentShape(Rectangle()).onTapGesture { if let c = call, !b.intro { b.answer(c) } else { b.toggle() } }
            VStack(spacing: 0) {  // the others, at most two
                ForEach(others) { o in
                    Button { b.answer(o) } label: { Text((o.asks ? T("Also waiting: ", "Attend aussi : ") : T("Also done: ", "Aussi terminé : ")) + o.title).font(.system(size: 11.5)).foregroundStyle(Color.dim).lineLimit(1).frame(maxWidth: .infinity, minHeight: 20, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain).ring(RoundedRectangle(cornerRadius: 5))
                }
            }.padding(.leading, 74).padding(.trailing, 20).padding(.top, others.isEmpty ? 0 : 6).padding(.bottom, others.isEmpty ? 17 : 13)
        }
    }

    /// Opened by a click: the last sessions, and the last answer of one of them.
    private var open: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { b.toggle() } label: {
                HStack(spacing: 9) {
                    Bird(size: 30, moving: !still && light != nil); Text(head).font(.system(size: 14, weight: .semibold)); if let l = light { lamp(l, 7) }
                    Spacer(); Image(systemName: "chevron.up").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.dim)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).ring(RoundedRectangle(cornerRadius: 8)).help(T("Fold", "Replier")).padding(.horizontal, 8)
            if let r = b.shown {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 7) { dot(r.state); Text(r.title).font(.system(size: 13, weight: .semibold)).lineLimit(1); Spacer(minLength: 8); Text(r.detail).font(.system(size: 11)).foregroundStyle(Color.dim).lineLimit(1).fixedSize() }
                    if let t = b.texts[r.id], !t.isEmpty { Text(styled(t)).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.88)).lineLimit(7).lineSpacing(2).frame(maxWidth: .infinity, alignment: .leading) }
                    HStack(spacing: 14) { pill(T("Answer", "Répondre")) { b.answer(Call(id: r.id, title: r.title)) }; Button { b.visit(r.id) } label: { Text(T("Open the session", "Ouvrir la discussion")).font(.system(size: 12)).foregroundStyle(Color.dim).contentShape(Rectangle()) }.buttonStyle(.plain).ring(RoundedRectangle(cornerRadius: 5)) }.padding(.top, 2)
                }.padding(13).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.08)))
                VStack(spacing: 0) {
                    ForEach(b.rows.filter { $0.id != r.id }.prefix(4)) { o in
                        Button { b.pick(o.id) } label: { HStack(spacing: 8) { dot(o.state); Text(o.title).font(.system(size: 12.5)).lineLimit(1); Spacer(minLength: 8); Text(o.detail).font(.system(size: 11)).foregroundStyle(Color.dim).fixedSize() }.frame(minHeight: 27).contentShape(Rectangle()) }.buttonStyle(.plain).ring(RoundedRectangle(cornerRadius: 6))
                    }
                }.padding(.horizontal, 13)
            } else { Text(T("No session yet.", "Aucune discussion pour l'instant.")).font(.system(size: 12.5)).foregroundStyle(Color.dim).padding(.horizontal, 8) }
        }.padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 14)
    }
    private func dot(_ s: Row.State) -> some View {
        Circle().strokeBorder(s == .open || s == .closed ? Color(white: s == .open ? 0.5 : 0.25) : .clear, lineWidth: 1.2).background { Circle().fill(s == .done ? green : s == .asks ? .white : s == .works ? grey : .clear) }.frame(width: 7, height: 7)
            .accessibilityLabel(s == .done ? T("finished", "terminée") : s == .asks ? T("needs your answer", "attend ta réponse") : s == .works ? T("working", "travaille") : s == .open ? T("open", "ouverte") : T("closed", "fermée"))
    }
}
