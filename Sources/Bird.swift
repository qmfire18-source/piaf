// The bird of Piaf, drawn here in a square of 100 points, facing right. Its wings really beat, and it turns round for good.
import AppKit
import SwiftUI

private extension CGPoint { init(_ x: Double, _ y: Double) { self.init(x: x, y: y) } }

enum BirdArt {
    static let shoulder = CGPoint(57, 47)
    static let body = Path { p in
        p.move(to: CGPoint(54.5, 36)); p.addCurve(to: CGPoint(67, 25.5), control1: CGPoint(56, 29.5), control2: CGPoint(61, 25.5))  // nape
        p.addCurve(to: CGPoint(79, 34), control1: CGPoint(73, 25.5), control2: CGPoint(77.6, 29))  // forehead
        p.addLine(to: CGPoint(88.6, 38.2)); p.addQuadCurve(to: CGPoint(88.2, 41.2), control: CGPoint(90.8, 39.6)); p.addLine(to: CGPoint(78, 42.6))  // beak
        p.addCurve(to: CGPoint(72.5, 48), control1: CGPoint(76.6, 45), control2: CGPoint(74.8, 46.8))  // throat
        p.addCurve(to: CGPoint(50, 76.5), control1: CGPoint(76, 63), control2: CGPoint(66, 75))  // belly
        p.addCurve(to: CGPoint(46.6, 90.4), control1: CGPoint(49.4, 81), control2: CGPoint(48.6, 86.4)); p.addQuadCurve(to: CGPoint(42.8, 91), control: CGPoint(45.2, 92.6))  // tail: three feathers
        p.addQuadCurve(to: CGPoint(36, 87.4), control: CGPoint(39, 88.2)); p.addQuadCurve(to: CGPoint(31.4, 89.8), control: CGPoint(34.4, 90.6)); p.addQuadCurve(to: CGPoint(28.4, 83.6), control: CGPoint(30.4, 86.8))
        p.addQuadCurve(to: CGPoint(21, 84), control: CGPoint(24.6, 85)); p.addQuadCurve(to: CGPoint(20.4, 80.2), control: CGPoint(18.6, 82.4))
        p.addCurve(to: CGPoint(54.5, 36), control1: CGPoint(36, 66), control2: CGPoint(46, 52)); p.closeSubpath()
    }
    static let wing = Path { p in  // the near one, raised: four feathers on its edge
        p.move(to: CGPoint(63, 45)); p.addCurve(to: CGPoint(15.5, 13.6), control1: CGPoint(54, 27), control2: CGPoint(35, 14.4)); p.addQuadCurve(to: CGPoint(11.6, 17.6), control: CGPoint(11.8, 13.4))
        p.addQuadCurve(to: CGPoint(15.6, 30.4), control: CGPoint(12.2, 25)); p.addQuadCurve(to: CGPoint(21.6, 41.4), control: CGPoint(16.4, 36.8)); p.addQuadCurve(to: CGPoint(31, 50.4), control: CGPoint(25, 47))
        p.addCurve(to: CGPoint(50, 58), control1: CGPoint(37.4, 54.6), control2: CGPoint(43.6, 57.6)); p.addCurve(to: CGPoint(63, 45), control1: CGPoint(58, 58.4), control2: CGPoint(64.4, 52)); p.closeSubpath()
    }
    static let farWing = Path { p in  // drawn with the same strokes as the near one, so that one can become the other
        p.move(to: CGPoint(59, 42)); p.addCurve(to: CGPoint(44.6, 7), control1: CGPoint(61, 27), control2: CGPoint(55, 14.6)); p.addQuadCurve(to: CGPoint(40.6, 9), control: CGPoint(41.6, 5))
        p.addQuadCurve(to: CGPoint(39, 16.2), control: CGPoint(39.5, 12.5)); p.addQuadCurve(to: CGPoint(38.6, 24), control: CGPoint(38.5, 20)); p.addQuadCurve(to: CGPoint(41.8, 35.1), control: CGPoint(38.9, 30))
        p.addCurve(to: CGPoint(50, 44), control1: CGPoint(43.7, 38.5), control2: CGPoint(46.5, 41.5)); p.addCurve(to: CGPoint(59, 42), control1: CGPoint(53, 43.3), control2: CGPoint(56, 42.6)); p.closeSubpath()
    }
    static let front = Path { p in  // the body seen from the front or from behind, with the strokes of the profile
        p.move(to: CGPoint(38, 37)); p.addCurve(to: CGPoint(50, 24.5), control1: CGPoint(38, 29), control2: CGPoint(43, 24.5))
        p.addCurve(to: CGPoint(62, 37), control1: CGPoint(57, 24.5), control2: CGPoint(62, 29))
        p.addLine(to: CGPoint(62, 38)); p.addQuadCurve(to: CGPoint(61.7, 40.4), control: CGPoint(62, 39.2)); p.addLine(to: CGPoint(61, 42.6))
        p.addCurve(to: CGPoint(61.6, 46.5), control1: CGPoint(60.6, 44), control2: CGPoint(60.8, 45.2))
        p.addCurve(to: CGPoint(56, 75.5), control1: CGPoint(68, 54), control2: CGPoint(66, 69))
        p.addCurve(to: CGPoint(59.4, 85), control1: CGPoint(57, 79), control2: CGPoint(58.6, 82)); p.addQuadCurve(to: CGPoint(56.8, 87), control: CGPoint(59.2, 87.4))
        p.addQuadCurve(to: CGPoint(53.4, 86.2), control: CGPoint(54.8, 86)); p.addQuadCurve(to: CGPoint(46.6, 86.2), control: CGPoint(50, 91)); p.addQuadCurve(to: CGPoint(43.2, 87), control: CGPoint(45.2, 86))
        p.addQuadCurve(to: CGPoint(40.6, 85), control: CGPoint(40.8, 87.4)); p.addQuadCurve(to: CGPoint(44, 75.5), control: CGPoint(42.8, 80))
        p.addCurve(to: CGPoint(38, 37), control1: CGPoint(32, 68), control2: CGPoint(31, 50)); p.closeSubpath()
    }

