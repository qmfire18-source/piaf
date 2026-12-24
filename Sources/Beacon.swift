// The message at the notch: when Claude finishes, or needs an answer, the bird flies to the notch, says so, and stays there until you write again.
import AppKit
import SwiftUI

struct Call: Identifiable, Equatable { let id: String, title: String; var text = "", asks = false, app = "VS Code" }  // id: the session

@MainActor final class Beacon: ObservableObject {
    @Published var calls: [Call] = []  // the latest first
    @Published var landed = false
    @Published var telling = false
    @Published var over = false { didSet { if !over, oldValue { fold(after: 1.5) } } }
    @Published var notch = CGSize(width: 0, height: 24)
    var answer: (Call) -> Void = { _ in }
    private var panel: NSPanel?, folding: DispatchWorkItem?

    func call(_ c: Call) {
        calls.removeAll { $0.id == c.id }; calls.insert(c, at: 0); show()
        withAnimation(.spring(response: 0.5, dampingFraction: 0.68)) { landed = true; telling = true }
        fold(after: 9); NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: (c.asks ? T("Claude needs your answer, ", "Claude attend ta réponse, ") : T("Claude is done, ", "Claude a fini, ")) + c.title, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
    func forget(_ id: String) {
        guard calls.contains(where: { $0.id == id }) else { return }
        withAnimation(.easeInOut(duration: 0.3)) { calls.removeAll { $0.id == id }; if calls.isEmpty { landed = false; telling = false } }
        if calls.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { if self.calls.isEmpty { self.panel?.orderOut(nil) } } }
    }
    func tell() { withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) { telling = true }; fold(after: 9) }
    /// The message folds away; the bird and its light stay.
    private func fold(after s: Double) {
        folding?.cancel()
        let w = DispatchWorkItem { [weak self] in guard let self, !self.over else { return }; withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { self.telling = false } }
        folding = w; DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }
    private func show() {
        // the screen with the notch if there is one, else the main one
        guard let s = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        let l = s.auxiliaryTopLeftArea?.maxX, r = s.auxiliaryTopRightArea?.minX
        notch = s.safeAreaInsets.top > 0 ? CGSize(width: (r ?? 0) - (l ?? 0), height: s.safeAreaInsets.top) : CGSize(width: 0, height: 26)
        let mid = l.flatMap { l in r.map { ($0 + l) / 2 } } ?? s.frame.midX, size = NSSize(width: 520, height: 236)
        if panel == nil {
            let p = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
            p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 2); p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false; p.appearance = NSAppearance(named: .darkAqua)
            let v = NSHostingView(rootView: BeaconView(b: self)); v.sizingOptions = []; p.contentView = v; panel = p
        }
        panel?.setFrame(NSRect(x: mid - size.width / 2, y: s.frame.maxY - size.height, width: size.width, height: size.height), display: true); panel?.orderFrontRegardless()
    }
}

struct BeaconView: View {
    @ObservedObject var b: Beacon
    var still = false
    private let green = Color(red: 0.2, green: 0.84, blue: 0.44)
    private var light: Color { b.calls.first?.asks == true ? .white : green }

    var body: some View {
        let side: CGFloat = 40, folded = b.notch.width + side * 2, w: CGFloat = b.telling ? 440 : b.landed ? folded : max(b.notch.width, 1)
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: b.telling ? 26 : 12, bottomTrailingRadius: b.telling ? 26 : 12, style: .continuous)
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                if !b.telling, let c = b.calls.first { perched(c, side).transition(.opacity)
                } else if let c = b.calls.first { VStack(spacing: 0) { message(c) }.padding(.top, b.notch.width > 0 ? b.notch.height : 4).transition(.opacity) }
            }
            .frame(width: w).background { shape.fill(.black) }
            .overlay { shape.stroke(edge, lineWidth: 1.2).opacity(b.landed ? 1 : 0) }
            .clipShape(shape).shadow(color: light.opacity(glow), radius: b.telling ? 20 : 9, y: 3).opacity(b.landed ? 1 : 0)
            .onHover { b.over = $0 }
            .contextMenu { Button(T("Send the bird away", "Renvoyer l'oiseau")) { b.calls.map(\.id).forEach(b.forget) } }
            Spacer(minLength: 0)
        }.frame(width: 520, height: 236, alignment: .top).foregroundStyle(.white)
    }
    private var glow: Double { !b.landed ? 0 : b.telling ? 0.42 : 0.3 }
    private var edge: LinearGradient { LinearGradient(colors: [.clear, light.opacity(b.telling ? 0.55 : 0.75)], startPoint: UnitPoint(x: 0.5, y: b.telling ? 0.45 : 0.3), endPoint: .bottom) }
    private func perched(_ c: Call, _ side: CGFloat) -> some View {
        Button { b.tell() } label: {
            HStack(spacing: 0) { Bird(size: 26).frame(width: side); Spacer(minLength: 0); lamp.frame(width: side) }.frame(height: b.notch.height).contentShape(Rectangle())
        }.buttonStyle(.plain).ring(RoundedRectangle(cornerRadius: 10)).help(c.title).accessibilityLabel(head(c) + ", " + c.title)
    }
    private var lamp: some View {
        ZStack {
            Circle().fill(light).frame(width: 8, height: 8).shadow(color: light, radius: 5).shadow(color: light.opacity(0.7), radius: 10)
            if b.calls.count > 1 { Text("\(b.calls.count)").font(.system(size: 9, weight: .bold)).foregroundStyle(.black).frame(width: 15, height: 15).background(Circle().fill(light)) }
        }
    }
    private func head(_ c: Call) -> String { c.asks ? T("Claude needs your answer", "Claude attend ta réponse") : T("Claude is done", "Claude a fini") }
    @ViewBuilder private func message(_ c: Call) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Bird(size: 46, hello: true).padding(.leading, -5)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) { Text(head(c)).font(.system(size: 14, weight: .semibold)); Circle().fill(light).frame(width: 7, height: 7).shadow(color: light, radius: 4) }
                Text(c.title).font(.system(size: 11.5)).foregroundStyle(Color.dim).lineLimit(1)
                if !c.text.isEmpty { Text(c.text).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.88)).lineLimit(2).lineSpacing(1.5).padding(.top, 2) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button { b.answer(c) } label: { Text(c.asks ? T("Open", "Ouvrir") : T("Answer", "Répondre")).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.black).padding(.horizontal, 13).padding(.vertical, 7).background(Capsule().fill(.white)).contentShape(Capsule()) }.buttonStyle(.plain).ring(Capsule()).padding(.top, 3)
        }.padding(.horizontal, 20).padding(.top, 10).contentShape(Rectangle()).onTapGesture { b.answer(c) }
        VStack(spacing: 0) {  // the others, at most two
            ForEach(b.calls.dropFirst().prefix(2)) { o in
                Button { b.answer(o) } label: { Text((o.asks ? T("Also waiting: ", "Attend aussi : ") : T("Also done: ", "Aussi terminé : ")) + o.title).font(.system(size: 11.5)).foregroundStyle(Color.dim).lineLimit(1).frame(maxWidth: .infinity, minHeight: 20, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain).ring(RoundedRectangle(cornerRadius: 5))
            }
        }.padding(.leading, 74).padding(.trailing, 20).padding(.top, b.calls.count > 1 ? 6 : 0).padding(.bottom, b.calls.count > 1 ? 13 : 17)
    }
}
