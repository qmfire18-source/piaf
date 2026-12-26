// Black, white and grey. Green only says « finished », red only says « failed ».
import SwiftUI

extension Color { static let done = Color(red: 0.2, green: 0.84, blue: 0.44), ink = Color(white: 0.095), dim = Color(white: 0.62) }

struct Ring<S: InsettableShape>: ViewModifier {  // where the keyboard is
    let shape: S; @FocusState private var on: Bool; @Environment(\.controlActiveState) private var window
    func body(content: Content) -> some View { content.focused($on).focusEffectDisabled().overlay { if on, window == .key { shape.strokeBorder(.white, lineWidth: 1.5) } } }
}
extension View { func ring(_ s: some InsettableShape) -> some View { modifier(Ring(shape: s)) } }

struct Dot: View {  // the state of the session, told by the bird
    let busy: Bool, done: Bool, open: Bool; var moving = true
    var body: some View {
        ZStack(alignment: .topTrailing) {
            if busy { WorkingBird(size: 25, room: 0, moving: moving) } else { Bird(size: 25, awake: open, moving: moving).opacity(open ? 1 : 0.55) }
            if done, !busy { Circle().fill(Color.done).frame(width: 7, height: 7).shadow(color: .done, radius: 4).offset(x: 3, y: -1) }
        }.frame(width: 26, height: 27).accessibilityElement(children: .ignore).accessibilityLabel(busy ? T("Claude is working", "Claude travaille") : done ? T("Finished", "Terminé") : open ? T("Ready", "Prête") : T("Closed", "Fermée"))
    }
}
struct RoundButton: View {
    let icon: String, help: String; var filled = false; let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: action) { Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(filled ? Color.ink : .white).frame(width: 30, height: 30).background(Circle().fill(filled ? Color.white : .white.opacity(over ? 0.17 : 0.07))).contentShape(Circle()) }
            .buttonStyle(.plain).ring(Circle()).onHover { over = $0 }.help(help).accessibilityLabel(help)
    }
}