    /// The outline of a wing along its own axis: x from the shoulder (0) to the tip (1), y across, towards the tail.
    private static func along(_ w: Path, _ a: CGPoint) -> [CGPoint] { let l = hypot(a.x, a.y); return w.points.map { let d = CGPoint($0.x - shoulder.x, $0.y - shoulder.y); return CGPoint((d.x * a.x + d.y * a.y) / l / l, (d.x * a.y - d.y * a.x) / l) } }
    private static let near = along(wing, CGPoint(-44, -32)), far = along(farWing, CGPoint(-14.5, -39))

    static func draw(_ c: GraphicsContext, _ size: CGFloat, _ pose: Pose) {
        var g = c; g.scaleBy(x: size / 100, y: size / 100)
        let t = abs(pose.turn), away = pose.turn < 0
        let near = pose.wing(Self.near, from: CGPoint(shoulder.x - 14 * t, shoulder.y), to: CGPoint(-44, -32))
        let far = pose.wing(zip(Self.far, Self.near).map { $0.to($1, t) }, from: shoulder, to: CGPoint(-14.5, -39).to(CGPoint(44, -32), t), side: 1 - 2 * t)
        let front = front.points, body = body.moved { i, p in ((7 ... 9).contains(i) ? p.to(CGPoint(78.5, 38), min(1, 2 * t * t)) : p).to(front[i], t) }  // the beak goes in first
        func cut(_ p: Path) { var h = g; h.blendMode = .destinationOut; h.stroke(p, with: .color(.black), lineWidth: 4.6) }  // a thin gap keeps the shapes apart
        func fill(_ p: Path, _ a: Double, _ b: Double, _ from: CGPoint, _ to: CGPoint) { cut(p); g.fill(p, with: .linearGradient(Gradient(colors: [Color(white: a), Color(white: b)]), startPoint: from, endPoint: to)) }
        func farOne() { fill(far, 0.66 + 0.2 * t, 0.66 + 0.14 * t, CGPoint(80, 12), CGPoint(56, 58)) }
        func nearOne() { fill(near, 1 - 0.14 * t, 0.9 - 0.1 * t, CGPoint(20, 12), CGPoint(56, 58)) }
        func bodyOne() { fill(body, 1, 0.8, CGPoint(60, 24), CGPoint(40, 92)) }
        if t < 0.5 { farOne(); bodyOne(); nearOne() } else if away { bodyOne(); farOne(); nearOne() } else { farOne(); nearOne(); bodyOne() }
        let ink = GraphicsContext.Shading.color(Color(white: 0.06))
        func eye(_ x: Double) {
            if pose.eye > 0.3 { g.fill(Path(ellipseIn: CGRect(x: x - 2.5, y: 33.4 + 2.5 * (1 - pose.eye), width: 5, height: 5 * pose.eye)), with: ink) }
            else { g.stroke(Path { p in p.move(to: CGPoint(x - 3, 36)); p.addQuadCurve(to: CGPoint(x + 3, 36), control: CGPoint(x, 38.6)) }, with: ink, style: StrokeStyle(lineWidth: 1.9, lineCap: .round)) }
        }
        if away { if t < 0.2 { eye(68.9 + 20 * t) }; return }
        eye(68.9 - 24.7 * t); if t > 0.6 { eye(68 - 12.2 * t) }
        if t > 0.5 { let x = 85 - 35 * t; g.fill(Path { p in p.move(to: CGPoint(x - 3.6, 39)); p.addQuadCurve(to: CGPoint(x + 3.6, 39), control: CGPoint(x, 36.6)); p.addLine(to: CGPoint(x, 45)); p.closeSubpath() }, with: .color(Color(white: 0.5))) }
    }
}

