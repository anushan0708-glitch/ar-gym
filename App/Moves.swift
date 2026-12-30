import Foundation

/// Start- og slutstilling for hver øvelse. Se Figure.swift for vinkler og lærred.
enum Moves {
    private static let stand = pose(50, 50)
    private static let flatBench: [Prop] = [.line(24, 67, 62, 67, 4), .line(30, 67, 30, 88, 2.5), .line(56, 67, 56, 88, 2.5)]
    private static let seat: [Prop] = [.line(34, 71, 52, 71, 4), .line(36, 40, 36, 71, 3.5), .line(43, 71, 43, 88, 2.5)]
    private static func lying(_ arm: (Double, Double)) -> Pose { pose(60, 62, t: 270, arm: arm, leg: (70, 0)) }
    private static func squat(_ arm: (Double, Double), _ armB: (Double, Double)) -> (Pose, Pose) {
        (pose(50, 50, arm: arm), pose(38, 68, t: 150, arm: armB, leg: (80, -15)))
    }

    /// Vinkler for to lige lange led, så enden rammer et bestemt punkt. bend 1 = knæet peger frem, -1 = bagud.
    private static func reach(_ from: (Double, Double), _ to: (Double, Double), _ len: Double = 19, bend: Double = 1) -> (Double, Double) {
        let dx = to.0 - from.0, dy = to.1 - from.1, d = min(2 * len, (dx * dx + dy * dy).squareRoot())
        let mid = atan2(dx, dy) * 180 / .pi, half = acos(d / 2 / len) * 180 / .pi * bend
        return (mid + half, mid - half)
    }