struct BarView: View {
    @ObservedObject var bar: Bar
    var still = false  // for pictures
    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    var body: some View {
        content
            .foregroundStyle(.white)
            .background { shape.fill(Color.ink.opacity(still ? 1 : 0.9)).background(.ultraThinMaterial, in: shape) }
            .overlay(shape.strokeBorder(LinearGradient(colors: bar.pinned && !bar.typing ? [.white.opacity(0.3), .white.opacity(0.07), .white.opacity(0.24)] : [.white.opacity(bar.typing ? 0.3 : 0.14)], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay { if isDone, !bar.busy { shape.strokeBorder(Color.done.opacity(0.7), lineWidth: 1.5).blur(radius: 0.6); shape.strokeBorder(Color.done.opacity(0.35), lineWidth: 7).blur(radius: 7) } }
            .animation(.easeInOut(duration: 0.5), value: isDone)
            .clipShape(shape).onHover { bar.over = $0 }
            .environment(\.openURL, OpenURLAction { bar.follow($0) })
            .onExitCommand { bar.release() }
    }
    private var isDone: Bool { bar.fresh != nil || bar.session.map { bar.done.contains($0.id) } == true }
    private var title: String { bar.session?.title ?? T("New session", "Nouvelle discussion") }
    /// While a message is being written, the bar is for the message: the rest steps aside.
    private var writing: Bool { !bar.expanded && (bar.listening || bar.draft.count > 24 || bar.draft.contains("\n")) }

    /// One text field for every shape of the bar: it keeps the keyboard and the text while the rest changes around it.
    private var content: some View {
        VStack(spacing: 0) {
            if bar.pinned, bar.low { if bar.notice.text.isEmpty, bar.draft.count < 40, !bar.draft.contains("\n") { glance } } else if bar.expanded { talk } else if let m = bar.fresh {
                Button { bar.expand(true) } label: { Text(styled(m.text)).font(.system(size: 13)).lineSpacing(2).lineLimit(5).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
                    .buttonStyle(.plain).ring(RoundedRectangle(cornerRadius: 8)).help(T("Read everything", "Tout lire")).padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 4)
            }
            notice
            if writing { Text(T("To: ", "À : ") + title).font(.system(size: 11.5)).foregroundStyle(Color.dim).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 47).padding(.trailing, 18).padding(.top, 10).padding(.bottom, -5) }
            input
        }
        .fixedSize(horizontal: false, vertical: !bar.expanded)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !bar.expanded { bar.fit($0) } }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
    private var talk: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                // it leaves its perch to fly in the conversation while Claude works
                Dot(busy: false, done: false, open: bar.session?.isOpen ?? true, moving: bar.inSight && !still).opacity(bar.busy || isDone ? 0 : 1).accessibilityHidden(bar.busy || isDone).frame(width: bar.busy || isDone ? 0 : 26)
                picker.font(.system(size: 13, weight: .semibold)); Spacer(minLength: 0)
                RoundButton(icon: "arrow.up.forward.app", help: T("Open this session (⌘O)", "Ouvrir cette discussion (⌘O)")) { bar.open() }
                more
                if bar.pinned { RoundButton(icon: "macwindow.on.rectangle", help: T("Float above the windows (or drag it)", "Détacher, au-dessus des fenêtres (ou fais-le glisser)")) { bar.float(); bar.show() } }
                else { RoundButton(icon: "chevron.down", help: T("Back to the bar (⌘E)", "Revenir à la barre (⌘E)")) { bar.expand(false) }; home }
            }.padding(.horizontal, 14).padding(.vertical, 10).animation(.easeInOut(duration: 0.3), value: bar.busy)
            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
            GeometryReader { g in ScrollViewReader { s in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if bar.session == nil, bar.shown.isEmpty, !bar.busy { Text(T("Nothing here yet. Write to Claude below.", "Rien pour l'instant. Écris à Claude juste en dessous.")).font(.system(size: 13)).foregroundStyle(Color.dim) }
                        ForEach(bar.shown) { Bubble(m: $0).equatable() }
                        if isDone, !bar.busy { HStack(spacing: 6) { Bird(size: 22, moving: bar.inSight && !still); Text(T("Claude is done, your turn", "Claude a fini, à toi")).font(.system(size: 12, weight: .medium)).foregroundStyle(Color(red: 0.35, green: 0.87, blue: 0.54)) } }
                        if bar.busy { HStack(spacing: 10) { WorkingBird(size: 26, room: 70, moving: bar.inSight && !still); Text(T("Claude is working", "Claude travaille")).font(.system(size: 12)).foregroundStyle(Color.dim) } }
                        Color.clear.frame(height: 1).id("end").onGeometryChange(for: Bool.self) { $0.frame(in: .named("talk")).minY < g.size.height + 60 } action: { if $0 { bar.reading = false } }
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                }.coordinateSpace(.named("talk")).defaultScrollAnchor(.bottom)
                    // a new answer shows from its first line; nothing moves while you read further up
                    .onChange(of: bar.shown.last?.id, initial: true) { guard !bar.reading, let m = bar.shown.last else { return }; for d in [0.05, 0.35] { DispatchQueue.main.asyncAfter(deadline: .now() + d) { if m.mine { s.scrollTo("end", anchor: .bottom) } else { s.scrollTo(m.id, anchor: .top) } } } }
            } }
        }
    }
    /// The small widget: which session, and one line on where it is.
    private var glance: some View {
        HStack(spacing: 10) {
            Dot(busy: bar.busy, done: isDone, open: bar.session?.isOpen ?? true, moving: bar.inSight && !still)
            VStack(alignment: .leading, spacing: 2) {
                picker.font(.system(size: 13, weight: .semibold))
                Text(situation).font(.system(size: 11.5)).foregroundStyle(isDone && !bar.busy ? Color(red: 0.35, green: 0.87, blue: 0.54) : Color.dim).lineLimit(1)
            }
            Spacer(minLength: 0); more
            RoundButton(icon: "macwindow.on.rectangle", help: T("Read and answer above the windows (or drag it)", "Lire et répondre au-dessus des fenêtres (ou fais-la glisser)")) { bar.toggle() }
        }.padding(.horizontal, 14).frame(maxHeight: .infinity)
    }
    private var situation: String {
        if bar.busy { return T("Claude is working", "Claude travaille") }
        if isDone { return T("Claude is done, your turn", "Claude a fini, à toi") }
        if let m = bar.shown.last(where: { !$0.mine }) { return String(styled(m.text).characters).split(separator: "\n").first.map(String.init) ?? "" }
        return T("Nothing here yet", "Rien pour l'instant")
    }
    private var more: some View {  // the same menu as a right click
        Button { bar.openMenu() } label: { Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.dim).frame(width: 20, height: 30).contentShape(Rectangle()) }
            .buttonStyle(.plain).ring(RoundedRectangle(cornerRadius: 6)).help(T("Menu", "Menu")).accessibilityLabel(T("Menu", "Menu"))
    }
    private var home: some View { RoundButton(icon: "xmark", help: T("Put away on the desktop (\(bar.shortcut) brings it back)", "Ranger sur le bureau (\(bar.shortcut) la rappelle)")) { bar.pin() } }
    private var picker: some View {
        Menu {
            ForEach(bar.sessions) { s in Button { bar.choose(s.id) } label: { Text("\(s.id == bar.session?.id ? "✓ " : "")\(s.title)"); Text([URL(fileURLWithPath: s.folder).lastPathComponent, s.app, s.isBusy ? T("working", "travaille") : s.isOpen ? T("open", "ouverte") : s.date.formatted(.relative(presentation: .named))].joined(separator: ", ")) } }
            Divider(); Button { bar.choose(Bar.new) } label: { Text(T("New session", "Nouvelle discussion")); Text(T("in ", "dans ") + URL(fileURLWithPath: bar.folder).lastPathComponent) }
            Button(T("New session in another folder…", "Nouvelle discussion dans un autre dossier…")) { bar.pickFolder() }
        } label: { Text(title).lineLimit(1) }
            .menuStyle(.borderlessButton).ring(RoundedRectangle(cornerRadius: 6)).help(T("Choose the session", "Choisir la discussion"))
    }
    @ViewBuilder private var notice: some View {
        if !bar.notice.text.isEmpty {
            let stack = bar.pinned || !bar.notice.other.isEmpty, l = stack ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 7)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
            l {
                Text(bar.notice.text).foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 16) {
                    if !bar.notice.other.isEmpty { Button(action: bar.notice.instead) { Text(bar.notice.other).foregroundStyle(Color.dim).lineLimit(1).fixedSize().contentShape(Rectangle()) }.buttonStyle(.plain).ring(RoundedRectangle(cornerRadius: 5)) }
                    if !bar.notice.button.isEmpty { Button(action: bar.notice.act) { Text(bar.notice.button).fontWeight(.semibold).lineLimit(1).fixedSize().contentShape(Rectangle()) }.buttonStyle(.plain).ring(RoundedRectangle(cornerRadius: 5)) }
                }
            }.font(.system(size: 11.5)).padding(.horizontal, 18).padding(.top, 10)
        }
    }
    private var prompt: String {
        if bar.preparing { return T("One second…", "Une seconde…") }
        if bar.listening { return T("I am listening, speak", "Je t'écoute, parle") }
        if bar.busy, !bar.expanded { return T("Claude is working", "Claude travaille") }
        return T("Write to Claude", "Écris à Claude") + (bar.knowsShortcut ? "" : "  \(bar.shortcut)")
    }
    private var input: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if !bar.expanded { Dot(busy: bar.busy, done: isDone, open: bar.session?.isOpen ?? true, moving: bar.inSight && !still).padding(.bottom, 1) }
            if !bar.expanded, !writing { picker.font(.system(size: 12.5, weight: .medium)).frame(maxWidth: 128, alignment: .leading).fixedSize(horizontal: true, vertical: false).padding(.bottom, 7); Rectangle().fill(.white.opacity(0.14)).frame(width: 1, height: 18).padding(.bottom, 6) }
            Field(bar: bar, prompt: prompt, lines: bar.pinned ? (bar.low ? 4 : 5) : bar.expanded ? 8 : 10)
                .overlay(alignment: .topLeading) { if bar.draft.isEmpty { Text(prompt).font(.system(size: 14)).foregroundStyle(Color.dim).lineLimit(1).allowsHitTesting(false).accessibilityHidden(true) } }
                .padding(.vertical, 6.5).padding(.leading, bar.expanded ? 5 : 0)
            if bar.listening { Listening(bar: bar, meter: bar.meter) } else { RoundButton(icon: "mic.fill", help: T("Dictate (⌘D, or ⌃⌥V from anywhere)", "Dicter (⌘D, ou ⌃⌥V de partout)")) { bar.dictate() }.opacity(bar.preparing ? 0.5 : 1) }
            if !bar.expanded, !writing { more; RoundButton(icon: "chevron.up", help: T("Show the conversation (⌘E)", "Voir la conversation (⌘E)")) { bar.expand(true) }; home }
            if bar.canStop { RoundButton(icon: "stop.fill", help: T("Stop Claude", "Arrêter Claude"), filled: true) { bar.stop() } }
            else { RoundButton(icon: "arrow.up", help: T("Send (Return)", "Envoyer (Entrée)"), filled: true) { bar.send(); bar.focusRequest += 1 }.opacity(bar.draft.isEmpty ? 0.45 : 1) }
        }.padding(.horizontal, 13).padding(.vertical, 11)
    }
}
@MainActor final class Meter: ObservableObject {
    @Published var levels = [Float](repeating: 0, count: 7)  // the last sounds, the newest at the end
    func add(_ l: Float) { levels = levels.dropFirst() + [l] }
    func clear() { levels = levels.map { _ in 0 } }
}
/// The microphone is open: your voice moves in it, and a click stops it. It is the only thing drawn again at each sound.
struct Listening: View {
    @ObservedObject var bar: Bar
    @ObservedObject var meter: Meter
    var body: some View {
        Button { bar.dictate() } label: {
            HStack(spacing: 8) {
                HStack(spacing: 2) { ForEach(Array(meter.levels.enumerated()), id: \.offset) { _, l in Capsule().frame(width: 2.5, height: 4 + 14 * CGFloat(l).squareRoot()) } }.frame(height: 18).animation(.easeOut(duration: 0.1), value: meter.levels)
                Image(systemName: "stop.fill").font(.system(size: 11))
            }.foregroundStyle(Color.ink).padding(.horizontal, 11).frame(height: 30).background(Capsule().fill(.white)).contentShape(Capsule())
        }.buttonStyle(.plain).ring(Capsule()).opacity(bar.finishing ? 0.5 : 1).help(T("Listening. Click to stop (⌘D)", "J'écoute. Clique pour arrêter (⌘D)")).accessibilityLabel(T("Listening, stop", "J'écoute, arrêter"))
    }
}