/// One drawing of the bird. Its wing is a wave: the tip follows the shoulder a little late, and folds on the way up.
struct Pose: Hashable {
    var beat = 0.0   // 0 the wings are up; they are down at `down`, and up again at 1
    var glide = 0.0  // 1: the wings do not beat, they are held at the angle `held`
    var held = 0.62
    var curl = 0.5   // how much the tips of the held wings go up
    var turn = 0.0   // 0 in profile, 1 facing us, -1 from behind
    var eye = 1.0
    static let down = 0.4, up = 1.42, rest = Pose(glide: 1, held: 1.28, curl: 0), blink = Pose(glide: 1, held: 1.28, curl: 0, eye: 0), asleep = Pose(glide: 1, held: 0.58, curl: 0, eye: 0)

    static func stroke(_ beat: Double) -> Double { let p = beat - floor(beat); return (1 - cos(.pi * (p < down ? p / down : (1 - p) / (1 - down)))) / 2 }  // 0 up, 1 down
    /// The angle of the wing at `u`: 0 at the shoulder, 1 at the tip.
    private func angle(_ u: Double) -> Double { let b = Pose.up - 2.35 * Pose.stroke(beat - 0.08 * u); return b + (held + (Pose.up - held) * curl * u - b) * glide }
    func wing(_ outline: [CGPoint], from s: CGPoint, to tip: CGPoint, side: Double = 1) -> Path {
        let p = beat - floor(beat), fold = 1 - 0.16 * (1 - glide) * (p > Pose.down ? sin(.pi * (p - Pose.down) / (1 - Pose.down)) : 0), t = abs(turn), n = 8
        /// Which way the wing goes at `u`, with the length it seems to have.
        func way(_ u: Double) -> CGPoint {
            let a = angle(max(0, min(1, u))), k = sin(a) - 0.25 * cos(a)
            let x = Double(tip.x) * (1 + (0.1 + 0.2 * t) * (1 - max(0, k))) + (k > 0 ? 0 : -k * (22 * side + (1 - t) * (8 + 0.72 * abs(Double(tip.x)))))  // down, it reaches forward and under the belly
            return CGPoint(x * fold, (k > 0 ? Double(tip.y) * k : (17 * t - 54) * k) * fold)
        }
        let line = (0 ... n).reduce(into: [s]) { l, i in let w = way((Double(i) + 0.5) / Double(n)); l.append(CGPoint(l[i].x + w.x / Double(n), l[i].y + w.y / Double(n))) }
        let mid = sin(angle(0.5)) - 0.25 * cos(angle(0.5)), flat = (mid < 0 ? -1 : 1) * max(0.34, min(mid < 0 ? 0.68 + 0.32 * t : 1, abs(mid) * 1.1)) * (side < 0 ? -1 : 1) * max(0.34, abs(side))
        return BirdArt.wing.moved { i, _ in
            let o = outline[i], u = Double(o.x) * Double(n), j = max(0, min(n - 1, Int(u))), w = way(Double(o.x)), l = max(1, hypot(w.x, w.y)), v = Double(o.y) * flat
            let q = line[j].to(line[j + 1], u - Double(j))
            return CGPoint(Double(q.x) + Double(w.y / l) * v, Double(q.y) - Double(w.x / l) * v)
        }
    }
}

