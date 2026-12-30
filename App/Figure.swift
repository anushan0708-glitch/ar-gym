import SwiftUI
import FormKit

/// En stilling set fra siden, figuren vender mod højre. Vinkler i grader: 0 = nedad, 90 = fremad, 180 = opad.
/// Lærred: x 0-100, y -10 (øverst) til 100, gulv ved y = 88.
struct Pose {
    var hip: CGPoint
    var torso = 180.0
    var arm = (0.0, 0.0)        // overarm, underarm
    var farArm: (Double, Double)?
    var leg = (0.0, 0.0)        // lår, skinneben
    var farLeg: (Double, Double)?
    var foot = 90.0             // fodens retning
    /// Halv skulderbredde. Over 0 tegnes figuren forfra.
    var wide = 0.0
    /// Fodens retning på det fjerne ben, hvis den er en anden.
    var farFoot: Double?
    /// Ryggens krumning: over 0 runder den op eller bagud, under 0 svajer den.
    var bend = 0.0
    /// Hovedets retning fra skulderen. nil = i forlængelse af ryggen.
    var head: Double?
    /// Kun forfra: underarmen drejer vandret om albuen. 0 = mod dig, 90 = ud til siden, -90 = ind over maven.
    var turn: Double?

    func mixed(_ o: Pose, _ t: Double) -> Pose {
        func m(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        func m(_ a: (Double, Double), _ b: (Double, Double)) -> (Double, Double) { (m(a.0, b.0), m(a.1, b.1)) }
        return Pose(hip: CGPoint(x: m(hip.x, o.hip.x), y: m(hip.y, o.hip.y)), torso: m(torso, o.torso), arm: m(arm, o.arm),
                    farArm: m(farArm ?? arm, o.farArm ?? o.arm), leg: m(leg, o.leg), farLeg: m(farLeg ?? leg, o.farLeg ?? o.leg),
                    foot: m(foot, o.foot), wide: m(wide, o.wide), farFoot: m(farFoot ?? foot, o.farFoot ?? o.foot), bend: m(bend, o.bend),
                    head: head == nil && o.head == nil ? nil : m(head ?? torso, o.head ?? o.torso),
                    turn: turn.flatMap { a in o.turn.map { m(a, $0) } })
    }
}

func pose(_ x: Double, _ y: Double, t: Double = 180, arm: (Double, Double) = (0, 0), far: (Double, Double)? = nil,
          leg: (Double, Double) = (0, 0), farLeg: (Double, Double)? = nil, foot: Double = 90, wide: Double = 0,
          farFoot: Double? = nil, bend: Double = 0, head: Double? = nil, turn: Double? = nil) -> Pose {
    Pose(hip: CGPoint(x: x, y: y), torso: t, arm: arm, farArm: far, leg: leg, farLeg: farLeg, foot: foot, wide: wide,
         farFoot: farFoot, bend: bend, head: head, turn: turn)
}

enum Prop {
    case barbell, barbellBack, barbellHip, dumbbell, handle, wheel, roller, footPlate, backPad, racket, kettlebell, sled
    case cable(Double, Double)
    case cables(Double, Double, Double, Double)
    case line(Double, Double, Double, Double, Double)
    case circle(Double, Double, Double)
}

struct Move {
    let a, b: Pose
    var props: [Prop] = []
    /// Øvelser, der holdes stille: figuren bevæger sig kun en smule.
    var hold = false
}

struct Joints {
    var hip, shoulder, head, elbow, hand, farElbow, farHand, knee, ankle, toe, farKnee, farAnkle, farToe, nearShoulder, farShoulder, nearHip, farHip: CGPoint
    init(_ p: Pose) {
        func go(_ from: CGPoint, _ deg: Double, _ len: Double) -> CGPoint {
            let r = deg * .pi / 180
            return CGPoint(x: from.x + sin(r) * len, y: from.y + cos(r) * len)
        }
        hip = p.hip
        shoulder = go(hip, p.torso, 24)
        head = go(shoulder, p.head ?? p.torso, 8.5)
        nearShoulder = CGPoint(x: shoulder.x + p.wide, y: shoulder.y); farShoulder = CGPoint(x: shoulder.x - p.wide, y: shoulder.y)
        nearHip = CGPoint(x: hip.x + p.wide * 0.6, y: hip.y); farHip = CGPoint(x: hip.x - p.wide * 0.6, y: hip.y)
        let fa = p.farArm ?? p.arm, fl = p.farLeg ?? p.leg
        elbow = go(nearShoulder, p.arm.0, 13); hand = go(elbow, p.arm.1, 13)
        if let turn = p.turn {
            let r = turn * .pi / 180
            hand = CGPoint(x: elbow.x + sin(r) * 13, y: elbow.y + cos(r) * 4)
        }
        farElbow = go(farShoulder, fa.0, 13); farHand = go(farElbow, fa.1, 13)
        knee = go(nearHip, p.leg.0, 19); ankle = go(knee, p.leg.1, 19); toe = go(ankle, p.foot, 6)
        farKnee = go(farHip, fl.0, 19); farAnkle = go(farKnee, fl.1, 19)
        farToe = go(farAnkle, p.wide > 0 ? -(p.farFoot ?? p.foot) : p.farFoot ?? p.foot, 6)
    }
}

struct FigureCanvas: View {
    let move: Move
    let pose: Pose
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width / 100, size.height / 110)
            let ox = (size.width - 100 * s) / 2, oy = (size.height - 110 * s) / 2 + 10 * s
            func pt(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * s, y: oy + p.y * s) }
            func P(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
            func line(_ pts: [CGPoint], _ c: Color, _ w: Double) {
                var path = Path(); path.move(to: pt(pts[0]))
                for p in pts.dropFirst() { path.addLine(to: pt(p)) }
                ctx.stroke(path, with: .color(c), style: StrokeStyle(lineWidth: w * s, lineCap: .round, lineJoin: .round))
            }
            func disc(_ c: CGPoint, _ r: Double, _ color: Color, ring: Color? = nil) {
                let rect = CGRect(x: pt(c).x - r * s, y: pt(c).y - r * s, width: 2 * r * s, height: 2 * r * s)
                ctx.fill(Path(ellipseIn: rect), with: .color(color))
                if let ring { ctx.stroke(Path(ellipseIn: rect), with: .color(ring), lineWidth: 1.6 * s) }
            }
            func bell(_ h: CGPoint, _ color: Color) {
                disc(P(h.x, h.y + 2), 3.4, .clear, ring: color); disc(P(h.x, h.y + 9), 5.6, color)
            }
            let j = Joints(pose)
            let ink = Theme.ink, far = pose.wide > 0 ? Theme.ink : Theme.steel, gear = Theme.steel.opacity(0.75)
            line([P(3, 90.5), P(97, 90.5)], Theme.rail, 1.6)

            // Udstyr bag figuren
            for p in move.props {
                switch p {
                case .line(let x1, let y1, let x2, let y2, let w): line([P(x1, y1), P(x2, y2)], gear, w)
                case .circle(let x, let y, let r): disc(P(x, y), r, .clear, ring: gear)
                case .cable(let x, let y): line([P(x, y), j.hand], gear, 1.2); disc(P(x, y), 2, gear)
                case .cables(let x1, let y1, let x2, let y2):
                    line([P(x1, y1), j.hand], gear, 1.2); line([P(x2, y2), j.farHand], gear, 1.2)
                    disc(P(x1, y1), 2, gear); disc(P(x2, y2), 2, gear)
                case .backPad:
                    // Puden følger ryggen op og ned.
                    let dx = j.shoulder.x - j.hip.x, dy = j.shoulder.y - j.hip.y, l = max(1, (dx * dx + dy * dy).squareRoot())
                    let ox = dy / l * 6.5, oy = -dx / l * 6.5
                    line([P(j.hip.x + ox, j.hip.y + oy), P(j.head.x + ox, j.head.y + oy)], gear, 4.5)
                case .kettlebell: bell(j.farHand, Theme.blue.opacity(0.55))
                case .sled:
                    // Slæden følger hænderne: to stolper, en bund og vægtskiver.
                    let x = j.hand.x + 1.5
                    line([P(x, 34), P(x, 86)], gear, 3); line([P(x - 4, 87), P(x + 21, 87)], gear, 4)
                    line([P(x, 60), P(x + 17, 85)], gear, 2)
                    for y in [82.0, 77.5, 73.0] { line([P(x + 6, y), P(x + 17, y)], Theme.signal, 3.6) }
                default: break
                }
            }
            line([j.farHip, j.farKnee, j.farAnkle, j.farToe], far, 5)
            line([j.farShoulder, j.farElbow, j.farHand], far, 4.2)
            if pose.wide > 0 { line([j.farShoulder, j.nearShoulder], ink, 6); line([j.farHip, j.nearHip], ink, 6) }
            if pose.bend == 0 { line([j.hip, j.shoulder], ink, 7) } else {
                // Krum ryg: kontrolpunktet ligger vinkelret på linjen fra hofte til skulder.
                let dx = j.shoulder.x - j.hip.x, dy = j.shoulder.y - j.hip.y, l = max(1, (dx * dx + dy * dy).squareRoot())
                var path = Path(); path.move(to: pt(j.hip))
                path.addQuadCurve(to: pt(j.shoulder), control: pt(P((j.hip.x + j.shoulder.x) / 2 + dy / l * pose.bend, (j.hip.y + j.shoulder.y) / 2 - dx / l * pose.bend)))
                ctx.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 7 * s, lineCap: .round))
            }
            line([j.nearHip, j.knee, j.ankle, j.toe], ink, 5.6)
            disc(j.head, 5.5, Theme.card, ring: ink)

            // Udstyr i hænderne tegnes sammen med armen, så det ligger rigtigt
            for p in move.props {
                switch p {
                case .barbellBack: disc(j.shoulder, 8, Theme.signal); disc(j.shoulder, 2, Theme.card)
                case .barbellHip: disc(j.hip, 8, Theme.signal); disc(j.hip, 2, Theme.card)
                case .roller: disc(j.ankle, 3.6, Theme.yellow)
                case .footPlate:
                    let dx = j.ankle.x - j.knee.x, dy = j.ankle.y - j.knee.y, l = max(1, (dx * dx + dy * dy).squareRoot())
                    let c = P(j.ankle.x + dx / l * 3, j.ankle.y + dy / l * 3)
                    line([P(c.x - dy / l * 11, c.y + dx / l * 11), P(c.x + dy / l * 11, c.y - dx / l * 11)], Theme.signal, 4)
                default: break
                }
            }
            line([j.nearShoulder, j.elbow, j.hand], ink, 4.6)
            for p in move.props {
                switch p {
                case .barbell: disc(j.hand, 8, Theme.signal); disc(j.hand, 2, Theme.card)
                case .dumbbell:
                    for h in [j.farHand, j.hand] { line([P(h.x - 4, h.y), P(h.x + 4, h.y)], Theme.blue, 5.5) }
                case .kettlebell: bell(j.hand, Theme.blue)
                case .handle: disc(j.hand, 2.6, Theme.blue)
                case .racket:
                    let dx = j.hand.x - j.elbow.x, dy = j.hand.y - j.elbow.y, l = max(1, (dx * dx + dy * dy).squareRoot())
                    line([j.hand, P(j.hand.x + dx / l * 9, j.hand.y + dy / l * 9)], Theme.blue, 2)
                    disc(P(j.hand.x + dx / l * 14, j.hand.y + dy / l * 14), 5.5, .clear, ring: Theme.blue)
                case .wheel: disc(j.hand, 5.5, .clear, ring: Theme.blue); disc(j.hand, 1.6, Theme.blue)
                default: break
                }
            }
        }
    }
}

