import Foundation
import simd

/// Arco das Estrelas: uma mão segura o arco, o gatilho da outra puxa e solta.
final class BowGame: SceneArena, Buttoned, PadArena {
    let id: Float = 44
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = [], buzz: [(Int, Float)] = [], pad = PadState()
    var wallRay: ((P3, P3) -> (p: P3, n: P3)?)?
    private(set) var time: Float = 0
    struct Arrow { var p: P3, v: P3, life: Float = 9, stuck = false, end: P3? = nil, n: P3 = P3(0, 0, 1) }
    struct Star { var p: P3, home: P3, seed: Float, kind: Int, pop: Float = 0 }
    private(set) var arrows: [Arrow] = [], stars: [Star] = []
    private var wands = WandPair(), smoke = Smoke(), aim = P3(0, 0, -1), hold: Float = 0, pull: Float = 0, bow = 0, puller = 1, drawing = false, seen = false, grip = P3(0, 0, 0)
    private(set) var points = 0, round = 1, left: Float = 60, combo = 0
    private var look1: Float = 0, turnStar = 0
    private var over: Float = 0, best = UserDefaults.standard.integer(forKey: "arco.recorde"), text = "Segure o gatilho para puxar. Solte para atirar", textTime: Float = 6
    static let tints = [P3(1.0, 0.55, 0.04), P3(0.08, 0.36, 1.0), P3(1.0, 0.10, 0.34)]
    var buttons: [ArenaButton] { [] }
    init() { fillSky() }
    private func say(_ s: String, _ t: Float = 1.5) { text = s; textTime = t }
    func fillSky() {
        // cada rodada abre mais o céu: no começo só na frente, depois em volta toda
        let wide: Float = min(.pi, 0.55 + Float(round - 1) * 0.55)
        for i in 0..<(5 + min(5, round)) {
            let a = uni(-wide, wide), r = uni(1.7, 3.2), h = P3(sin(a) * r, uni(-0.35, 0.75), -cos(a) * r)
            stars.append(Star(p: h, home: h, seed: uni(0, 99), kind: i == 0 ? 2 : i % 2))
        }
    }
    func shoot(from p: P3, _ d: P3, power k: Float) {
        // a câmera treme um pouco: se passou raspando, a flecha se ajeita até a estrela
        var d = d; let pace: Float = 4.5 + 7.5 * k
        if let s = stars.filter({ $0.pop == 0 }).max(by: { simd_dot(unit($0.p - p), d) < simd_dot(unit($1.p - p), d) }) { let to = unit(s.p + P3(0, 0.25 * pow(simd_length(s.p - p) / pace, 2), 0) - p); if simd_dot(to, d) > 0.990 { d = unit(d + (to - d) * 0.8) } }
        let v = d * pace; var a = Arrow(p: p, v: v)
        // descobre antes onde a flecha encosta na sala de verdade
        if let h = wallRay?(p, d) { a.end = h.p; a.n = h.n }
        arrows.append(a); if arrows.count > 24 { arrows.removeFirst() }
        events.append("corte"); buzz.append((bow, 0.5 + 0.5 * k)); buzz.append((puller, 0.4))
    }
    func update(dt: Float, eye: P3, hands: [GameHand]) {
        time += dt; textTime -= dt; smoke.update(dt); wands.update(hands, pad: pad, eye: eye, dt: dt); if textTime < 0 { text = "" }
        if !drawing, let i = [0, 1].first(where: { wands.w[$0].began }) { drawing = true; hold = 0; puller = i; bow = wands.w[1 - i].on ? 1 - i : i; events.append("madeira") }
        if !drawing { bow = wands.w[0].on || !wands.w[1].on ? 0 : 1; if wands.w[0].on, wands.w[1].on { bow = wands.w[0].base.z < wands.w[1].base.z - 0.08 ? 0 : wands.w[1].base.z < wands.w[0].base.z - 0.08 ? 1 : bow } }
        let b = wands.w[bow]; seen = b.on
        if b.on {
            let want = unit(b.base + P3(0, 0.05, 0) - eye), k = min(1, dt * (drawing ? 11 : 18)); aim = unit(aim + (want - aim) * k); grip += (b.base - grip) * min(1, dt * 22)
        }
        if drawing {
            hold += dt
            let two = wands.w[0].on && wands.w[1].on, gap = two ? simd_length(wands.w[0].base - wands.w[1].base) : 0
            pull = max(0.15, min(1, max(hold / 0.8, gap / 0.42) * min(1, hold / 0.25)))
            if wands.w[puller].ended || !wands.w[puller].fire { drawing = false; if hold > 0.12, seen { shoot(from: grip, aim, power: pull) }; pull = 0 }
        } else { pull = 0 }
        for i in arrows.indices {
            arrows[i].life -= dt; if arrows[i].stuck { continue }
            let from = arrows[i].p; arrows[i].v.y -= 0.5 * dt; let to = from + arrows[i].v * dt, s = to - from, l = max(1e-4, simd_length(s)), d = s / l
            for j in stars.indices where stars[j].pop == 0 {
                let u = max(0, min(l, simd_dot(stars[j].p - from, d)))
                if simd_length(from + d * u - stars[j].p) < 0.17 { hit(j) }
            }
            arrows[i].p = to
            if let e = arrows[i].end, simd_dot(e - to, d) < 0.02 { arrows[i].p = e - d * 0.02; arrows[i].stuck = true; arrows[i].life = 7; arrows[i].v = d; events.append("madeira") }
            else if to.y < -floor { arrows[i].p.y = -floor; arrows[i].stuck = true; arrows[i].life = 7; arrows[i].v = d; events.append("madeira") }
            else if simd_length(to) > 8 { arrows[i].life = 0; combo = 0 }
        }
        arrows.removeAll { $0.life <= 0 }
        // uma estrela por vez: nenhuma fica atrás da parede
        look1 -= dt; if look1 <= 0, !stars.isEmpty { look1 = 0.12; turnStar = (turnStar + 1) % stars.count; stars[turnStar].home = inside(stars[turnStar].home, eye: eye) }
        for i in stars.indices {
            if stars[i].pop > 0 { stars[i].pop += dt * 3; continue }
            let s = stars[i].seed, k = 0.10 + 0.05 * Float(min(4, round)); stars[i].p = stars[i].home + P3(sin(time * 0.7 + s), 0.6 * sin(time * 1.1 + s * 2), cos(time * 0.6 + s)) * k
        }
        stars.removeAll { $0.pop > 1 }
        if over > 0 { over -= dt; if over <= 0 { points = 0; round = 1; left = 60; stars = []; fillSky(); say("Rodada 1") }; return }
        left -= dt
        if stars.isEmpty { round += 1; left += 22; fillSky(); say(round == 3 ? "Rodada 3: elas estão atrás de você também!" : "Rodada \(round)! +22 segundos", 3); events.append("sino") }
        if left <= 0 { over = 7; say(points > best ? "Recorde novo: \(points)!" : "Fim! \(points) pontos", 9); if points > best { best = points; UserDefaults.standard.set(best, forKey: "arco.recorde") }; events.append("sino") }
    }
    private func hit(_ j: Int) {
        guard over <= 0 else { return }
        let s = stars[j]; stars[j].pop = 0.01; combo += 1
        points += (s.kind == 2 ? 50 : 10 + Int(simd_length(s.p) * 5)) * min(4, 1 + combo / 4); if s.kind == 2 { left += 5; say("Estrela rosa: +5 segundos!") } else if combo % 4 == 0 { say("\(combo) sem errar!") }
        events.append("ponto"); buzz.append((bow, 0.7))
        for _ in 0..<16 { smoke.add(s.p + rnd3(0.06), rnd3(1.2), size: 0.035, grow: 0.02, life: uni(0.3, 0.8), tint: Self.tints[s.kind], alpha: 0.9) }
    }
    var score: (left: String, right: String, message: String) { ("⏱ \(Int(max(0, left)))   rodada \(round)", "\(points)  ·  recorde \(best)", text) }
    var look: SceneLook { var l = SceneLook(); l.center = P3(0, -0.4, -1.6); l.radius = 2.2; l.shadow = 0.4; return l }
    private func rod(_ a: P3, _ b: P3, _ r: Float, _ t: SIMD4<Float>) -> Item { let d = b - a; return Item(shape: .tube, p: a, q: turn(P3(0, 1, 0), to: unit(d, P3(0, 1, 0))), s: P3(r, simd_length(d), r), tint: t, shadow: false) }
    func items(eye: P3) -> [Item] {
        var o: [Item] = []
        for s in stars {
            let k = s.pop > 0 ? 1 + s.pop : 1 + 0.05 * sin(time * 3 + s.seed), y = atan2(eye.x - s.p.x, eye.z - s.p.z), c = Self.tints[s.kind], q = turnY(y) * simd_quatf(angle: time * 0.8 + s.seed, axis: P3(0, 0, 1))
            // estrela de cinco pontas gordinha
            for i in 0..<5 { let a = Float(i) * 0.4 * .pi, d = q.act(P3(sin(a), cos(a), 0)); o.append(Item(shape: .cone, p: s.p + d * 0.035 * k, q: turn(P3(0, 1, 0), to: d), s: P3(0.10, 0.12, 0.07) * k, tint: SIMD4(c, 1), ext: SIMD4(0, 0, 0.18, 0))) }
            o.append(Item(shape: .ball, p: s.p, s: P3(0.12, 0.12, 0.10) * k, tint: SIMD4(c, 1), ext: SIMD4(0, 0, 0.18, 0)))
        }
        for a in arrows { let k = min(1, a.life); o.append(Item(shape: .arrow, p: a.p, q: turn(P3(0, 0, -1), to: unit(a.v)), s: P3(0.62, 0.62, 0.62) * k)) }
        if seen {
            let q = turn(P3(0, 0, -1), to: aim), up = q.act(P3(0, 1, 0)), back = -aim * (0.10 + 0.30 * pull), bend = 0.05 * pull
            var last: P3?
            for i in -6...6 { // o arco, em pedaços
                let u = Float(i) / 6, p = grip + up * (0.36 - bend) * u - aim * (0.13 + bend * 1.6) * u * u
                if let l = last { o.append(rod(l, p, 0.022 - 0.010 * abs(u), SIMD4(0.55, 0.30, 0.13, 1))) }; last = p
            }
            o.append(Item(shape: .tube, p: grip - up * 0.045, q: turn(P3(0, 1, 0), to: up), s: P3(0.032, 0.09, 0.032), tint: SIMD4(0.12, 0.20, 0.45, 1)))
            for s in [Float(-1), 1] { let t = grip + up * (0.36 - bend) * s - aim * (0.13 + bend * 1.6); o.append(rod(t, grip + (drawing ? back - aim * 0.05 : -aim * 0.13), 0.0035, SIMD4(0.95, 0.95, 0.9, 1))); o.append(Item(shape: .glow, p: t, s: P3(0.018, 0.018, 0.018), tint: SIMD4(Self.tints[0], 1), shadow: false)) }
            if drawing {
                o.append(Item(shape: .arrow, p: grip + back + aim * 0.42, q: q, s: P3(0.62, 0.62, 0.62)))
                var p = grip + aim * 0.5, v = aim * (4.5 + 7.5 * pull)
                for i in 0..<13 { for _ in 0..<3 { v.y -= 0.5 * 0.013; p += v * 0.013 }; let r = 0.013 - 0.0006 * Float(i); o.append(Item(shape: .glow, p: p, s: P3(r, r, r), tint: SIMD4(1, 1, 1, 1), shadow: false)) }
            }
        }
        return o + smoke.items(eye: eye)
    }
}
