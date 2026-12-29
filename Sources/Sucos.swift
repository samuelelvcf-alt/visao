import Foundation
import simd

/// Casa de Sucos: as frutas pulam do chão e você corta só as do pedido, até encher a jarra.
final class JuiceGame: SceneArena, Buttoned, PadArena {
    let id: Float = 43
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = [], buzz: [(Int, Float)] = [], pad = PadState()
    var wallRay: ((P3, P3) -> (p: P3, n: P3)?)?
    private(set) var time: Float = 0
    struct Kind { var one: String, many: String, skin: P3, rind: P3, pulp: P3, r: Float, long: Float, seed: P3? }
    static let kinds = [
        Kind(one: "laranja", many: "laranjas", skin: P3(1.0, 0.46, 0.04), rind: P3(1.0, 0.88, 0.66), pulp: P3(1.0, 0.56, 0.08), r: 0.060, long: 1, seed: nil),
        Kind(one: "kiwi", many: "kiwis", skin: P3(0.42, 0.29, 0.13), rind: P3(0.55, 0.78, 0.20), pulp: P3(0.36, 0.68, 0.10), r: 0.048, long: 1.2, seed: P3(0.03, 0.03, 0.02)),
        Kind(one: "melancia", many: "melancias", skin: P3(0.07, 0.34, 0.09), rind: P3(0.86, 0.95, 0.76), pulp: P3(0.93, 0.13, 0.15), r: 0.092, long: 1.15, seed: P3(0.05, 0.03, 0.02)),
        Kind(one: "limão", many: "limões", skin: P3(0.30, 0.62, 0.08), rind: P3(0.90, 0.96, 0.70), pulp: P3(0.72, 0.88, 0.28), r: 0.045, long: 1.12, seed: nil),
        Kind(one: "goiaba", many: "goiabas", skin: P3(0.66, 0.78, 0.20), rind: P3(0.98, 0.78, 0.70), pulp: P3(0.96, 0.34, 0.38), r: 0.056, long: 1.1, seed: P3(0.95, 0.85, 0.55)),
        Kind(one: "jabuticaba", many: "jabuticabas", skin: P3(0.10, 0.03, 0.14), rind: P3(0.45, 0.16, 0.42), pulp: P3(0.88, 0.80, 0.90), r: 0.040, long: 1, seed: nil)]
    struct Fruit { var p: P3, v: P3, q: simd_quatf, w: P3, kind: Int }
    struct Piece { var p: P3, v: P3, q: simd_quatf, w: P3, kind: Int, life: Float = 3.2 }
    struct Stain { var p: P3, tint: P3, r: Float, life: Float = 9, yaw: Float }
    private(set) var fruits: [Fruit] = [], pieces: [Piece] = []
    private var stains: [Stain] = [], smoke = Smoke(), wands = WandPair()
    private(set) var order: [Int: Int] = [:], want: [Int: Int] = [:], served = 0, lives = 3, points = 0
    private var left: Float = 30, limit: Float = 30, wait: Float = 2, over: Float = 0, juice = P3(1, 0.6, 0.2), fill: Float = 0, shown: Float = 0, cheer: Float = 0
    private var best = UserDefaults.standard.integer(forKey: "sucos.recorde"), text = "", textTime: Float = 0
    private var jar: P3 { P3(0, -0.47, -1.15) }
    var buttons: [ArenaButton] { [] }
    init() { newOrder() }
    private func say(_ s: String, _ t: Float = 1.4) { text = s; textTime = t }
    func newOrder() {
        var k = Array(Self.kinds.indices).shuffled(); let n = served < 2 ? 1 : served < 6 ? 2 : 3; k = Array(k.prefix(n))
        want = [:]; for i in k { want[i] = Int.random(in: 2...(n == 1 ? 4 : 3)) }
        order = want; fill = 0; limit = max(16, 34 - Float(served)); left = limit
    }
    private var asking: String { order.filter { $0.value > 0 }.sorted { $0.key < $1.key }.map { "\($0.value) \($0.value == 1 ? Self.kinds[$0.key].one : Self.kinds[$0.key].many)" }.joined(separator: " + ") }
    func toss(_ kind: Int, x: Float) {
        // sobe do chão de verdade até a altura do peito
        let y = -floor, top = uni(-0.05, 0.16), up = (2 * 2.6 * (top - y)).squareRoot()
        fruits.append(Fruit(p: P3(x, y, uni(-1.02, -0.86)), v: P3(-x * uni(0.1, 0.5), up, 0), q: turnY(uni(0, 6)), w: rnd3(2.4), kind: kind))
        smoke.add(P3(x, y + 0.02, -0.95), P3(0, 0.2, 0), size: 0.06, grow: 0.15, life: 0.5, alpha: 0.3)
    }
    func cut(_ i: Int, by h: Int, _ d: SIMD2<Float>) {
        let f = fruits[i]; fruits[i].p.y = -99
        if f.kind < 0 {
            lives -= 1; say("Vespeiro! Fuja dele"); events.append("dor"); buzz.append((h, 1))
            for _ in 0..<16 { smoke.add(f.p + rnd3(0.05), rnd3(1.1), size: 0.014, grow: 0.0, life: uni(0.5, 1.2), tint: P3(1, 0.75, 0.05), alpha: 1) }
            return
        }
        let k = Self.kinds[f.kind], n = P3(-d.y, d.x, 0)
        for s in [Float(-1), 1] { pieces.append(Piece(p: f.p + n * k.r * 0.3 * s, v: P3(f.v.x * 0.4, max(0.2, f.v.y * 0.4), 0) + n * 0.55 * s, q: turn(P3(0, 1, 0), to: unit(n * s + P3(0, 0, -0.55))), w: rnd3(2.5), kind: f.kind)) }
        for _ in 0..<11 { smoke.add(f.p + rnd3(k.r * 0.6), P3(d.x, d.y, 0) * uni(0.2, 1.2) + rnd3(0.5), size: uni(0.014, 0.035), grow: 0.02, life: uni(0.3, 0.7), tint: k.pulp, alpha: 0.85, lift: -2) }
        stains.append(Stain(p: P3(f.p.x + uni(-0.1, 0.1), -floor + 0.004, f.p.z + uni(-0.1, 0.1)), tint: k.pulp, r: k.r * uni(1.6, 2.6), yaw: uni(0, 6))); if stains.count > 26 { stains.removeFirst() }
        events.append("corte"); buzz.append((h, 0.6))
        if let c = order[f.kind], c > 0 {
            order[f.kind] = c - 1; points += 10
            let t = Float(want.values.reduce(0, +)), now = t - Float(order.values.reduce(0, +)); juice = now <= 1 ? k.pulp : juice + (k.pulp - juice) / now; fill = now / t
            if order.values.allSatisfy({ $0 == 0 }) {
                let bonus = Int(left) * 2; points += 50 + bonus; served += 1; cheer = 1.6; say("Suco pronto! +\(50 + bonus)", 1.8); events += ["sino", "splash"]
                for _ in 0..<18 { smoke.add(jar + P3(uni(-0.06, 0.06), 0.24, uni(-0.06, 0.06)), P3(uni(-0.5, 0.5), uni(0.8, 1.6), uni(-0.3, 0.3)), size: 0.022, grow: 0, life: uni(0.5, 1), tint: Self.kinds.randomElement()!.pulp, alpha: 1, lift: -2.4) }
            } else { say("Falta: " + asking) }
        } else { left = max(1, left - 4); say("\(k.one.prefix(1).uppercased() + k.one.dropFirst()) não estava no pedido"); events.append("mesa") }
    }
    func update(dt: Float, eye: P3, hands: [GameHand]) {
        time += dt; textTime -= dt; smoke.update(dt); wands.update(hands, pad: pad, eye: eye, dt: dt); shown += (fill - shown) * min(1, dt * 5)
        if over > 0 { over -= dt; if over <= 0 { lives = 3; points = 0; served = 0; fruits = []; newOrder(); wait = 1.5 } }
        for i in fruits.indices { fruits[i].v.y -= 2.6 * dt; fruits[i].p += fruits[i].v * dt; fruits[i].q = spin(fruits[i].q, fruits[i].w, dt) }
        for i in pieces.indices {
            pieces[i].life -= dt; pieces[i].v.y -= 3.4 * dt; pieces[i].p += pieces[i].v * dt; pieces[i].q = spin(pieces[i].q, pieces[i].w, dt)
            let g = -floor + Self.kinds[pieces[i].kind].r * 0.5
            if pieces[i].p.y < g { pieces[i].p.y = g; pieces[i].v = P3(pieces[i].v.x * 0.5, -pieces[i].v.y * 0.3, pieces[i].v.z * 0.5); pieces[i].w *= 0.4 }
        }
        for i in stains.indices { stains[i].life -= dt }
        pieces.removeAll { $0.life <= 0 }; stains.removeAll { $0.life <= 0 }
        if over <= 0, cheer <= 0 {
            for i in fruits.indices { for h in 0..<2 where fruits[i].p.y > -9 {
                let r = fruits[i].kind < 0 ? 0.065 : Self.kinds[fruits[i].kind].r, d = max(0.4, simd_length(fruits[i].p - eye))
                if let c = wands.cuts(h, fruits[i].p, radius: r / d + (fruits[i].kind < 0 ? 0 : 0.035), eye: eye) { cut(i, by: h, c.dir) }
            } }
        }
        fruits.removeAll { $0.p.y < -floor - 0.05 }
        guard over <= 0 else { return }
        if cheer > 0 { cheer -= dt; if cheer <= 0 { newOrder(); say("Pedido: " + asking, 3) }; return }
        left -= dt
        if left <= 0 { lives -= 1; events.append("rugido"); if lives > 0 { newOrder(); say("O cliente cansou. Novo: " + asking, 3) } }
        if lives <= 0 {
            say(points > best ? "Recorde novo: \(points)!" : "Fechou a barraca: \(served) sucos", 9); if points > best { best = points; UserDefaults.standard.set(best, forKey: "sucos.recorde") }
            over = 6; fruits = []; events.append("sino"); return
        }
        wait -= dt
        if wait <= 0 {
            for _ in 0..<Int.random(in: 1...min(3, 1 + served / 2)) {
                let need = order.filter { $0.value > 0 }.map(\.key), nest = uni(0, 1) < min(0.16, 0.04 + Float(served) * 0.015)
                toss(nest ? -1 : uni(0, 1) < 0.62 ? need.randomElement() ?? 0 : Int.random(in: 0..<Self.kinds.count), x: uni(-0.42, 0.42))
            }
            wait = max(0.8, 1.7 - Float(served) * 0.06); events.append("sopro")
        }
    }
    var score: (left: String, right: String, message: String) {
        (String(repeating: "♥︎ ", count: max(0, lives)) + "  ⏱ \(Int(max(0, left)))", "\(points)  ·  recorde \(best)", textTime > 0 ? text : "Pedido: " + asking)
    }
    var look: SceneLook { var l = SceneLook(); l.center = P3(0, -0.6, -1); l.radius = 1.3; l.shadow = 0.5; return l }
    private func whole(_ p: P3, _ q: simd_quatf, _ k: Int, _ s: Float = 1) -> [Item] {
        if k < 0 {
            var o = [Item(shape: .rock, p: p, q: q, s: P3(0.12, 0.15, 0.12) * s, tint: SIMD4(0.80, 0.56, 0.24, 1))]
            for i in 0..<5 { let a = time * 7 + Float(i) * 1.26; o.append(Item(shape: .glow, p: p + P3(cos(a) * 0.10, 0.05 * sin(a * 1.7 + Float(i)), sin(a) * 0.10), s: P3(0.012, 0.012, 0.012), tint: SIMD4(1, 0.72, 0.05, 1), shadow: false)) }
            return o
        }
        let f = Self.kinds[k], d = f.r * 2 * s
        var o = [Item(shape: .ball, p: p, q: q, s: P3(d, d * f.long, d), tint: SIMD4(f.skin, 1)), Item(shape: .tube, p: p + q.act(P3(0, d * f.long * 0.47, 0)), q: q, s: P3(d * 0.09, d * 0.14, d * 0.09), tint: SIMD4(0.25, 0.16, 0.06, 1))]
        if k == 0 || k == 3 { o.append(Item(shape: .leaf, p: p + q.act(P3(0, d * f.long * 0.5, 0)), q: q * simd_quatf(angle: 1.1, axis: P3(0, 0, 1)), s: P3(d * 0.30, d * 0.55, d * 0.2), tint: SIMD4(0.12, 0.42, 0.08, 1))) }
        return o
    }
    func items(eye: P3) -> [Item] {
        var o: [Item] = []
        for f in fruits { o += whole(f.p, f.q, f.kind) }
        for f in pieces {
            let k = Self.kinds[f.kind], d = k.r * 2 * min(1, f.life * 2), up = f.q.act(P3(0, 1, 0))
            // casca de um lado, polpa do outro
            o.append(Item(shape: .half, p: f.p, q: f.q, s: P3(d, d * k.long, d), tint: SIMD4(k.skin, 1)))
            o.append(Item(shape: .tube, p: f.p - up * 0.0015, q: f.q, s: P3(d * 0.985, 0.0012, d * 0.985), tint: SIMD4(k.rind, 1)))
            o.append(Item(shape: .tube, p: f.p - up * 0.0032, q: f.q, s: P3(d * 0.84, 0.002, d * 0.84), tint: SIMD4(k.pulp, 1)))
            if let s = k.seed { for i in 0..<7 { let a = Float(i) * 0.898; o.append(Item(shape: .ball, p: f.p + f.q.act(P3(cos(a) * d * 0.26, -0.0036, sin(a) * d * 0.26)), q: f.q, s: P3(d * 0.05, 0.003, d * 0.08), tint: SIMD4(s, 1), shadow: false)) } }
        }
        for s in stains { let a = min(1, s.life / 2); o.append(Item(shape: .splat, p: s.p, q: turnY(s.yaw), s: P3(s.r, 1, s.r) * (0.4 + 0.6 * a), tint: SIMD4(s.tint, 1), shadow: false)) }
        // a jarra, com o nível do suco e as frutas que faltam em cima
        let j = jar, h = 0.20 * max(0.02, shown), hop = P3(0, cheer > 0 ? 0.03 * abs(sin(time * 12)) : 0, 0)
        o.append(Item(shape: .wood, p: j - P3(0, 0.02, 0), s: P3(0.34, 0.03, 0.24), tint: SIMD4(0.72, 0.48, 0.26, 1), ext: SIMD4(0.34, 0.03, 0.24, 3)))
        if shown > 0.03 { o.append(Item(shape: .tube, p: j + hop + P3(0, 0.004, 0), s: P3(0.118, h, 0.118), tint: SIMD4(juice, 1), ext: SIMD4(0, 0, 0.08, 0))) }
        o.append(Item(shape: .glass, p: j + hop, s: P3(0.13, 0.24, 0.13), tint: SIMD4(0.9, 0.97, 1, 1), soft: true, shadow: false))
        let miss = order.sorted { $0.key < $1.key }.flatMap { [Int](repeating: $0.key, count: $0.value) }
        for (i, k) in miss.enumerated() { let x = (Float(i) - Float(miss.count - 1) / 2) * 0.085; o += whole(j + P3(x, 0.33 + 0.006 * sin(time * 3 + Float(i)), 0.02), turnY(time), k, 0.031 / Self.kinds[k].r) }
        o += wands.items(0, tint: LanternGame.tints[0]) + wands.items(1, tint: LanternGame.tints[1])
        return o + smoke.items(eye: eye)
    }
}
