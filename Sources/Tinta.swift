import Foundation
import simd

/// Tinta na Sala: os gatilhos espirram tinta que gruda nas paredes de verdade e alegra as nuvens cinzas.
final class PaintGame: SceneArena, Buttoned, PadArena {
    let id: Float = 45
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = [], buzz: [(Int, Float)] = [], pad = PadState()
    var wallRay: ((P3, P3) -> (p: P3, n: P3)?)?
    private(set) var time: Float = 0
    struct Drop { var p: P3, v: P3, tint: P3, end: P3?, n: P3, life: Float = 1.6 }
    struct Blot { var p: P3, q: simd_quatf, tint: P3, r: Float, age: Float = 0 }
    struct Cloud { var p: P3, home: P3, seed: Float, paint: Float = 0, tint = P3(0.55, 0.56, 0.60), happy: Float = 0 }
    private(set) var drops: [Drop] = [], blots: [Blot] = [], clouds: [Cloud] = []
    private var wands = WandPair(), smoke = Smoke(), cool: [Float] = [0, 0], swap = false
    private(set) var color = [0, 3], done = 0, round = 1
    private var look1: Float = 0, turnCloud = 0
    private var start: Float = 0, text = "Aponte e aperte o gatilho. A alavanca troca a cor", textTime: Float = 6
    static let colors = [P3(0.95, 0.05, 0.08), P3(1.0, 0.30, 0.01), P3(0.98, 0.66, 0.02), P3(0.01, 0.34, 0.92), P3(0.04, 0.56, 0.10), P3(0.34, 0.07, 0.86), P3(1.0, 0.13, 0.46)]
    init() { gather() }
    private func say(_ s: String, _ t: Float = 1.6) { text = s; textTime = t }
    func gather() {
        for _ in 0..<(4 + round) { let a = uni(-0.7 - 0.3 * Float(round), 0.7 + 0.3 * Float(round)), r = uni(1.3, 2.0), h = P3(sin(a) * r, uni(-0.30, 0.45), -cos(a) * r); clouds.append(Cloud(p: h, home: h, seed: uni(0, 99))) }
        start = time
    }
    var buttons: [ArenaButton] {
        [ArenaButton(symbol: "paintpalette.fill", title: { "Trocar cores" }) { [weak self] in if let g = self { g.color = g.color.map { ($0 + 1) % Self.colors.count } } },
         ArenaButton(symbol: "trash", title: { "Limpar a sala" }) { [weak self] in self?.blots = [] }]
    }
    func splash(_ p: P3, _ n: P3, _ c: P3, _ r: Float) {
        blots.append(Blot(p: p + n * (0.004 + 0.0004 * Float(blots.count % 12)), q: turn(P3(0, 1, 0), to: n) * turnY(uni(0, 6.28)), tint: c, r: r)); if blots.count > 260 { blots.removeFirst() }
        for _ in 0..<5 { smoke.add(p + n * 0.02, n * uni(0.2, 0.7) + rnd3(0.4), size: 0.018, grow: 0.01, life: 0.35, tint: c, alpha: 0.9, lift: -2) }
    }
    func fire(_ h: Int, from p: P3, _ d: P3) {
        let hit = wallRay?(p, d), y = (-floor - p.y) / min(-0.001, d.y)
        // sem parede achada, ainda vale o chão
        let end: P3? = hit?.p ?? (d.y < -0.05 && y < 5 ? p + d * y : nil)
        drops.append(Drop(p: p, v: d * 5.5, tint: Self.colors[color[h]], end: end, n: hit?.n ?? P3(0, 1, 0))); events.append("bola"); buzz.append((h, 0.3))
    }
    func update(dt: Float, eye: P3, hands: [GameHand]) {
        time += dt; textTime -= dt; smoke.update(dt); wands.update(hands, pad: pad, eye: eye, dt: dt); if textTime < 0 { text = "" }
        let s = abs(pad.any.x) > 0.6; if s, !swap { let h = abs(pad.stick[0].x) > abs(pad.stick[1].x) ? 0 : 1, step = pad.any.x > 0 ? 1 : Self.colors.count - 1; color[h] = (color[h] + step) % Self.colors.count; if !pad.two { color[1 - h] = color[h] }; events.append("clique") }; swap = s
        for h in 0..<2 {
            cool[h] -= dt; let w = wands.w[h]
            if w.on, w.fire, cool[h] <= 0 { cool[h] = 0.16; fire(h, from: w.base + aim(w, eye) * 0.16, unit(aim(w, eye) + rnd3(0.018))) }
        }
        for i in drops.indices {
            drops[i].life -= dt; drops[i].p += drops[i].v * dt; let d = drops[i]
            if let j = clouds.firstIndex(where: { $0.happy == 0 && simd_length($0.p - d.p) < 0.21 }) {
                clouds[j].tint = clouds[j].paint == 0 ? d.tint : clouds[j].tint + (d.tint - clouds[j].tint) * 0.4; clouds[j].paint += 0.26; drops[i].life = 0; events.append("splash")
                for _ in 0..<6 { smoke.add(d.p, rnd3(0.6), size: 0.022, grow: 0.01, life: 0.4, tint: d.tint, alpha: 0.9) }
                if clouds[j].paint >= 1 { clouds[j].happy = 0.01; done += 1; events.append("ponto"); say(["Ficou feliz!", "Que cor linda!", "Obrigada!"].randomElement()!) }
            } else if let e = d.end, simd_dot(e - d.p, d.v) <= 0 { splash(e, d.n, d.tint, uni(0.07, 0.13)); drops[i].life = 0 }
        }
        drops.removeAll { $0.life <= 0 }
        for i in blots.indices { blots[i].age += dt }
        look1 -= dt; if look1 <= 0, !clouds.isEmpty { look1 = 0.12; turnCloud = (turnCloud + 1) % clouds.count; if clouds[turnCloud].happy == 0 { clouds[turnCloud].home = inside(clouds[turnCloud].home, eye: eye) } }
        for i in clouds.indices {
            let c = clouds[i]; clouds[i].p = c.home + P3(0.16 * sin(time * 0.5 + c.seed), 0.06 * sin(time * 1.3 + c.seed), 0.10 * cos(time * 0.4 + c.seed))
            if c.happy > 0 { clouds[i].happy += dt * 0.55; clouds[i].home.y += dt * 0.42 * c.happy; if uni(0, 1) < dt * 14 { smoke.add(c.p + rnd3(0.12), rnd3(0.3), size: 0.03, grow: 0.01, life: 0.7, tint: Self.colors.randomElement()!, alpha: 0.9) } }
        }
        clouds.removeAll { $0.happy > 1.6 }
        if clouds.isEmpty { say("Rodada \(round) em \(Int(time - start)) segundos!", 3); round += 1; gather(); events.append("sino") }
    }
    private func aim(_ w: Wand, _ eye: P3) -> P3 { unit(w.base + P3(0, 0.05, 0) - eye) }
    var score: (left: String, right: String, message: String) { ("☁︎ \(clouds.filter { $0.happy == 0 }.count) para alegrar", "\(done) felizes · rodada \(round)", text) }
    var look: SceneLook { var l = SceneLook(); l.center = P3(0, -0.4, -1.2); l.radius = 2; l.shadow = 0.35; return l }
    func items(eye: P3) -> [Item] {
        var o: [Item] = []
        for b in blots { let k = b.r * min(1, 0.35 + b.age * 7); o.append(Item(shape: .splat, p: b.p, q: b.q, s: P3(k, 1, k), tint: SIMD4(b.tint, 1), shadow: false)) }
        for d in drops { o.append(Item(shape: .ball, p: d.p, q: turn(P3(0, 1, 0), to: unit(d.v)), s: P3(0.032, 0.055, 0.032), tint: SIMD4(d.tint, 1), ext: SIMD4(0, 0, 0.25, 0))) }
        for c in clouds {
            let k = min(1, c.paint), t = P3(0.30, 0.32, 0.37) * (1 - k) + c.tint * k, q = turnY(atan2(eye.x - c.p.x, eye.z - c.p.z)), s = c.happy > 1.2 ? max(0.05, 1 - (c.happy - 1.2) * 2.4) : 1 + 0.03 * sin(time * 2 + c.seed), e: Float = 0.02 + 0.10 * k
            for (x, y, z, r) in [(Float(0), Float(0), Float(0), Float(0.26)), (-0.13, -0.025, 0, 0.19), (0.13, -0.02, 0, 0.20), (-0.06, 0.08, -0.01, 0.18), (0.07, 0.07, -0.01, 0.17)] { o.append(Item(shape: .ball, p: c.p + q.act(P3(x, y, z)) * s, s: P3(r, r * 0.9, r * 0.9) * s, tint: SIMD4(t, 1), ext: SIMD4(0, 0, e, 0))) }
            for x in [Float(-0.045), 0.045] {
                o.append(Item(shape: .ball, p: c.p + q.act(P3(x, 0.02, 0.112)) * s, s: P3(0.022, 0.034 * (sin(time * 0.9 + c.seed) > 0.985 ? 0.15 : 1), 0.014) * s, tint: SIMD4(0.03, 0.03, 0.05, 1), shadow: false))
                // sobrancelha brava enquanto está cinza
                if k < 1 { o.append(Item(shape: .soft, p: c.p + q.act(P3(x, 0.052, 0.115)) * s, q: q * simd_quatf(angle: (x < 0 ? -1 : 1) * 0.45 * (1 - k), axis: P3(0, 0, 1)), s: P3(0.045, 0.010, 0.010) * s, tint: SIMD4(0.10, 0.10, 0.13, 1), shadow: false)) }
            }
            for i in -2...2 { let u = Float(i) / 2, y = -0.028 + (k >= 1 ? 1 : k * 2 - 1) * 0.014 * (u * u - 0.5); o.append(Item(shape: .ball, p: c.p + q.act(P3(u * 0.030, y, 0.120)) * s, s: P3(0.011, 0.008, 0.008) * s, tint: SIMD4(0.03, 0.03, 0.05, 1), shadow: false)) }
        }
        for h in 0..<2 where wands.w[h].on {
            // borrifador: corpo claro, tanque da cor e bico
            let w = wands.w[h], d = aim(w, eye), q = turn(P3(0, 0, -1), to: d), c = Self.colors[color[h]], f = turn(P3(0, 1, 0), to: d), back: Float = max(0, cool[h]) * 0.12
            let p = w.base - d * back
            o.append(Item(shape: .soft, p: p + d * 0.03, q: q, s: P3(0.05, 0.055, 0.17), tint: SIMD4(0.93, 0.93, 0.96, 1)))
            o.append(Item(shape: .ball, p: p + q.act(P3(0, 0.055, 0.0)), q: q, s: P3(0.065, 0.075, 0.09), tint: SIMD4(c, 1), ext: SIMD4(0, 0, 0.30, 0)))
            o.append(Item(shape: .tube, p: p + d * 0.11, q: f, s: P3(0.030, 0.05, 0.030), tint: SIMD4(c, 1)))
        }
        return o + smoke.items(eye: eye)
    }
}
