import Foundation
import simd

/// Monte o foguete na mesa, lance pelo teto e chegue à Lua.
final class RocketGame: SceneArena, Placeable, Buttoned {
    let id: Float = 32
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    private var base = Root(p: P3(0, -0.5, -0.8), yaw: 0, k: 1)
    /// Na Lua, o chão da Lua fica no chão de verdade.
    var root: Root { away ? Root(p: P3(0, -floor, 0)) : base }
    private(set) var needsSpot = true
    var spot: P3?
    enum Stage: Equatable { case build, count(Float), fly(Float), landing(Float), moon }
    private(set) var stage = Stage.build
    private struct Part { var shape: Shape, name: String, home: P3, p: P3, q = turnY(0), done = false }
    private static let K: Float = 0.072
    private var parts: [Part] = []
    private var hands = HandPair(), smoke = Smoke(), rubble = Rubble(), held: Int?, hung: Int?
    private var text = "", textTime: Float = 0, up: Float = 0, speed: Float = 0, hole: Float = 0, beat = 0
    private var rocks: [(p: P3, v: P3, s: Float, seed: Float)] = [], still: Float = 0, shakeNow: Float = 0
    private static let ceiling: Float = 1.15

    init() { reset() }
    private func reset() {
        let k = Self.K, z = P3(0, 0, 0)
        parts = [Part(shape: .engine, name: "Motor", home: z, p: P3(-0.20, 0, 0.05)), Part(shape: .hull, name: "Tanque", home: P3(0, 0.70 * k, 0), p: P3(0.22, 0, 0.02)), Part(shape: .fin, name: "Asas", home: P3(0, 0.62 * k, 0), p: P3(-0.13, 0.012, 0.17)), Part(shape: .cabin, name: "Cabine", home: P3(0, 2.20 * k, 0), p: P3(0.12, 0, 0.17)), Part(shape: .nose, name: "Bico", home: P3(0, 3.10 * k, 0), p: P3(-0.26, 0, -0.10))]
        stage = .build; up = 0; speed = 0; hole = 0; smoke = Smoke(); smoke.limit = 170; rubble.clear(); held = nil; hung = nil; rocks = []
    }
    func confirm(eye: P3) { guard needsSpot, let s = spot else { return }; let f = s - eye; base.p = s; base.yaw = atan2(-f.x, -f.z); needsSpot = false; say("Pegue o motor com a pinça e ponha no meio", 6); events.append("portal") }
    private func say(_ s: String, _ t: Float = 3) { text = s; textTime = t }
    private var next: Int? { parts.firstIndex { !$0.done } }
    private(set) var version = 0
    var buttons: [ArenaButton] {
        switch stage {
        case .build: return [next == nil ? ArenaButton(symbol: "flame.fill", title: { "LANÇAR" }, big: true) { [weak self] in self?.launch() } : ArenaButton(symbol: "wand.and.stars", title: { "Montar sozinho" }) { [weak self] in self?.auto() }, ArenaButton(symbol: "table.furniture.fill", title: { "Outro lugar" }) { [weak self] in self?.needsSpot = true }]
        case .moon, .landing: return [ArenaButton(symbol: "house.fill", title: { "Voltar para casa" }) { [weak self] in self?.home() }]
        default: return []
        }
    }
    func auto() { for i in parts.indices { parts[i].done = true; parts[i].p = parts[i].home; parts[i].q = turnY(0) }; held = nil; version += 1; say("Pronto! Aperte LANÇAR", 5); events.append("ponto") }
    func launch() { guard next == nil, stage == .build else { return }; stage = .count(5.2); beat = 6; version += 1 }
    func home() { reset(); version += 1; say("De volta para casa!"); events += ["portal", "som:0"] }