    static let all: [String: Move] = {
        var m: [String: Move] = [:]
        // Bryst
        m["baenkpres"] = Move(a: lying((180, 180)), b: lying((60, 185)), props: flatBench + [.barbell])
        m["haandvaegt_pres"] = Move(a: lying((180, 180)), b: lying((60, 185)), props: flatBench + [.dumbbell])
        m["skraa_pres"] = Move(a: pose(56, 66, t: 220, arm: (180, 180), leg: (80, 0)), b: pose(56, 66, t: 220, arm: (60, 180), leg: (80, 0)),
                               props: [.line(58, 69, 38, 44, 4), .line(54, 71, 68, 71, 4), .line(60, 71, 60, 88, 2.5), .dumbbell])
        m["brystpres_maskine"] = Move(a: pose(42, 66, t: 185, arm: (-60, 85), leg: (85, 0)), b: pose(42, 66, t: 185, arm: (85, 90), leg: (85, 0)),
                                      props: seat + [.handle])
        m["flyes"] = Move(a: pose(50, 50, arm: (105, 105), far: (-105, -105), leg: (5, 0), farLeg: (-5, 0), wide: 7),
                          b: pose(50, 50, arm: (30, -50), far: (-30, 50), leg: (5, 0), farLeg: (-5, 0), wide: 7),
                          props: [.cables(94, 6, 6, 6), .line(94, 4, 94, 88, 2.5), .line(6, 4, 6, 88, 2.5)])
        m["armboejning"] = Move(a: pose(48, 71.3, t: 112.8, leg: (-67.2, -67.2), foot: 0), b: pose(50.8, 82.3, t: 95.6, arm: (-100, 38), leg: (-84.4, -84.4), foot: 0))
        m["dips"] = Move(a: pose(50, 46, t: 170, leg: (0, -70)), b: pose(50, 58, t: 160, arm: (-80, 39), leg: (0, -70)),
                         props: [.line(40, 50, 68, 50, 3), .line(44, 50, 44, 88, 2.5), .line(64, 50, 64, 88, 2.5)])
        // Ryg
        // Bund: hoften højt og bagud, let bøjede knæ, flad ryg, stangen ved skinnebenet. Top: helt oprejst.
        m["doedloeft"] = Move(a: pose(39.2, 55.8, t: 103, leg: (45, -8)), b: pose(50, 50), props: [.barbell])
        m["pullups"] = Move(a: pose(50, 62, arm: (180, 180), leg: (0, -80)), b: pose(50, 46, arm: (113, 247), leg: (0, -80)),
                            props: [.line(30, 12, 70, 12, 3.5), .line(30, 12, 30, 88, 2.5), .line(70, 12, 70, 88, 2.5)])
        m["pulldown"] = Move(a: pose(46, 66, t: 190, arm: (170, 170), leg: (85, 0)), b: pose(46, 66, t: 190, arm: (35, 177), leg: (85, 0)),
                             props: [.line(38, 71, 56, 71, 4), .line(47, 71, 47, 88, 2.5), .cable(47, -6), .handle])
        m["roning_kabel"] = Move(a: pose(40, 70, t: 170, arm: (75, 75), leg: (85, 25)), b: pose(40, 70, t: 185, arm: (-40, 90), leg: (85, 25)),
                                 props: [.line(28, 75, 50, 75, 4), .line(39, 75, 39, 88, 2.5), .line(70, 78, 70, 90, 3), .cable(92, 58), .line(92, 40, 92, 88, 2.5), .handle])
        m["roning_stang"] = Move(a: pose(40, 54, t: 115, leg: (25, -12)), b: pose(40, 54, t: 115, arm: (-70, 20), leg: (25, -12)), props: [.barbell])
        m["roning_haandvaegt"] = Move(a: pose(40, 54, t: 115, far: (0, 0), leg: (25, -12)), b: pose(40, 54, t: 115, arm: (-70, 20), far: (0, 0), leg: (25, -12)),
                                      props: [.line(52, 72, 84, 72, 4), .line(58, 72, 58, 88, 2.5), .line(80, 72, 80, 88, 2.5), .handle])
        m["rygstraek"] = Move(a: pose(46, 56, t: 50, arm: (225, 70), leg: (-35, -35)), b: pose(46, 56, t: 145, arm: (325, 170), leg: (-35, -35)),
                              props: [.line(38, 54, 52, 64, 5), .line(45, 60, 45, 88, 2.5), .line(20, 88, 30, 80, 3)])
        m["face_pull"] = Move(a: pose(40, 50, t: 185, arm: (95, 100), leg: (6, 0), farLeg: (-8, 0)), b: pose(40, 50, t: 190, arm: (120, 250), leg: (6, 0), farLeg: (-8, 0)),
                              props: [.cable(92, 20), .line(92, 4, 92, 88, 2.5)])
        // Ben
        let sq = squat((-30, 170), (-10, 150))
        m["squat"] = Move(a: sq.0, b: sq.1, props: [.barbellBack])
        let gob = squat((20, 150), (45, 130))
        m["goblet"] = Move(a: gob.0, b: gob.1, props: [.handle])
        // Ryggen mod en skrå pude, fødderne skubber pladen skråt opad langs skinnen.
        m["benpres"] = Move(a: pose(34, 78, t: 225, arm: (20, 60), leg: (186.3, 83.7)), b: pose(34, 78, t: 225, arm: (20, 60), leg: (135, 135)),
                            props: [.line(38, 83, 13, 58, 5), .line(28, 86, 46, 86, 4), .line(37, 86, 37, 90, 2.5), .line(46, 86, 92, 40, 2), .footPlate])
        // Ryggen glider på skrå skinner, og fødderne står på en skrå plade.
        m["hack_squat"] = Move(a: pose(45.9, 49.6, t: 205, arm: (60, 190), leg: (25, 25), foot: 115), b: pose(53.1, 65, t: 205, arm: (60, 190), leg: (81.4, -31.4), foot: 115),
                               props: [.line(17, 6, 58, 94, 2.5), .line(17, 6, 17, 90, 2.5), .line(59, 92, 78, 83, 3.5), .backPad])
        m["rdl"] = Move(a: stand, b: pose(42, 52, t: 105, leg: (20, 5)), props: [.barbell])
        m["lunges"] = Move(a: stand, b: pose(50, 64, leg: (75, 0), farLeg: (-20, -80)), props: [.dumbbell])
        m["bencurl"] = Move(a: pose(52, 60, t: 92, arm: (30, 100), leg: (-90, -90), foot: 0), b: pose(52, 60, t: 92, arm: (30, 100), leg: (-90, -200), foot: -110),
                            props: [.line(30, 65, 82, 65, 4), .line(38, 65, 38, 88, 2.5), .line(76, 65, 76, 88, 2.5), .roller])
        m["benstraek"] = Move(a: pose(42, 62, t: 190, arm: (15, 80), leg: (88, 0)), b: pose(42, 62, t: 190, arm: (15, 80), leg: (88, 85), foot: 175),
                              props: [.line(34, 67, 58, 67, 4), .line(36, 38, 36, 67, 3.5), .line(46, 67, 46, 88, 2.5), .roller])
        m["hip_thrust"] = Move(a: pose(48, 78, t: 228.4, arm: (48, 48), leg: (117.5, 9.4)), b: pose(51, 63, t: 267.7, arm: (88, 88), leg: (71.6, -3)),
                               props: [.line(14, 64, 32, 64, 4), .line(16, 64, 16, 88, 2.5), .line(30, 64, 30, 88, 2.5), .barbellHip])
        m["laegpres"] = Move(a: stand, b: pose(50, 46, foot: 50), props: [.dumbbell])
        // Kroppen lænet frem med strakte arme; benene skubber skiftevis.
        let near = reach((30, 52), (42, 87)), back = reach((30, 52), (10, 83))
        m["slaedeskub"] = Move(a: pose(30, 52, t: 125, arm: (80, 80), leg: near, farLeg: back, foot: 90, farFoot: 50),
                               b: pose(30, 52, t: 125, arm: (80, 80), leg: back, farLeg: near, foot: 50, farFoot: 90), props: [.sled])
        // Skuldre
        // Forfra: albuen bliver ved siden af kroppen, og underarmen drejer udad.
        m["udadrotation"] = Move(a: pose(52, 50, arm: (4, 0), far: (-5, -5), leg: (5, 0), farLeg: (-5, 0), wide: 7, turn: -70),
                                 b: pose(52, 50, arm: (4, 0), far: (-5, -5), leg: (5, 0), farLeg: (-5, 0), wide: 7, turn: 75),
                                 props: [.line(12, 4, 12, 88, 2.5), .cable(12, 42), .handle])
        m["militaer"] = Move(a: pose(50, 50, arm: (30, 175)), b: pose(50, 50, arm: (180, 180)), props: [.barbell])
        m["skulderpres"] = Move(a: pose(46, 66, t: 182, arm: (40, 180), leg: (85, 0)), b: pose(46, 66, t: 182, arm: (180, 180), leg: (85, 0)),
                                props: [.line(36, 71, 56, 71, 4), .line(40, 40, 40, 71, 3.5), .line(46, 71, 46, 88, 2.5), .dumbbell])
        m["sidehaev"] = Move(a: pose(50, 50, arm: (5, 5), far: (-5, -5), leg: (5, 0), farLeg: (-5, 0), wide: 7),
                             b: pose(50, 50, arm: (88, 88), far: (-88, -88), leg: (5, 0), farLeg: (-5, 0), wide: 7), props: [.dumbbell])
        // Arme
        m["bicepscurl"] = Move(a: stand, b: pose(50, 50, arm: (5, 170)), props: [.dumbbell])
        m["hammercurl"] = Move(a: stand, b: pose(50, 50, arm: (5, 165), far: (0, 0)), props: [.dumbbell])
        m["triceps_kabel"] = Move(a: pose(44, 50, t: 172, arm: (10, 100), leg: (4, 0), farLeg: (-6, 0)), b: pose(44, 50, t: 172, arm: (10, 5), leg: (4, 0), farLeg: (-6, 0)),
                                  props: [.cable(66, 2), .line(72, 0, 72, 88, 2.5), .line(66, 2, 72, 2, 2.5), .handle])
        m["skullcrusher"] = Move(a: lying((180, 260)), b: lying((180, 180)), props: flatBench + [.barbell])
        // Mave
        m["farmers_walk"] = Move(a: pose(48, 50, arm: (-5, -5), far: (7, 7), leg: (22, 5), farLeg: (-16, -24), farFoot: 60),
                                 b: pose(48, 50, arm: (7, 7), far: (-5, -5), leg: (-16, -24), farLeg: (22, 5), foot: 60, farFoot: 90), props: [.kettlebell])
        m["planke"] = Move(a: pose(50.4, 79.3, t: 100.2, arm: (0, 90), leg: (-79.8, -79.8), foot: 0), b: pose(50.4, 78.3, t: 101.5, arm: (0, 90), leg: (-78.5, -78.5), foot: 0), hold: true)
        m["sideplanke"] = Move(a: pose(50.4, 79.3, t: 100.2, arm: (0, 90), far: (190, 190), leg: (-79.8, -79.8), foot: 0),
                               b: pose(50.4, 78.3, t: 101.5, arm: (0, 90), far: (180, 180), leg: (-78.5, -78.5), foot: 0), hold: true)
        // Kablet står bag figuren ude til siden; armene presser lige frem.
        m["pallof_press"] = Move(a: pose(46, 51, t: 180, arm: (-35, 105), leg: (14, 0), farLeg: (-10, -8)), b: pose(46, 51, t: 180, arm: (88, 88), leg: (14, 0), farLeg: (-10, -8)),
                                 props: [.line(14, 4, 14, 88, 2.5), .cable(14, 34), .handle])
        m["haengende_ben"] = Move(a: pose(50, 58, arm: (180, 180)), b: pose(50, 58, arm: (180, 180), leg: (90, 90), foot: 180),
                                  props: [.line(30, 6, 70, 6, 3.5), .line(30, 6, 30, 88, 2.5), .line(70, 6, 70, 88, 2.5)])
        m["kabel_crunch"] = Move(a: pose(40, 66, t: 175, arm: (150, 200), leg: (10, -88), foot: -90), b: pose(40, 66, t: 110, arm: (85, 135), leg: (10, -88), foot: -90),
                                 props: [.cable(58, -6), .line(64, -8, 64, 88, 2.5), .line(58, -6, 64, -6, 2.5)])
        m["crunch"] = Move(a: pose(46, 84, t: 270, arm: (85, 240), leg: (125, 30)), b: pose(46, 84, t: 245, arm: (60, 215), leg: (125, 30)))
        m["ab_wheel"] = Move(a: pose(20.7, 66, t: 110, arm: (20, 20), leg: (10, -88), foot: -90), b: pose(39.7, 74, t: 97, arm: (65, 65), leg: (-55.7, -88), foot: -90), props: [.wheel])
        // På ryggen: armene lodret og benene i 90 grader. Modsat arm og ben sænkes mod gulvet.
        m["dead_bug"] = Move(a: pose(58, 80, t: 270, arm: (180, 180), leg: (180, 90), foot: 180),
                             b: pose(58, 80, t: 270, arm: (180, 180), far: (255, 255), leg: (100, 100), farLeg: (180, 90), foot: 180),
                             props: [.line(10, 86, 96, 86, 3)])
        // Kondi
        let belt: [Prop] = [.line(18, 92, 82, 92, 5), .line(80, 92, 86, 44, 3), .line(78, 44, 90, 44, 3.5)]
        m["loeb"] = Move(a: pose(48, 50, t: 168, arm: (-40, 40), far: (40, 120), leg: (40, -10), farLeg: (-25, -80)),
                         b: pose(48, 50, t: 168, arm: (40, 120), far: (-40, 40), leg: (-25, -80), farLeg: (40, -10)), props: belt)
        m["loeb_ude"] = Move(a: pose(48, 50, t: 168, arm: (-40, 40), far: (40, 120), leg: (40, -10), farLeg: (-25, -80)),
                             b: pose(48, 50, t: 168, arm: (40, 120), far: (-40, 40), leg: (-25, -80), farLeg: (40, -10)),
                             props: [.line(14, 48, 14, 88, 3), .circle(14, 36, 11), .line(86, 60, 86, 88, 3), .circle(86, 50, 9)])
        m["badminton"] = Move(a: pose(40, 51, t: 186, arm: (120, 215), far: (100, 130), leg: (22, 0), farLeg: (-16, -14)),
                              b: pose(43, 51, t: 168, arm: (135, 115), far: (30, 70), leg: (24, 0), farLeg: (-18, -22)),
                              props: [.line(90, 46, 90, 90, 2.5), .line(90, 48, 90, 60, 5), .circle(82, 14, 2.5), .racket])
        m["gang"] = Move(a: pose(48, 50, t: 172, arm: (-20, 0), far: (20, 50), leg: (25, 5), farLeg: (-20, -25)),
                         b: pose(48, 50, t: 172, arm: (20, 50), far: (-20, 0), leg: (-20, -25), farLeg: (25, 5)), props: belt)
        m["cykel"] = Move(a: pose(44, 48, t: 150, arm: (70, 80), leg: (78, -27), farLeg: (33, 0)), b: pose(44, 48, t: 150, arm: (70, 80), leg: (33, 0), farLeg: (78, -27)),
                          props: [.circle(54, 76, 7), .line(44, 52, 54, 76, 3), .line(38, 52, 50, 52, 4), .line(54, 76, 80, 40, 3), .line(74, 36, 84, 34, 3.5), .circle(80, 76, 12), .line(30, 88, 66, 88, 3)])
        m["romaskine"] = Move(a: pose(40, 70, t: 160, arm: (80, 80), leg: (100, 30)), b: pose(33, 70, t: 195, arm: (-30, 85), leg: (72, 67)),
                              props: [.line(18, 77, 76, 77, 3), .line(22, 77, 22, 88, 2.5), .line(70, 77, 70, 88, 2.5), .circle(86, 62, 9), .cable(84, 56), .handle])
        m["crosstrainer"] = Move(a: pose(48, 50, t: 175, arm: (60, 110), far: (20, 100), leg: (25, 0), farLeg: (-20, -10)),
                                 b: pose(48, 50, t: 175, arm: (20, 100), far: (60, 110), leg: (-20, -10), farLeg: (25, 0)),
                                 props: [.circle(24, 76, 10), .line(20, 90, 80, 90, 4), .line(76, 90, 70, 30, 3)])
        // Bevægelighed
        let kneel = pose(48, 69, arm: (25, 60), leg: (90, 0), farLeg: (0, -90), farFoot: -90)
        m["hofteboejer_straek"] = Move(a: kneel, b: pose(56, 70.8, t: 184, arm: (25, 60), leg: reach((56, 70.8), (67, 88)), farLeg: (-25, -90), farFoot: -90),
                                       props: [.line(41, 91, 53, 91, 4)])
        m["baglaar_straek"] = Move(a: pose(36, 50, t: 178, arm: (15, 30), leg: (64, 64), farLeg: (0, 0), foot: 155, farFoot: 90),
                                   b: pose(34, 50.5, t: 132, arm: (55, 65), leg: (64, 64), farLeg: (4, 0), foot: 155, farFoot: 90),
                                   props: [.line(58, 71, 86, 71, 4), .line(63, 71, 63, 88, 2.5), .line(81, 71, 81, 88, 2.5)])
        // Forfra: fra knæene oppe til begge knæ lagt til samme side.
        m["hofte_9090"] = Move(a: pose(50, 80, arm: (40, 0), far: (-40, 0), leg: (130, 0), farLeg: (-130, 0), foot: 60, wide: 7),
                               b: pose(50, 80, arm: (40, 0), far: (-40, 0), leg: (95, 70), farLeg: (-285, -80), foot: 60, wide: 7))
        // Set oppefra: ligger på siden på en måtte, og øverste arm åbnes bagud.
        m["aaben_bog"] = Move(a: pose(60, 46, t: 270, arm: (0, 0), far: (0, 0), leg: (15, 95), foot: 60), b: pose(60, 46, t: 270, arm: (180, 180), far: (0, 0), leg: (15, 95), foot: 60),
                              props: [.line(10, 12, 94, 12, 2), .line(94, 12, 94, 78, 2), .line(94, 78, 10, 78, 2), .line(10, 78, 10, 12, 2)])
        m["kat_ko"] = Move(a: pose(38, 69, t: 107, arm: (0, 0), leg: (0, -90), foot: -90, bend: 13, head: 50), b: pose(38, 69, t: 107, arm: (0, 0), leg: (0, -90), foot: -90, bend: -11, head: 135))
        m["vaegglid"] = Move(a: pose(50, 50, arm: (62, 180), leg: (3, 0), farLeg: (-6, 0)), b: pose(50, 50, arm: (142, 172), leg: (3, 0), farLeg: (-6, 0)),
                             props: [.line(65.5, -6, 65.5, 88, 3)])
        m["ankel_vaeg"] = Move(a: pose(48, 69, arm: (95, 125), leg: (90, 0), farLeg: (0, -90), farFoot: -90),
                               b: pose(57.5, 71, arm: (35, 150), leg: reach((57.5, 71), (67, 88)), farLeg: (-27, -90), farFoot: -90), props: [.line(80, 24, 80, 88, 3)])
        m["barnets_stilling"] = Move(a: pose(47, 69, t: 107, arm: (0, 0), leg: (0, -90), foot: -90), b: pose(31, 77, t: 97, arm: (72, 82), leg: (57, -90), foot: -90, bend: 5, head: 80))
        m["verdens_straek"] = Move(a: pose(42, 69, t: 107, arm: (0, 0), leg: reach((42, 69), (74, 88)), farLeg: (-60, -60), farFoot: 20),
                                   b: pose(42, 69, t: 107, arm: (180, 180), far: (0, 0), leg: reach((42, 69), (74, 88)), farLeg: (-60, -60), farFoot: 20))
        return m
    }()
}