/// Animeret tegning af en øvelse. Med "Reducer bevægelse" slået til vises start og slut ved siden af hinanden.
struct FigureView: View {
    let exerciseID: String
    var pair = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static func has(_ id: String) -> Bool { Moves.all[id] != nil }

    var body: some View {
        if let m = Moves.all[exerciseID] {
            Group {
                if reduceMotion || pair {
                    HStack(spacing: 0) { FigureCanvas(move: m, pose: m.a); FigureCanvas(move: m, pose: m.b) }
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                        let t = ctx.date.timeIntervalSinceReferenceDate
                        let phase = 0.5 - 0.5 * cos(2 * .pi * t / (m.hold ? 3.6 : 2.6))
                        FigureCanvas(move: m, pose: m.a.mixed(m.b, phase))
                    }
                }
            }
            .aspectRatio(reduceMotion || pair ? 2 / 1.1 : 1 / 1.1, contentMode: .fit)
            .background(Theme.bg, in: RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
            .accessibilityHidden(true)
        }
    }
}

/// Alle figurer på én skærm, start og slut. Åbnes med startargumentet -figures og bruges til at se dem efter.
struct FigureGallery: View {
    var page = 0
    var body: some View {
        let ex = Catalog.shared.exercises.filter { FigureView.has($0.id) }
        let shown = Array(ex.dropFirst(page * 18).prefix(18))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(shown) { e in
                VStack(spacing: 2) {
                    FigureView(exerciseID: e.id, pair: true)
                    Text(e.name).font(.system(size: 9)).lineLimit(1)
                }
            }
        }
        .padding(8).frame(maxHeight: .infinity, alignment: .top).background(Theme.card)
    }
}