    func update(dt: Float, eye: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt; hands.update(g, eye: eye, dt: dt); smoke.update(dt); shakeNow = max(0, shakeNow - dt)
        if textTime < 0 { text = stage == .build && !needsSpot ? next.map { "Agora: \(parts[$0].name.lowercased())" } ?? "Aperte LANÇAR" : "" }
        if needsSpot { text = spot == nil ? "Aponte o celular para uma mesa ou para o chão" : "Clique aí: pinça, dedo ou toque na tela"; textTime = 0.2; if hands.h.contains(where: { $0.began || $0.poked }) { confirm(eye: eye) }; return }
        let e = root.into(eye)
        switch stage {
        case .build: assemble(e, dt)
        case .count(let t):
            let n = Int(t.rounded(.up)); if n < beat { beat = n; if n <= 5, n > 0 { text = "\(n)…"; textTime = 1.1; events.append("bola") } }
            if t < 1.6 { fire(P3(0, 0.005, 0), 0.05, dt); shakeNow = 0.2 }
            if t <= 0 { stage = .fly(0); say("Decolou!", 3); events += ["explode", "rugido"] } else { stage = .count(t - dt) }
        case .fly(let t):
            speed += dt * 0.42; up += speed * dt; stage = .fly(t + dt); shakeNow = 0.15
            fire(P3(0, up, 0), 0.05, dt)
            if Int(t * 2.5) != Int((t + dt) * 2.5) { events.append("fogo") }
            let top = Self.ceiling - root.p.y
            if up + 0.26 > top, hole == 0 {
                hole = 0.001; events += ["explode", "desaba"]; say("Furou o teto!", 2)
                for _ in 0..<46 { let a = uni(0, 6.28), r = uni(0, 0.5); rubble.add(Chunk(p: P3(cos(a) * r, top, sin(a) * r), v: rnd3(0.6), q: turnY(a), w: rnd3(6), s: P3(1, 0.35, 0.8) * uni(0.03, 0.10), tint: P3(0.72, 0.70, 0.67) * uni(0.8, 1.05), life: 7)) }
                for _ in 0..<12 { smoke.add(P3(uni(-0.4, 0.4), top, uni(-0.4, 0.4)), rnd3(0.4) - P3(0, 0.3, 0), size: 0.2, grow: 0.3, life: 1.8, tint: P3(0.7, 0.68, 0.65), alpha: 0.5) }
            }
            if hole > 0 { hole = min(1, hole + dt * 2.4) }
            if up > top + 4.5 { stage = .landing(0); smoke = Smoke(); smoke.limit = 170; rubble.clear(); still = 0; version += 1; events += ["portal", "som:13"]; say("Chegando na Lua…", 4)
                for i in 0..<12 { let a = Float(i) * 0.52 - 3, r = 0.75 + 0.35 * hash(Float(i)); rocks.append((P3(sin(a) * r, 0, -cos(a) * r), P3(0, 0, 0), 0.07 + 0.09 * hash(Float(i) + 7), Float(i))) } }
        case .landing(let t):
            stage = t > 6 ? .moon : .landing(t + dt)
            if t < 5.4 { let h = lander(t); smoke.add(P3(1.1, h, -4.2) + rnd3(0.08), P3(0, -2.4, 0), size: 0.34, grow: 0.5, life: 0.4, heat: 1, tint: P3(0.3, 0.3, 0.32), alpha: 0.9); if h < 2.2 { let a = uni(0, 6.28); smoke.add(P3(1.1 + cos(a) * 0.5, 0.1, -4.2 + sin(a) * 0.5), P3(cos(a), 0.15, sin(a)) * 2.6, size: 0.5, grow: 1.0, life: 1.3, tint: P3(0.52, 0.51, 0.49), alpha: 0.35) }; if Int(t * 2.5) != Int((t + dt) * 2.5) { events.append("fogo") } }
            if t < 5.4, t + dt >= 5.4 { events += ["soco", "sino"]; say("A Lua! Pegue as pedras com a pinça e jogue longe", 7) }
            play(eye, dt)
        case .moon: play(eye, dt)
        }
        rubble.update(dt) { [floor, base] _ in -floor - base.p.y }
    }
    private func lander(_ t: Float) -> Float { let k = min(1, t / 5.4); return 9 * (1 - k) * (1 - k) * (1 + k * 0.3) }
    private func fire(_ p: P3, _ s: Float, _ dt: Float) {
        for _ in 0..<2 { smoke.add(p + rnd3(s * 0.25), P3(uni(-0.12, 0.12), -0.75, uni(-0.12, 0.12)), size: s, grow: 0.06, life: 0.28, heat: 1, tint: P3(0.3, 0.28, 0.27), alpha: 0.95) }
        if up < 0.9 { let a = uni(0, 6.28); smoke.add(P3(cos(a) * 0.03, 0.02, sin(a) * 0.03), P3(cos(a), 0.12, sin(a)) * uni(0.25, 0.6), size: 0.07, grow: 0.22, life: 1.9, tint: P3(0.80, 0.79, 0.77), alpha: 0.5) }
    }
    private func assemble(_ e: P3, _ dt: Float) {
        for h in hands.h where h.on || h.ended {
            let p = root.into(h.pinch)
            if h.began, held == nil {
                let c = parts.indices.filter { !parts[$0].done }.map { i -> (Int, Float) in let a = aside(parts[i].p + P3(0, 0.05, 0), eye: e, hand: p); return (i, a.off < 0.07 && abs(a.along) < 0.2 ? a.off + abs(a.along) * 0.2 : 9) }.min { $0.1 < $1.1 }
                if let c, c.1 < 8 { held = c.0; events.append("toque"); say(parts[c.0].name, 1.5) }
            }
            if let i = held {
                if h.pinching {
                    let goal = p - P3(0, 0.045, 0); parts[i].p += (P3(goal.x, max(0, goal.y), goal.z) - parts[i].p) * min(1, dt * 16)
                    let s = parts[i].home, d = P3(parts[i].p.x - s.x, (parts[i].p.y - s.y) * 0.5, (parts[i].p.z - s.z) * 0.6)
                    if simd_length(d) < 0.038 {
                        if i == next { parts[i].p = s; parts[i].done = true; held = nil; version += 1; events += ["clique", "ponto"]; smoke.burst(s, 4, speed: 0.12, size: 0.04, life: 0.6, tint: P3(0.7, 0.9, 1), alpha: 0.4); say(next == nil ? "Foguete pronto! Aperte LANÇAR" : "Encaixou!", next == nil ? 6 : 1.2) }
                        else if textTime < 0.3, let n = next { say("Primeiro: \(parts[n].name.lowercased())", 1.5) }
                    }
                } else { held = nil }
            }
        }
        // o que foi solto desce até a mesa
        for i in parts.indices where !parts[i].done && i != held { let g: Float = i == 2 ? 0.012 : 0; parts[i].p.y = max(g, parts[i].p.y - dt * 0.9) }
    }
    private func play(_ eye: P3, _ dt: Float) {
        let b: Float = 0
        for h in hands.h where h.on || h.ended {
            let p = h.pinch + P3(0, floor, 0), e = eye + P3(0, floor, 0)
            if h.began, hung == nil { let c = rocks.indices.map { i -> (Int, Float) in let a = aside(rocks[i].p, eye: e, hand: p); return (i, a.off < 0.10 + rocks[i].s * 0.4 ? a.off + abs(a.along) * 0.05 : 9) }.min { $0.1 < $1.1 }; if let c, c.1 < 8 { hung = c.0; events.append("toque") } }
            if let i = hung { if h.pinching { rocks[i].v = (p - rocks[i].p) * 7; rocks[i].p += rocks[i].v * dt } else { let v = h.pinchV; rocks[i].v = simd_length(v) > 0.2 ? v * 2.2 : v; hung = nil } }
        }
        for i in rocks.indices where i != hung { rocks[i].v.y -= 1.1 * dt; rocks[i].p += rocks[i].v * dt; let g = b + rocks[i].s * 0.3; if rocks[i].p.y < g { rocks[i].p.y = g; let v = rocks[i].v; if abs(v.y) > 0.5 { events.append("mesa"); smoke.add(rocks[i].p, P3(0, 0.2, 0), size: 0.12, grow: 0.3, life: 1.1, tint: P3(0.5, 0.49, 0.47), alpha: 0.3) }; rocks[i].v = P3(v.x * 0.7, abs(v.y) > 0.25 ? -v.y * 0.45 : 0, v.z * 0.7) } }
    }
    private var away: Bool { if case .landing = stage { return true }; return stage == .moon }
    var score: (left: String, right: String, message: String) {
        switch stage { case .build: return (needsSpot ? "" : "Peças \(parts.filter(\.done).count) de 5", "", text); case .fly: return ("\(Int(speed * 9000)) km/h", "\(Int(up * 100)) km", text); default: return ("", "", text) }
    }
    var solids: [Solid] { away ? MoonScene.solids : [] }
    var look: SceneLook {
        if away { return MoonScene.look(floor: floor) }
        var l = SceneLook(); l.center = root.p + P3(0, 0.15 + min(up, 1.2) * 0.5, 0); l.radius = 0.7
        if case .count(let t) = stage, t < 1.6 { l.lamp = SIMD4(root.out(P3(0, -0.01, 0.05)), 0.16); l.lampColor = P3(3.6, 1.7, 0.6) }
        if case .fly = stage { l.lamp = SIMD4(root.out(P3(0, up - 0.06, 0.03)), 0.22); l.lampColor = P3(4, 1.9, 0.7) }
        return l
    }
    func items(eye: P3) -> [Item] {
        let k = Self.K, z = P3(1, 1, 1)
        if away {
            var o = MoonScene.items(), h: Float = 0; if case .landing(let t) = stage { h = lander(t) }
            for p in parts { o.append(Item(shape: p.shape, p: P3(1.1, h + 0.05, -4.2) + p.home / k * 0.62, s: z * 0.62)) }
            if stage == .moon { o.append(Item(shape: .flag, p: P3(-0.95, 0, -2.6), q: turnY(-0.25), s: z * 0.95, ext: SIMD4(0, 0, 0.32, 0))) }
            for r in rocks { o.append(Item(shape: .rock, p: r.p, q: turnY(r.seed * 2), s: z * r.s, tint: SIMD4(P3(0.42, 0.41, 0.39) * (0.8 + 0.4 * hash(r.seed)), 1))) }
            return o + smoke.items(eye: eye + P3(0, floor, 0))
        }
        if needsSpot { guard let s = spot else { return [] }; return [Item(shape: .holo, p: root.into(s) + P3(0, 0.004, 0), s: P3(0.28, 1, 0.28), tint: SIMD4(1, 0.4, 0.25, 0.9), ext: SIMD4(1, 0, 0, 0), soft: true, shadow: false)] }
        var o = [Item(shape: .disc, p: P3(0, 0.0008, 0), s: P3(0.8, 1, 0.8), tint: SIMD4(0, 0, 0, 1), soft: true, shadow: false), Item(shape: .tube, p: P3(0, -0.001, 0), s: P3(0.13, 0.004, 0.13), tint: SIMD4(0.22, 0.23, 0.26, 1))]
        let j = shakeNow > 0 ? rnd3(0.0012) : P3(0, 0, 0)
        for (i, p) in parts.enumerated() {
            let pad = P3(0, 0.004, 0)
            if p.done { o.append(Item(shape: p.shape, p: p.home + P3(0, up, 0) + j + pad, s: z * k)) } else {
                let bob: Float = i == next && i != held ? 0.006 * (1 + sin(time * 4)) : 0
                o.append(Item(shape: p.shape, p: p.p + P3(0, bob, 0) + pad, q: turnY(held == i ? 0 : time * 0.3), s: z * k))
                if i == next { o.append(Item(shape: p.shape, p: p.home + pad, s: z * k, tint: SIMD4(0.25, 0.85, 1, 0.75), soft: true, shadow: false)); o.append(Item(shape: .holo, p: P3(p.p.x, 0.003, p.p.z), s: P3(0.055, 1, 0.055), tint: SIMD4(0.3, 1, 0.5, 0.9), ext: SIMD4(1, 0, 0, 0), soft: true, shadow: false)) }
            }
        }
        if hole > 0 { let r = 0.55 * smooth(hole); o.append(Item(shape: .hole, p: P3(0, Self.ceiling - root.p.y, 0), s: P3(r, 1, r), soft: true, shadow: false)) }
        return o + rubble.items + smoke.items(eye: root.into(eye))
    }
    func demo(_ p: P3) { spot = p; confirm(eye: P3(0, 0, 0)) }
}