private func smooth(_ x: Double) -> Double { let k = max(0, min(1, x)); return k * k * (3 - 2 * k) }

/// One moment of a flight: a drawing, and where it is.
struct Moment {
    var pose = Pose(), x = 0.0, y = 0.0, tilt = 0.0, scale = 1.0, left = false, alpha = 1.0
}

/// A flight is written once, sixty moments a second, and its drawings are made once, on one sheet. Core Animation plays them: the app itself has nothing to do.
@MainActor final class Flight {
    enum Kind: Hashable { case round(room: Double), hover, landing, perched }
    static let rate = 60.0, beat = 17 / 60.0, cell = 1.4  // the open wings are wider than the bird
    private static var ready: [String: Flight] = [:]
    static func of(_ k: Kind, _ size: Double) -> Flight { let id = "\(k) \(size)"; if let f = ready[id] { return f }; let f = Flight(k, size); ready[id] = f; return f }

    let moments: [Moment], still: Int, loops: Bool, sheet: CGImage?
    private(set) var places: [CGRect] = []  // on the sheet, for each moment
    private init(_ k: Kind, _ size: Double) {
        switch k {
        case .round(let room): moments = Flight.play(2 * Flight.half) { Flight.round($0, size, room) }; still = moments.count / 4; loops = true
        case .hover: moments = Flight.play(3.9) { Flight.hover($0, size) }; still = moments.count * 7 / 10; loops = true
        case .landing: moments = Flight.play(1.25) { Flight.landing($0, size) } + [Moment(pose: .rest, x: size / 2, y: size / 2)]; still = moments.count - 1; loops = false
        case .perched:  // three beats on the spot, then at rest, then the eye shut
            moments = Flight.play(3 * Flight.beat) { t in let b = t / Flight.beat, k = ((b - floor(b)) * 17).rounded() / 17; return Moment(pose: Pose(beat: k == 1 ? 0 : k), x: size / 2, y: size / 2 + (cos(.pi * Pose.stroke(k - 0.07)) - 1) * size * 0.03) }
                + [Pose.rest, .blink].map { Moment(pose: $0, x: size / 2, y: size / 2) }; still = moments.count - 2; loops = false
        }
        var seen: [Pose: Int] = [:], poses: [Pose] = []; let which = moments.map { m in seen[m.pose] ?? { seen[m.pose] = poses.count; poses.append(m.pose); return poses.count - 1 }() }
        let side = (size * Flight.cell).rounded(.up), cols = Int(Double(poses.count).squareRoot().rounded(.up)), rows = (poses.count + cols - 1) / cols
        let r = ImageRenderer(content: Canvas { c, _ in
            for (i, p) in poses.enumerated() {
                let box = CGRect(x: Double(i % cols) * side, y: Double(i / cols) * side, width: side, height: side); var d = c
                d.clip(to: Path(box)); d.translateBy(x: box.minX + (side - size) / 2, y: box.minY + (side - size) / 2); BirdArt.draw(d, size, p)
            }
        }.frame(width: Double(cols) * side, height: Double(rows) * side)); r.scale = 2; sheet = r.cgImage
        places = which.map { CGRect(x: Double($0 % cols) / Double(cols), y: Double($0 / cols) / Double(rows), width: 1 / Double(cols), height: 1 / Double(rows)) }
    }
    private static func play(_ s: Double, _ f: (Double) -> Moment) -> [Moment] { (0 ..< Int((s * rate).rounded())).map { f(Double($0) / rate) } }

    /// Beats, and glides between them: the beat waits, wings up, while they are held out.
    private static func wings(_ t: Double, tempo: Double, glides: [ClosedRange<Double>]) -> Pose {
        var beat = t, hold = 0.0
        for g in glides { beat -= max(0, min(t, g.upperBound) - g.lowerBound); hold = max(hold, smooth((t - g.lowerBound) / 0.22) * (1 - smooth((t - g.upperBound) / 0.12))) }
        beat = (beat / tempo * 360).rounded() / 360; return Pose(beat: beat - floor(beat), glide: (hold * 40).rounded() / 40)
    }
    /// The stroke down carries the body up, a little late.
    private static func lift(_ p: Pose, _ size: Double) -> Double { cos(.pi * Pose.stroke(p.beat - 0.07)) * (1 - p.glide) * size * 0.036 }
    private static func turn(_ far: Double, _ time: Double) -> Double { (smooth(1 - abs(far) / time) * 24).rounded() / 24 }

    /// A circle seen from the side: it goes by close to us, turns its back, comes home further away, and turns to face us. Three beats to climb, a glide to come down.
    static let half = 2.7
    static func path(_ t: Double, _ size: Double, _ room: Double) -> (x: Double, y: Double, near: Double) {
        let a = .pi * t / half; return (size / 2 + room / 2 * (1 - cos(a)), size / 2 + 3.4 + 3.6 * sin(a) - 1.4 * sin(2 * a), sin(a))
    }
    private static func round(_ t: Double, _ size: Double, _ room: Double) -> Moment {
        let w = path(t, size, room), left = t >= half, end = (t / half).rounded()
        var p = wings(left ? t - half : t, tempo: 0.3, glides: [0.9 ... 1.8]); let k = turn(t - end * half, 0.45); p.turn = end == 1 ? -k : k
        let lean = 4 + 10 * abs(w.near) - 5 * cos(2 * .pi * t / half)  // it leans into its speed, and a little more on the way down
        return Moment(pose: p, x: w.x, y: w.y + lift(p, size), tilt: (left ? -lean : lean) * (1 - k) + 12 * p.turn, scale: 0.9 + 0.1 * w.near, left: left)
    }
    /// The same flight without room for it.
    private static func hover(_ t: Double, _ size: Double) -> Moment {
        let p = wings(t, tempo: 0.3, glides: [0.6 ... 1.3, 2.2 ... 3.3]), a = 2 * .pi * t / 3.9
        return Moment(pose: p, x: size / 2 + 0.8 * sin(a), y: size / 2 + 0.6 + lift(p, size) - 0.9 * sin(2 * a), tilt: 5 - 4 * cos(2 * a))
    }
    /// Out of the notch, a turn to face us, wings wide open to brake, and it settles.
    private static func landing(_ t: Double, _ size: Double) -> Moment {
        let q = min(1, t / 0.95), far = pow(1 - q, 3), settle = max(0, min(1, (t - 0.88) / 0.37)), k = turn(t - 0.52, 0.26), left = t < 0.52
        var p = wings(t, tempo: 0.2, glides: [0.6 ... 9]); p.curl = 0; p.held = ((Pose.rest.held - 0.5 * sin(.pi * settle) * (1 - settle)) * 40).rounded() / 40; p.turn = k
        let lean = left ? -14 : -16 * (1 - smooth((t - 0.6) / 0.4))
        return Moment(pose: p, x: size * (0.5 + 0.95 * far - 0.1 * sin(.pi * q)), y: size * (0.5 - 0.72 * (1 - smooth(q)) + 0.05 * sin(.pi * settle)) + lift(p, size), tilt: lean * (1 - k) + 10 * k, scale: 1 - 0.45 * far, left: left, alpha: smooth(t / 0.12))
    }
}

/// At rest it holds its wings up, blinks, and beats them now and then. Asleep, it does not move at all. To say hello, it flies in and lands.
struct Bird: View {
    var size: CGFloat = 24, awake = true, hello = false, moving = true
    @State private var landed = false
    private var calm: Bool { !moving || !awake || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    var body: some View {
        ZStack {
            if calm { Canvas { c, _ in BirdArt.draw(c, size, awake ? .rest : .asleep) } } else { Flying(kind: hello && !landed ? .landing : .perched, size: size, room: 0, moving: true).id(landed) }
        }.frame(width: size, height: size).task { guard hello, !landed else { return }; try? await Task.sleep(for: .seconds(1.3)); landed = true }
    }
}

/// While Claude works, it flies in circles and leaves a dotted line behind it. Without room, it flies on the spot.
struct WorkingBird: View {
    var size: CGFloat = 26, room: CGFloat = 64, moving = true
    var body: some View { Flying(kind: room > 0 ? .round(room: room) : .hover, size: size, room: room, moving: moving) }
}

private struct Flying: NSViewRepresentable {
    let kind: Flight.Kind, size: CGFloat, room: CGFloat, moving: Bool
    func makeNSView(context: Context) -> FlightView { FlightView(kind, size, room) }
    func updateNSView(_ v: FlightView, context: Context) { v.moving = moving }
    func sizeThatFits(_ p: ProposedViewSize, nsView: FlightView, context: Context) -> CGSize? { nsView.intrinsicContentSize }
}

final class FlightView: NSView {
    private let flight: Flight, kind: Flight.Kind; private var next: DispatchWorkItem?
    private let all: NSSize, bird = CALayer(), carrier = CALayer(); private var trail: [CALayer] = []
    var moving = false { didSet { if moving != oldValue { play() } } }
    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { all }

    init(_ kind: Flight.Kind, _ size: CGFloat, _ room: CGFloat) {
        flight = .of(kind, size); self.kind = kind; all = NSSize(width: room + size, height: size + (kind == .landing || kind == .perched ? 0 : room > 0 ? 7 : 2)); super.init(frame: NSRect(origin: .zero, size: all)); wantsLayer = true
        if room > 0 {
            let n = 24, lap = 2 * Flight.half
            trail = (0 ..< n).map { i in
                let w = Flight.path(Double(i) / Double(n) * lap, size, room), d = CALayer(), s = 1.7 + 0.4 * w.near
                d.frame = CGRect(x: w.x - s / 2, y: w.y + size * 0.1 - s / 2, width: s, height: s); d.cornerRadius = s / 2; d.backgroundColor = .white; d.opacity = i < n / 4 ? 0.09 * Float(i) : 0; layer?.addSublayer(d); return d
            }
        }
        let side = (size * Flight.cell).rounded(.up), m = flight.moments[flight.still]
        carrier.bounds = CGRect(x: 0, y: 0, width: side, height: side); carrier.position = CGPoint(x: m.x, y: m.y); carrier.setAffineTransform(CGAffineTransform(rotationAngle: m.tilt * .pi / 180))
        bird.frame = carrier.bounds; bird.contents = flight.sheet; bird.contentsScale = 2; bird.contentsRect = flight.places[flight.still]; carrier.addSublayer(bird); layer?.addSublayer(carrier)
    }
    required init?(coder: NSCoder) { nil }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); play() }

    /// At rest: between two beats nothing is drawn, and nothing runs.
    private func perch() {
        func then(_ s: Double, _ f: @escaping (FlightView) -> Void) { let w = DispatchWorkItem { [weak self] in if let self { f(self) } }; next = w; DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w) }
        func eye(_ shut: Bool) { CATransaction.begin(); CATransaction.setDisableActions(true); bird.contentsRect = flight.places[flight.still + (shut ? 1 : 0)]; CATransaction.commit() }
        then(.random(in: 2 ... 4)) { v in eye(true); then(0.13) { _ in eye(false); then(.random(in: 0.6 ... 2.4)) { v in
            let n = Int.random(in: 1 ... 3), k = Array(v.flight.moments.indices.prefix(n * 17)) + [v.flight.still], time = Double(k.count) / Flight.rate
            for (l, path, all) in [(v.bird, "contentsRect", k.map { v.flight.places[$0] as Any }), (v.carrier, "position", k.map { CGPoint(x: v.flight.moments[$0].x, y: v.flight.moments[$0].y) as Any })] {
                let a = CAKeyframeAnimation(keyPath: path); a.values = all; a.duration = time; a.calculationMode = path == "position" ? .linear : .discrete; l.add(a, forKey: path)
            }
            then(time) { $0.perch() }
        } } }
    }
    private func play() {
        for l in [bird, carrier] + trail { l.removeAllAnimations() }; next?.cancel()
        guard moving, window != nil else { return }; if kind == .perched { return perch() }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {  // it stays where it is, and breathes
            guard flight.loops else { return }
            let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 1; a.toValue = 0.5; a.duration = 1.2; a.autoreverses = true; a.repeatCount = .infinity; a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut); bird.add(a, forKey: "breath"); return
        }
        let m = flight.moments, time = Double(m.count) / Flight.rate
        func keys(_ l: CALayer, _ path: String, _ v: [Any], _ mode: CAAnimationCalculationMode = .linear) {
            let a = CAKeyframeAnimation(keyPath: path); a.values = mode == .linear ? v + [flight.loops ? v[0] : v[v.count - 1]] : v; a.duration = time; a.calculationMode = mode; a.repeatCount = flight.loops ? .infinity : 1; l.add(a, forKey: path)
        }
        keys(bird, "contentsRect", flight.places, .discrete); keys(bird, "transform.scale.x", m.map { $0.left ? -1.0 : 1.0 }, .discrete)
        keys(carrier, "position", m.map { CGPoint(x: $0.x, y: $0.y) }); keys(carrier, "transform.rotation.z", m.map { $0.tilt * .pi / 180 }); keys(carrier, "transform.scale", m.map(\.scale))
        if !flight.loops { keys(carrier, "opacity", m.map(\.alpha)) }
        for (i, d) in trail.enumerated() {  // a dot where it has just been, that fades away
            let a = CAKeyframeAnimation(keyPath: "opacity"); a.values = [0, 0.55, 0, 0]; a.keyTimes = [0, 0.02, 0.24, 1]; a.duration = time; a.repeatCount = .infinity
            a.timeOffset = time * (1 - Double(i) / Double(trail.count)) - 0.2; d.add(a, forKey: "fade")
        }
    }
}

private extension CGPoint { func to(_ p: CGPoint, _ t: Double) -> CGPoint { CGPoint(x + (p.x - x) * t, y + (p.y - y) * t) } }
private extension Path {
    func moved(_ f: (Int, CGPoint) -> CGPoint) -> Path {
        var r = Path(), i = -1; func m(_ p: CGPoint) -> CGPoint { i += 1; return f(i, p) }
        forEach { e in switch e {
        case .move(let p): r.move(to: m(p))
        case .line(let p): r.addLine(to: m(p))
        case .quadCurve(let p, let c): let q = m(p); r.addQuadCurve(to: q, control: m(c))
        case .curve(let p, let a, let b): let q = m(p), c = m(a); r.addCurve(to: q, control1: c, control2: m(b))
        case .closeSubpath: r.closeSubpath()
        } }
        return r
    }
    var points: [CGPoint] { var a: [CGPoint] = []; _ = moved { _, p in a.append(p); return p }; return a }
}
