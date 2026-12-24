import Foundation
import simd

/// Uma cidade viva em cima da mesa. Medidas na cidade: 0,84 de ponta a ponta.
final class CityGame: SceneArena, Placeable, Buttoned {
    let id: Float = 30
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    private(set) var root = Root(p: P3(0, -0.5, -0.8), yaw: 0, k: 0.75)
    private(set) var needsSpot = true
    var spot: P3?
    private var hands = HandPair()

    enum Kind { case tower, house, tree, car, person, fountain, wheel, heli, lamp }
    enum State { case fixed, held(Int), flying, gone }
    struct Thing {
        var kind: Kind, p: P3, yaw: Float, s: P3, seed: Float, tint = P3(1, 1, 1), shape = Shape.car
        var q = turnY(0), v = P3(0, 0, 0), w = P3(0, 0, 0), state = State.fixed, hp: Float = 100, fire: Float = 0, grow: Float = 0, rest: Float = 0
        // carro e gente: de onde, para onde
        var from = SIMD2<Int>(0, 0), to = SIMD2<Int>(0, 0), along: Float = 0, pace: Float = 0, parked = false, home = P3(0, 0, 0)
        var alive: Bool { if case .gone = state { return false }; return true }
        var fixed: Bool { if case .fixed = state { return true }; return false }
        var solid: Bool { kind == .tower || kind == .house }
    }
    private(set) var things: [Thing] = []
    private var smoke = Smoke(), rubble = Rubble()
    private(set) var raining = false; var night = false
    private var rain: Float = 0, wet: Float = 0, flood: Float = 0, dark: Float = 0, quake: Float = 0, flash: Float = 0
    private var bolt: [P3] = [], boltLife: Float = 0
    private var rocks: [(p: P3, v: P3)] = []
    private var twister: (p: P3, goal: P3, life: Float)?
    private var panic: Float = 0, target: P3?, text = "", textTime: Float = 0, hum = 0
    private(set) var born: Float = 0
    private var total: Float = 1
    static let nodes: [Float] = [-0.40, -0.19, 0, 0.19, 0.40]

    init() { build() }

    // MARK: construção

    private func build() {
        func u(_ a: Float, _ b: Float) -> Float { uni(a, b) }
        things = []
        let paints: [P3] = [P3(0.85, 0.08, 0.07), P3(0.95, 0.95, 0.95), P3(0.03, 0.03, 0.04), P3(0.04, 0.22, 0.62), P3(0.95, 0.62, 0.03), P3(0.45, 0.47, 0.5), P3(0.02, 0.36, 0.24)]
        for i in -2...1 { for j in -2...1 {
            let c = P3((Float(i) + 0.5) * 0.19, 0, (Float(j) + 0.5) * 0.19)
            func tree(_ x: Float, _ z: Float, _ k: Float = 1) { things.append(Thing(kind: .tree, p: c + P3(x, 0, z), yaw: u(0, 6), s: P3(1, 1, 1) * u(0.030, 0.042) * k, seed: u(0, 99), tint: P3(u(0.85, 1.25), u(0.85, 1.1), u(0.7, 1)), shape: u(0, 1) < 0.25 ? .pine : .tree, hp: 12)) }
            func tower(_ x: Float, _ z: Float, _ w: Float, _ d: Float, _ h: Float) { things.append(Thing(kind: .tower, p: c + P3(x, 0, z), yaw: 0, s: P3(w, (h / 0.0125).rounded() * 0.0125, d), seed: Float(Int.random(in: 1...400)), hp: 60 + h * 500)) }
            if i == -1, j == 0 { // praça com chafariz
                things.append(Thing(kind: .fountain, p: c, yaw: 0, s: P3(0.036, 0.036, 0.036), seed: 1, hp: 60))
                for k in 0..<12 { let a = Float(k) / 12 * 6.283 + 0.26; tree(cos(a) * 0.056, sin(a) * 0.056, 0.9) }
                continue
            }
            if i == 1, j == -2 { // parque com roda-gigante
                things.append(Thing(kind: .wheel, p: c + P3(0, 0, -0.012), yaw: 0.5, s: P3(0.15, 0.15, 0.15), seed: 2, hp: 120))
                for q in [SIMD2<Float>(-0.055, 0.052), SIMD2(0.055, 0.052), SIMD2(-0.055, -0.052), SIMD2(0.052, -0.055), SIMD2(0, 0.056), SIMD2(-0.057, 0)] { tree(q.x, q.y) }
                continue
            }
            let far = max(abs(Float(i) + 0.5), abs(Float(j) + 0.5)) > 1
            if far, (i + j * 3) % 2 == 0 { // casas
                for (x, z, a) in [(Float(-0.044), Float(-0.040), Float(0)), (0, -0.040, 0), (0.044, -0.040, 0), (-0.044, 0.040, Float.pi), (0, 0.040, .pi), (0.044, 0.040, .pi)] {
                    things.append(Thing(kind: .house, p: c + P3(x, 0, z), yaw: a, s: P3(0.029, u(0.017, 0.022), 0.032), seed: u(1, 90).rounded(), tint: [P3(0.95, 0.90, 0.80), P3(0.80, 0.88, 0.92), P3(0.95, 0.78, 0.62), P3(0.90, 0.93, 0.80)].randomElement()!, hp: 35))
                }
                for x in [Float(-0.022), 0.022, 0.064, -0.064] { tree(x, u(-0.008, 0.008), 0.8) }
            } else {
                let H: Float = far ? 1 : 1.7
                switch Int.random(in: 0...2) {
                case 0: tower(-0.033, -0.033, 0.056, 0.056, u(0.06, 0.12) * H); tower(0.033, -0.033, 0.054, 0.056, u(0.05, 0.10) * H); tower(-0.033, 0.033, 0.056, 0.052, u(0.04, 0.09) * H); tower(0.033, 0.033, 0.052, 0.052, u(0.06, 0.13) * H)
                case 1: tower(-0.024, 0, 0.066, 0.110, u(0.09, 0.15) * H); tower(0.042, -0.030, 0.042, 0.050, u(0.04, 0.08) * H); tower(0.042, 0.030, 0.042, 0.050, u(0.05, 0.09) * H)
                default: tower(0, -0.030, 0.116, 0.052, u(0.06, 0.11) * H); tower(-0.034, 0.036, 0.046, 0.046, u(0.07, 0.14) * H); tree(0.022, 0.030); tree(0.052, 0.050, 0.9); tree(0.048, 0.022, 0.8)
                }
            }
            for (x, z) in [(Float(-0.070), Float(-0.070)), (0.070, 0.070)] { things.append(Thing(kind: .lamp, p: c + P3(x, 0, z), yaw: x < 0 ? .pi * 0.75 : -.pi * 0.25, s: P3(0.026, 0.026, 0.026), seed: 0, hp: 5)) }
        } }
        for k in 0..<18 {
            let a = SIMD2(Int.random(in: 0...4), Int.random(in: 0...4)), b = Self.turn(at: a, from: a), big = k < 3 ? Shape.bus : (k < 6 ? .truck : .car), l: Float = big == .car ? 0.034 : 0.056
            things.append(Thing(kind: .car, p: P3(0, 0, 0), yaw: 0, s: P3(l, l, l), seed: u(0, 99), tint: big == .bus ? P3(0.95, 0.55, 0.02) : paints.randomElement()!, shape: big, hp: 20, from: a, to: b, along: u(0, 0.12), pace: u(0.045, 0.075)))
        }
        for _ in 0..<34 {
            let c = P3((Float(Int.random(in: -2...1)) + 0.5) * 0.19, 0, (Float(Int.random(in: -2...1)) + 0.5) * 0.19)
            things.append(Thing(kind: .person, p: c + P3(0.071, 0, 0), yaw: 0, s: P3(1, 1, 1) * 0.0125, seed: u(0, 99), tint: P3(u(0.05, 0.9), u(0.05, 0.7), u(0.05, 0.9)), hp: 5, along: u(0, 0.56), pace: u(0.008, 0.014) * (Bool.random() ? 1 : -1), home: c))
        }
        things.append(Thing(kind: .heli, p: P3(0, 0.34, 0), yaw: 0, s: P3(0.085, 0.085, 0.085), seed: 0, tint: P3(0.85, 0.08, 0.07), hp: 30))
        total = things.reduce(0) { $0 + ($1.solid ? $1.s.y * $1.s.x : 0) }
        rubble.clear(); born = 0
        for i in things.indices { things[i].q = turnY(things[i].yaw) }
        for i in things.indices where things[i].kind == .car { drive(i, 0.01) }
    }
    private static func turn(at n: SIMD2<Int>, from o: SIMD2<Int>) -> SIMD2<Int> {
        let all = [SIMD2(1, 0), SIMD2(-1, 0), SIMD2(0, 1), SIMD2(0, -1)].map { n &+ $0 }.filter { (0...4).contains($0.x) && (0...4).contains($0.y) }
        return all.filter { $0 != o }.randomElement() ?? all[0]
    }
    private static func node(_ n: SIMD2<Int>) -> P3 { P3(nodes[n.x], 0, nodes[n.y]) }

    // MARK: escolher a mesa

    func confirm(eye: P3) {
        guard needsSpot, let s = spot else { return }
        let f = s - eye
        root.p = s + P3(0, 0.012 * root.k, 0); root.yaw = atan2(-f.x, -f.z)
        needsSpot = false; if born > 1 { born = 1 }
        say("Pinça pega. Mão aberta derruba", 6); events += ["portal", "som:8"]
    }
    func resize(_ k: Float) { root.k = max(0.35, min(2.4, root.k * k)) }

    var buttons: [ArenaButton] {
        [ArenaButton(symbol: "cloud.rain.fill", title: { [weak self] in self?.raining == true ? "Parar chuva" : "Chuva" }) { [weak self] in self?.toggleRain() },
         ArenaButton(symbol: "bolt.fill", title: { "Raio" }) { [weak self] in self?.strike() },
         ArenaButton(symbol: "flame.fill", title: { "Meteoro" }) { [weak self] in self?.meteor() },
         ArenaButton(symbol: "tornado", title: { "Tornado" }) { [weak self] in self?.tornado() },
         ArenaButton(symbol: "waveform.path.ecg", title: { "Terremoto" }) { [weak self] in self?.shake() },
         ArenaButton(symbol: "moon.fill", title: { [weak self] in self?.night == true ? "Dia" : "Noite" }) { [weak self] in self?.night.toggle() },
         ArenaButton(symbol: "arrow.up.left.and.arrow.down.right", title: { "Maior" }) { [weak self] in self?.resize(1.25) },
         ArenaButton(symbol: "arrow.down.right.and.arrow.up.left", title: { "Menor" }) { [weak self] in self?.resize(0.8) },
         ArenaButton(symbol: "hammer.fill", title: { "Reconstruir" }) { [weak self] in self?.rebuild() },
         ArenaButton(symbol: "table.furniture.fill", title: { "Outro lugar" }) { [weak self] in self?.needsSpot = true }]
    }
    var panelRows: Int { 3 }
    private func say(_ s: String, _ t: Float = 2.5) { text = s; textTime = t }
    func rebuild() { build(); smoke = Smoke(); twister = nil; rocks = []; raining = false; flood = 0; panic = 0; say("Cidade nova!"); events += ["portal", "som:8"] }
    func toggleRain() { raining.toggle(); say(raining ? "Começou a chover" : "A chuva parou"); events.append(raining ? "som:12" : "som:8") }
    /// Onde o dedo aponta, ou um prédio qualquer.
    private func aimed() -> P3 {
        if let t = target { return t }
        if let b = things.filter({ $0.solid && $0.fixed }).max(by: { $0.s.y * $0.seed.truncatingRemainder(dividingBy: 7) < $1.s.y * $1.seed.truncatingRemainder(dividingBy: 7) }) { return b.p }
        return P3(uni(-0.3, 0.3), 0, uni(-0.3, 0.3))
    }
    func strike() {
        let a = aimed(), top = things.filter { $0.solid && $0.fixed && abs($0.p.x - a.x) < 0.03 && abs($0.p.z - a.z) < 0.03 }.map(\.s.y).max() ?? 0
        var p = P3(a.x + uni(-0.08, 0.08), 0.62, a.z + uni(-0.08, 0.08)); bolt = [p]
        let end = P3(a.x, top, a.z)
        for i in 1...9 { let k = Float(i) / 9; let go: Float = 1 / Float(10 - i); p += (end - p) * go; if i < 9 { let j: Float = 0.022 * (1 - k * 0.4); p += rnd3(j) }; bolt.append(p) }
        boltLife = 0.45; flash = 1; blast(end, 0.06, 55, fire: true); events += ["trovao"]; say("Raio!")
    }
    func meteor() { let a = aimed(); rocks.append((a + P3(0.55, 1.05, -0.35), P3(-0.55, -1.05, 0.35) / 1.15)); say("Meteoro chegando!"); events.append("fogo") }
    func tornado() { twister = (P3(-0.42, 0, uni(-0.3, 0.3)), P3(0.2, 0, 0), 13); say("Tornado!"); events.append("sopro") }
    func shake() { quake = 4; say("Terremoto!"); events += ["rachando", "rugido"] }

    // MARK: estragos

    private func hurt(_ i: Int, _ k: Float, _ push: P3 = P3(0, 0, 0)) {
        guard things[i].alive else { return }
        things[i].hp -= k; panic = max(panic, 6)
        guard things[i].hp <= 0 else { return }
        wreck(i, push)
    }
    private func wreck(_ i: Int, _ push: P3) {
        let t = things[i]; things[i].state = .gone
        switch t.kind {
        case .tower, .house:
            let n = SIMD3<Int>(max(1, Int(t.s.x / 0.020)), max(1, min(7, Int(t.s.y / 0.022))), max(1, Int(t.s.z / 0.020)))
            let c = P3(t.s.x / Float(n.x), t.s.y / Float(n.y), t.s.z / Float(n.z)), h = t.seed.truncatingRemainder(dividingBy: 5)
            let walls: [P3] = [P3(0.16, 0.22, 0.27), P3(0.40, 0.17, 0.11), P3(0.55, 0.50, 0.42), P3(0.45, 0.46, 0.48), P3(0.58, 0.36, 0.22)]
            let k: P3 = t.kind == .house ? t.tint * 0.6 : walls[min(4, Int(h))]
            for x in 0..<n.x { for y in 0..<n.y { for z in 0..<n.z where n.x * n.y * n.z < 30 || Int.random(in: 0...2) > 0 {
                let ox: Float = (Float(x) + 0.5) * c.x - t.s.x / 2, oy: Float = (Float(y) + 0.5) * c.y, oz: Float = (Float(z) + 0.5) * c.z - t.s.z / 2, o = P3(ox, oy, oz)
                var fling: P3 = t.v * 0.6 + rnd3(0.16); fling += push * (0.4 + Float(y) * 0.12); fling += P3(ox, 0, oz) * 3
                rubble.add(Chunk(p: t.p + t.q.act(o), v: fling, q: t.q, w: rnd3(9), s: c * uni(0.45, 0.95), tint: k * uni(0.6, 1.1), life: uni(14, 26)))
            } } }
            smoke.burst(t.p + P3(0, 0.02, 0), 9, speed: 0.16, size: 0.075, life: 2.6)
            for _ in 0..<3 { smoke.add(t.p + P3(0, uni(0, max(0.01, t.s.y)), 0), rnd3(0.05), size: 0.07, grow: 0.07, life: 2.4) }
            events.append(t.s.y > 0.07 ? "desaba" : "quebra")
        case .car, .heli:
            smoke.burst(t.p, 5, speed: 0.12, size: 0.045, life: 0.9, heat: 1, tint: P3(0.12, 0.11, 0.10), alpha: 0.9)
            for _ in 0..<8 { rubble.add(Chunk(p: t.p, v: rnd3(0.4) + P3(0, 0.5, 0), q: turnY(0), w: rnd3(14), s: P3(1, 0.5, 0.8) * uni(0.004, 0.010), tint: Bool.random() ? t.tint * 0.7 : P3(0.05, 0.05, 0.06), life: 9)) }
            events.append("explode")
        case .tree, .person, .lamp:
            if t.kind == .tree { for _ in 0..<5 { rubble.add(Chunk(p: t.p + P3(0, t.s.y * 0.6, 0), v: rnd3(0.25) + push * 0.5, q: turnY(0), w: rnd3(8), s: P3(1, 1, 1) * uni(0.005, 0.012), tint: P3(0.10, 0.24, 0.05), life: 7, shape: .ball)) } } else if t.kind == .person { things[i].rest = 9 }
        case .fountain, .wheel:
            for _ in 0..<16 { rubble.add(Chunk(p: t.p + P3(uni(-0.4, 0.4), uni(0, 1), uni(-0.1, 0.1)) * t.s.x, v: rnd3(0.3) + push, q: turnY(uni(0, 6)), w: rnd3(9), s: P3(3, 0.5, 0.5) * uni(0.005, 0.010), tint: t.kind == .wheel ? P3(0.7, 0.72, 0.75) : P3(0.5, 0.48, 0.44), life: 16)) }
            events.append("quebra")
        }
    }
    private func blast(_ p: P3, _ r: Float, _ k: Float, fire: Bool = false) {
        smoke.burst(p + P3(0, 0.01, 0), 9, speed: r * 3, size: r * 0.9, life: 0.8, heat: 1, tint: P3(0.14, 0.12, 0.10), alpha: 0.95)
        smoke.burst(p, 6, speed: r * 1.6, size: r * 1.0, life: 2.6, tint: P3(0.22, 0.20, 0.19), alpha: 0.7)
        for i in things.indices where things[i].alive {
            let t = things[i], d0 = SIMD2(max(0, abs(t.p.x - p.x) - (t.solid ? t.s.x / 2 : 0)), max(0, abs(t.p.z - p.z) - (t.solid ? t.s.z / 2 : 0))), d = simd_length(d0)
            guard d < r, t.p.y < p.y + 0.12 else { continue }
            let f = 1 - d / r, away = P3(t.p.x - p.x, 0.04, t.p.z - p.z), l = max(0.02, simd_length(away))
            if fire, t.solid || t.kind == .tree { things[i].fire = 9 }
            if t.kind == .car || t.kind == .person || t.kind == .tree, t.fixed { things[i].state = .flying; things[i].v = away / l * 0.5 * f + P3(0, 0.6 * f, 0); things[i].w = rnd3(9) }
            hurt(i, k * (0.35 + f), away / l * 0.35)
        }
        panic = 8
    }

    // MARK: passo

    private func drive(_ i: Int, _ dt: Float) {
        guard !things[i].parked else { return }
        let a = Self.node(things[i].from), b = Self.node(things[i].to), l = max(0.01, simd_length(b - a)), f = (b - a) / l, r = P3(-f.z, 0, f.x)
        var pace = things[i].pace * (panic > 0 ? 1.7 : 1) * (1 - smooth(flood / 0.010))
        // não bate no da frente
        for j in things.indices where j != i && things[j].kind == .car && things[j].alive {
            let v = things[j].p - things[i].p, k = simd_dot(v, f)
            if k > 0, k < 0.018 + (things[i].s.z + things[j].s.z) * 0.5, abs(simd_dot(v, r)) < 0.008, abs(v.y) < 0.02 { pace = 0; break }
        }
        things[i].along += pace * dt
        if things[i].along >= l { let n = Self.turn(at: things[i].to, from: things[i].from); things[i].along -= l; things[i].from = things[i].to; things[i].to = n; return }
        let g = a + f * things[i].along + r * 0.0095 + P3(0, max(0, flood - 0.004) + (flood > 0.006 ? 0.0015 * sin(time * 2 + things[i].seed) : 0), 0)
        let e = things[i].p, near = simd_length(g - e) < 0.05 ? min(1, dt * 9) : 1
        things[i].p = e + (g - e) * near
        let q = simd_quatf(from: P3(0, 0, -1), to: f)
        things[i].q = near < 1 ? simd_slerp(things[i].q, q, min(1, dt * 7)) : q
    }
    private func walk(_ i: Int, _ dt: Float) {
        if things[i].rest > 0 { things[i].rest -= dt; return }
        things[i].along += things[i].pace * dt * (panic > 0 ? 5 : 1)
        let h: Float = 0.0705, L = h * 8, s = things[i].along - (things[i].along / L).rounded(.down) * L, side = Int(s / (h * 2)), k = s - Float(side) * h * 2 - h
        let o = [P3(k, 0, -h), P3(h, 0, k), P3(-k, 0, h), P3(-h, 0, -k)][min(3, side)]
        things[i].p = things[i].home + o + P3(0, abs(sin(time * (panic > 0 ? 18 : 7) + things[i].seed)) * 0.0012, 0)
        things[i].q = turnY([-Float.pi / 2, .pi, .pi / 2, 0][min(3, side)] + (things[i].pace < 0 ? .pi : 0))
    }

    func update(dt: Float, eye: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt
        if textTime < 0 { text = "" }
        let e = root.into(eye)
        hands.update(g, eye: eye, dt: dt)
        if needsSpot { text = spot == nil ? "Aponte o celular para uma mesa ou para o chão" : "Clique aí: pinça, dedo ou toque na tela"; textTime = 0.2; if hands.h.contains(where: { $0.began || $0.poked }) { confirm(eye: eye) }; return }
        born += dt; panic -= dt; flash = max(0, flash - dt * 3); boltLife -= dt
        rain += ((raining ? 1 : 0) - rain) * min(1, dt * 0.8); wet += ((raining ? 1 : 0) - wet) * dt * (raining ? 0.35 : 0.06)
        flood = max(0, min(0.016, flood + (rain > 0.8 ? 0.0008 : -0.0012) * dt)); dark += ((night ? 1 : 0) - dark) * min(1, dt * 1.5)
        handle(e, dt)
        for i in things.indices {
            switch things[i].state {
            case .gone:
                if things[i].kind == .person { things[i].rest -= dt; if things[i].rest <= 0 { things[i].state = .fixed; things[i].hp = 5; things[i].rest = 0 } }
                continue
            case .held: continue
            case .flying: fly(i, dt); continue
            case .fixed: break
            }
            switch things[i].kind {
            case .car: drive(i, dt)
            case .person: walk(i, dt)
            case .heli: let a = time * 0.45, p = P3(cos(a) * 0.30, 0.33 + 0.02 * sin(time * 1.3), sin(a * 0.8) * 0.27), d = p - things[i].p; things[i].p += d * min(1, dt * 2); if simd_length(d) > 0.002 { let y = atan2(-d.x, -d.z); things[i].q = simd_slerp(things[i].q, turnY(y) * simd_quatf(angle: -0.14, axis: P3(1, 0, 0)), min(1, dt * 3)) }
            default: break
            }
            if things[i].fire > 0 {
                things[i].fire -= dt * (rain > 0.3 ? 4 : 1)
                if uni(0, 1) < dt * 9 { let t = things[i]; smoke.add(t.p + P3(uni(-0.5, 0.5) * t.s.x, t.s.y * uni(0.5, 1), uni(-0.5, 0.5) * t.s.z), P3(0, 0.06, 0), size: 0.028, grow: 0.045, life: 1.6, heat: 1, tint: P3(0.10, 0.09, 0.09), alpha: 0.8, lift: 0.05) }
                hurt(i, dt * 5)
            }
        }
        if quake > 0 {
            quake -= dt
            if uni(0, 1) < dt * 5, let i = things.indices.filter({ things[$0].solid && things[$0].fixed }).randomElement() { hurt(i, 45) }
            if uni(0, 1) < dt * 3 { events.append("rachando") }
        }
        for k in rocks.indices {
            rocks[k].p += rocks[k].v * dt
            smoke.add(rocks[k].p, rnd3(0.02), size: 0.045, grow: 0.05, life: 0.7, heat: 1, tint: P3(0.15, 0.13, 0.12), alpha: 0.8)
            if rocks[k].p.y < 0.03 { blast(P3(rocks[k].p.x, 0, rocks[k].p.z), 0.14, 130, fire: true); flash = 0.6; quake = max(quake, 0.5); events += ["explode", "desaba"] }
        }
        rocks.removeAll { $0.p.y < 0.03 }
        if var w = twister {
            w.life -= dt; let d = w.goal - w.p
            if simd_length(d) < 0.04 { w.goal = P3(uni(-0.34, 0.34), 0, uni(-0.34, 0.34)) } else { w.p += simd_normalize(d) * dt * 0.085 }
            for _ in 0..<2 { let y = uni(0, 0.34), a = time * 9 + y * 20, r = 0.012 + y * 0.18; smoke.add(w.p + P3(cos(a) * r, y, sin(a) * r), P3(-sin(a), 0.1, cos(a)) * 0.35, size: 0.03 + y * 0.12, grow: 0.03, life: 0.55, tint: P3(0.42, 0.40, 0.38), alpha: 0.55) }
            for i in things.indices where things[i].alive {
                let v = P3(w.p.x - things[i].p.x, 0, w.p.z - things[i].p.z), l = max(0.01, simd_length(v))
                if l < 0.085, things[i].fixed { if things[i].solid { hurt(i, dt * 45, P3(-v.z, 1, v.x) / l * 0.4) } else if things[i].kind != .wheel && things[i].kind != .fountain { things[i].state = .flying; things[i].v = P3(-v.z / l, 1.2, v.x / l) * 0.5; things[i].w = rnd3(8) } }
                else if l < 0.12, case .flying = things[i].state, things[i].p.y < 0.3 { let u: P3 = v / l; var f = P3(-u.z * 1.6, 3.2, u.x * 1.6); f += u * 1.2; things[i].v += f * dt }
            }
            panic = 5; if Int(w.life * 1.5) != Int((w.life + dt) * 1.5) { events.append("sopro") }
            twister = w.life > 0 ? w : nil
        }
        smoke.update(dt); rubble.update(dt) { p in max(abs(p.x), abs(p.z)) < 0.42 ? 0 : -0.012 }
    }

    private func handle(_ e: P3, _ dt: Float) {
        target = nil
        for (n, h) in hands.h.enumerated() where h.on || h.ended {
            let pinch = root.into(h.pinch), palm = root.into(h.palm), tip = root.into(h.tip), k = 1 / root.k
            if h.began {
                var best: (Int, Float)?
                for i in things.indices where things[i].fixed || { if case .flying = things[i].state { return true }; return false }() {
                    let t = things[i], H = t.solid ? t.s.y : t.s.y * 0.6, m = P3(t.p.x, t.p.y + max(0, min(H, pinch.y - t.p.y)), t.p.z), a = aside(m, eye: e, hand: pinch)
                    let small: Float = t.kind == .car || t.kind == .heli ? 0.012 : (t.kind == .person || t.kind == .lamp ? -0.004 : 0)
                    let off = max(0, a.off - (t.solid ? min(t.s.x, t.s.z) * 0.45 : t.s.x * 0.3)), sc = off + abs(a.along) * 0.22 - small
                    if off < 0.030 * max(1, k), abs(a.along) < 0.17 * k, sc < best?.1 ?? 9 { best = (i, sc) }
                }
                if let (i, _) = best {
                    things[i].state = .held(n); things[i].fire = 0; things[i].w = P3(0, 0, 0); panic = max(panic, 5); events.append("toque")
                    let t = things[i]
                    if t.solid { smoke.burst(t.p, 8, speed: 0.12, size: 0.05, life: 1.6); events.append("quebra"); for _ in 0..<8 { rubble.add(Chunk(p: t.p + P3(uni(-0.5, 0.5) * t.s.x, 0.005, uni(-0.5, 0.5) * t.s.z), v: rnd3(0.12), q: turnY(1), w: rnd3(5), s: P3(1, 0.6, 0.8) * uni(0.005, 0.012), tint: P3(0.3, 0.28, 0.26), life: 20)) } }
                    say(["", ""][0] + (t.solid ? "Pegou um prédio!" : (t.kind == .car ? "Pegou o carro!" : (t.kind == .heli ? "Pegou o helicóptero!" : (t.kind == .person ? "Socorro!" : "Pegou!")))), 1.5)
                }
            }
            if let i = things.firstIndex(where: { if case .held(let m) = $0.state { return m == n }; return false }) {
                let t = things[i], hang: Float = t.solid || t.kind == .wheel ? t.s.y * 0.9 : (t.kind == .heli ? 0 : t.s.y * 0.5)
                if h.pinching {
                    var g = pinch - P3(0, hang, 0); g.y = max(-0.01, g.y)
                    things[i].p += (g - t.p) * min(1, dt * 16)
                    let v = root.dir(h.pinchV) / root.k, tilt = simd_quatf(angle: max(-0.6, min(0.6, simd_length(v) * 0.5)), axis: simd_length(v) > 0.05 ? simd_normalize(P3(v.z, 0, -v.x) + P3(0, 1e-5, 0)) : P3(1, 0, 0)), y = t.q.act(P3(0, 0, -1))
                    things[i].q = simd_slerp(t.q, tilt * turnY(atan2(-y.x, -y.z)), min(1, dt * 6))
                } else { things[i].state = .flying; let v = root.dir(h.pinchV) / root.k, l = simd_length(v); things[i].v = l > 3 ? v * 3 / l : v; things[i].w = P3(v.z, 0, -v.x) * 2.2 }
            }
            if h.pointing, !h.pinching { let d = tip - e; if d.y < -0.01 { let q = e + d * (-e.y / d.y); if max(abs(q.x), abs(q.z)) < 0.45 { target = q } } }
            // tapa: mão rápida por dentro da cidade
            let v = root.dir(h.palmV) / root.k, l = simd_length(v)
            if h.fresh, !h.pinching, !h.pointing, l > 0.75 {
                for i in things.indices where things[i].fixed && things[i].kind != .person {
                    let t = things[i], m = P3(t.p.x, t.p.y + max(0, min(t.s.y, palm.y - t.p.y)), t.p.z), a = aside(m, eye: e, hand: palm)
                    guard a.off < 0.05 * k + t.s.x * 0.4, abs(a.along) < 0.10 * k else { continue }
                    let push = v / l * min(1.4, l * 0.5)
                    if t.solid || t.kind == .fountain || t.kind == .wheel { hurt(i, 26 + l * 26, push) } else { things[i].state = .flying; things[i].v = push + P3(0, 0.5, 0); things[i].w = rnd3(9) }
                    if t.solid, things[i].alive { smoke.burst(m, 2, speed: 0.1, size: 0.04, life: 1); events.append("quebra") }
                }
            }
        }
    }

    private func fly(_ i: Int, _ dt: Float) {
        things[i].v.y -= 2.4 * dt; things[i].p += things[i].v * dt; things[i].q = spin(things[i].q, things[i].w, dt)
        let t = things[i], speed = simd_length(t.v), inside = max(abs(t.p.x), abs(t.p.z)) < 0.42, G: Float = inside ? 0 : -0.012
        // bate nos prédios
        if speed > 0.4 { for j in things.indices where j != i && things[j].solid && things[j].fixed {
            let b = things[j]
            guard abs(t.p.x - b.p.x) < b.s.x / 2 + 0.008, abs(t.p.z - b.p.z) < b.s.z / 2 + 0.008, t.p.y < b.s.y, t.p.y > -0.02 else { continue }
            hurt(j, (t.solid ? 90 : 26) * speed, t.v * 0.4); smoke.burst(t.p, 3, speed: 0.1, size: 0.04, life: 1)
            things[i].v = P3(-t.v.x * 0.25, t.v.y * 0.4, -t.v.z * 0.25); hurt(i, 24 * speed)
            return
        } }
        guard t.p.y < G else { return }
        things[i].p.y = G
        let up = t.q.act(P3(0, 1, 0)).y, hit = abs(t.v.y)
        if speed > 0.35 { events.append("mesa") }
        if t.kind == .person { things[i].state = .fixed; things[i].rest = 0.8; things[i].home = P3(((t.p.x / 0.19).rounded(.down) + 0.5) * 0.19, 0, ((t.p.z / 0.19).rounded(.down) + 0.5) * 0.19); return }
        if t.solid || t.kind == .wheel || t.kind == .fountain || t.kind == .heli, hit > 0.55 || up < 0.75 { wreck(i, P3(t.v.x, 0, t.v.z) * 0.5); for j in things.indices where j != i && things[j].alive && simd_length(SIMD2(things[j].p.x - t.p.x, things[j].p.z - t.p.z)) < 0.05 + t.s.x * 0.4 { hurt(j, 50) }; return }
        if hit > 1.1 { hurt(i, 30); if !things[i].alive { return } }
        if hit > 0.25 { things[i].v = P3(t.v.x * 0.6, hit * 0.3, t.v.z * 0.6); things[i].w *= 0.6; return }
        // assentou
        let f = t.q.act(P3(0, 0, -1)); things[i].state = .fixed; things[i].v = P3(0, 0, 0)
        if t.kind == .car {
            // perto de uma rua, volta a andar
            var best: (SIMD2<Int>, SIMD2<Int>, Float, Float)?
            for x in 0...4 { for z in 0...4 { for d in [SIMD2(1, 0), SIMD2(0, 1), SIMD2(-1, 0), SIMD2(0, -1)] {
                let a = SIMD2(x, z), b = a &+ d; guard (0...4).contains(b.x), (0...4).contains(b.y) else { continue }
                let A = Self.node(a), B = Self.node(b), u = (B - A) / simd_length(B - A), k = simd_dot(t.p - A, u); guard k > 0, k < simd_length(B - A) else { continue }
                let off = simd_length(t.p - A - u * k) - simd_dot(u, f) * 0.004; if off < best?.3 ?? 0.032 { best = (a, b, k, off) }
            } } }
            if let b = best, up > 0.2 { things[i].from = b.0; things[i].to = b.1; things[i].along = b.2; things[i].parked = false } else { things[i].parked = true; if up > 0.2 { things[i].q = turnY(atan2(-f.x, -f.z)) } }
        } else { things[i].q = turnY(atan2(-f.x, -f.z)); if t.solid { smoke.burst(t.p, 4, speed: 0.08, size: 0.04, life: 1.2) } }
    }

    // MARK: desenho

    var destroyed: Float { 1 - things.reduce(0) { $0 + ($1.solid && $1.alive ? $1.s.y * $1.s.x : 0) } / total }
    var score: (left: String, right: String, message: String) { needsSpot ? ("", "", text) : ("Destruição \(Int((destroyed * 100).rounded()))%", "\(things.filter { $0.solid && $0.alive }.count) prédios", text) }
    var look: SceneLook {
        var l = SceneLook()
        let d = dark, r = rain * 0.45
        let day: P3 = l.sunColor * (1 - d), moon: P3 = P3(0.10, 0.13, 0.22) * d, fl: P3 = P3(1.6, 1.8, 2.4) * flash; l.sunColor = (day + moon) * (1 - r) + fl
        let sd: P3 = l.sky * (1 - d), sn: P3 = P3(0.06, 0.08, 0.16) * d; l.sky = (sd + sn) * (1 - r * 0.5) + fl * 0.25; l.ground = l.ground * (1 - d * 0.88)
        l.night = d; l.wet = wet; l.center = root.p; l.radius = 0.68 * root.k; l.shadow = 0.6 * (1 - r * 0.6)
        if let b = rocks.first { l.lamp = SIMD4(root.out(b.p), 0.16 * root.k); l.lampColor = P3(4, 1.6, 0.4) } else if let b = things.first(where: { $0.fire > 0 && $0.alive }) { l.lamp = SIMD4(root.out(b.p + P3(0, b.s.y + 0.03, 0)), 0.07 * root.k); l.lampColor = P3(2.6, 1.0, 0.25) * (0.8 + 0.2 * sin(time * 21)) }
        return l
    }
    func items(eye: P3) -> [Item] {
        if needsSpot {
            guard let s = spot else { return [] }
            let o = root.into(s) + P3(0, 0.004, 0), k = 0.44
            return [Item(shape: .holo, p: o, s: P3(1, 1, 1) * Float(k), tint: SIMD4(0.25, 0.85, 1, 0.9), ext: SIMD4(1, 0, 0, 0), soft: true, shadow: false)]
        }
        let e = root.into(eye), g = { (t: Float) -> Float in smooth((self.born - t) / 0.7) }
        let j = quake > 0 ? P3(sin(time * 47), 0, cos(time * 39)) * 0.0022 * min(1, quake) : P3(0, 0, 0)
        var o: [Item] = [
            Item(shape: .disc, p: P3(0, -0.0118, 0), s: P3(0.95, 1, 0.95), tint: SIMD4(0, 0, 0, 1), soft: true, shadow: false),
            Item(shape: .soft, p: P3(0, -0.0065, 0) + j, s: P3(0.844, 0.0118, 0.844), tint: SIMD4(0.10, 0.09, 0.085, 1)),
            Item(shape: .plane, p: P3(0, 0.0002, 0) + j, s: P3(0.838, 0.838, 0.838), shadow: false)]
        for t in things where t.alive {
            let G: Float = max(0.02, g(simd_length(SIMD2(t.p.x, t.p.z)) * 1.6)), p: P3 = t.fixed ? t.p + j : t.p, tint = SIMD4<Float>(t.tint, 1)
            let full: Float = t.kind == .house ? 35 : 60 + t.s.y * 500, dm: Float = min(0.95, max(0, 1 - t.hp / full))
            let sway = t.fixed && quake > 0 && t.solid ? simd_quatf(angle: 0.05 * sin(time * 17 + t.seed), axis: P3(0.7, 0, 0.7)) * t.q : t.q
            func part(_ s: Shape, _ at: P3, _ z: P3, _ c: SIMD4<Float> = SIMD4(1, 1, 1, 1), ext: SIMD4<Float> = SIMD4(0, 0, 0, 0), yaw: Float = 0) { o.append(Item(shape: s, p: p + sway.act(at * P3(1, G, 1)), q: sway * turnY(yaw), s: P3(z.x, z.y * G, z.z), tint: c, ext: ext)) }
            switch t.kind {
            case .tower:
                let m = Int(t.seed), id = t.seed + 0.004 + dm * 0.98
                func roof(_ y: Float, _ w: Float, _ d: Float) {
                    switch m % 4 {
                    case 0: part(.tank, P3(w * 0.18, y, -d * 0.15), P3(1, 1, 1) * 0.018)
                    case 1: part(.antenna, P3(0, y, 0), P3(0.030, 0.05 + t.s.y * 0.12, 0.030)); part(.box, P3(w * 0.2, y, d * 0.2), P3(0.012, 0.006, 0.009), SIMD4(0.35, 0.36, 0.38, 1))
                    case 2: for a in 0..<3 { part(.box, P3((Float(a) - 1) * w * 0.26, y, d * 0.12), P3(0.009, 0.005, 0.009), SIMD4(0.42, 0.43, 0.45, 1)) }
                    default: part(.box, P3(-w * 0.12, y, 0), P3(w * 0.38, 0.010, d * 0.40), SIMD4(0.28, 0.27, 0.26, 1))
                    }
                }
                if t.s.y > 0.125 { // recuo no alto
                    let h1 = (t.s.y * 0.62 / 0.0125).rounded() * 0.0125, h2 = t.s.y - h1
                    part(.tower, P3(0, 0, 0), P3(t.s.x, h1, t.s.z), ext: SIMD4(t.s.x, h1, t.s.z, id)); part(.tower, P3(0, h1, 0), P3(t.s.x * 0.72, h2, t.s.z * 0.72), ext: SIMD4(t.s.x * 0.72, h2, t.s.z * 0.72, id)); roof(t.s.y, t.s.x * 0.72, t.s.z * 0.72)
                } else { part(.tower, P3(0, 0, 0), t.s, ext: SIMD4(t.s, id)); roof(t.s.y, t.s.x, t.s.z) }
            case .house:
                part(.box, P3(0, 0, 0), t.s, tint * (1 - dm * 0.7)); part(.gable, P3(0, t.s.y, 0), P3(t.s.x, 0.012, t.s.z), Int(t.seed) % 2 == 0 ? SIMD4(0.42, 0.13, 0.08, 1) : SIMD4(0.24, 0.20, 0.20, 1))
                let lit: Float = night ? 1 : 0; part(.box, P3(0, 0, -t.s.z / 2), P3(0.006, 0.011, 0.0012), SIMD4(0.22, 0.10, 0.05, 1)); for x in [Float(-0.0095), 0.0095] { part(.box, P3(x, 0.006, -t.s.z / 2), P3(0.006, 0.006, 0.0012), lit > 0 ? SIMD4(1, 0.66, 0.28, 1) : SIMD4(0.05, 0.08, 0.11, 1), ext: SIMD4(0, 0, lit, 0)) }
                part(.box, P3(t.s.x * 0.28, t.s.y, 0.006), P3(0.004, 0.013, 0.004), SIMD4(0.35, 0.16, 0.11, 1))
            case .tree: part(t.shape, P3(0, 0, 0), t.s, tint * (t.fire > 0 ? 0.4 : 1))
            case .car: part(t.shape, P3(0, 0, 0), t.s, tint * max(0.25, t.hp / 20))
                if dark > 0.4, t.fixed { o.append(Item(shape: .puff, p: p + t.q.act(P3(0, 0.001, -t.s.z * 0.95)), q: simd_quatf(angle: -.pi / 2, axis: P3(1, 0, 0)), s: P3(0.034, 0.034, 0.034), tint: SIMD4(0.5, 0.4, 0.2, 0.30 * dark), ext: SIMD4(0.85, 3, 0, 0), soft: true, shadow: false)) }
            case .person: part(.person, P3(0, 0, 0), t.s, tint)
            case .fountain: part(.fountain, P3(0, 0, 0), t.s)
            case .wheel: part(.frame, P3(0, 0, 0), t.s); let c = p + sway.act(P3(0, 0.5 * t.s.y * G, 0)), a = time * 0.35
                o.append(Item(shape: .wheel, p: c, q: sway * simd_quatf(angle: a, axis: P3(0, 0, 1)), s: t.s * G))
                for k in 0..<8 { let b = a + Float(k) / 8 * 2 * .pi, h = P3(cos(b) * 0.44, sin(b) * 0.44 - 0.035, 0) * t.s.x * G; o.append(Item(shape: .soft, p: c + sway.act(h), q: sway, s: P3(0.075, 0.065, 0.075) * t.s.x, tint: [SIMD4(0.85, 0.1, 0.1, 1), SIMD4(0.95, 0.65, 0.05, 1), SIMD4(0.08, 0.4, 0.8, 1), SIMD4(0.1, 0.6, 0.3, 1)][k % 4])) }
            case .heli: part(.heli, P3(0, 0, 0), t.s, tint); part(.rotor, P3(0, 0.20 * t.s.y, -0.08 * t.s.z), t.s * 1.05, yaw: time * 34)
            case .lamp: part(.lamp, P3(0, 0, 0), t.s)
            }
        }
        for t in things where t.solid && !t.alive { for k in 0..<4 { let h = t.seed + Float(k); o.append(Item(shape: .rock, p: P3(t.p.x + (hash(h) - 0.5) * t.s.x * 0.6, 0.001, t.p.z + (hash(h + 5) - 0.5) * t.s.z * 0.6), q: turnY(h), s: P3(0.026, 0.016, 0.024) * (0.7 + 0.6 * hash(h + 9)), tint: SIMD4(P3(0.34, 0.31, 0.29) * (0.7 + 0.5 * hash(h + 2)), 1))) } }
        o += rubble.items
        for r in rocks { o.append(Item(shape: .rock, p: r.p, q: turnY(time * 5), s: P3(0.05, 0.05, 0.05), tint: SIMD4(0.35, 0.18, 0.10, 1), ext: SIMD4(0, 0, 1.2, 0))) }
        if boltLife > 0 { for (a, b) in zip(bolt, bolt.dropFirst()) { let d = b - a, l = simd_length(d); o.append(Item(shape: .tube, p: a, q: simd_quatf(from: P3(0, 1, 0), to: d / l), s: P3(0.005, l, 0.005) * (sin(time * 90) > -0.4 ? 1 : 0.4), tint: SIMD4(1, 1, 1, 1), ext: SIMD4(0, 0, 6, 0), shadow: false)) } }
        if flood > 0.0015 { o.append(Item(shape: .water, p: P3(0, flood * 0.75, 0), s: P3(0.838, 1, 0.838), tint: SIMD4(0.22, 0.30, 0.30, 1), ext: SIMD4(min(0.78, flood * 90), 0, 0, 0), soft: true, shadow: false)) }
        if rain > 0.03 {
            for i in 0..<Int(rain * 210) { let f = Float(i), y = 0.50 - (hash(f) + time * (1.5 + 0.4 * hash(f + 3))).truncatingRemainder(dividingBy: 1) * 0.50; o.append(Item(shape: .box, p: P3((hash(f + 1) - 0.5) * 0.82, y, (hash(f + 7) - 0.5) * 0.82), s: P3(0.0007, 0.018, 0.0007), tint: SIMD4(0.55, 0.65, 0.78, 1), ext: SIMD4(0, 0, 0.25, 0), shadow: false)) }
            for i in 0..<13 { let f = Float(i), p = P3((hash(f + 30) - 0.5) * 0.72 + 0.02 * sin(time * 0.3 + f), 0.53 + 0.04 * hash(f + 50), (hash(f + 40) - 0.5) * 0.72), d = simd_normalize(e - p), r = simd_normalize(simd_cross(abs(d.y) > 0.98 ? P3(0, 0, -1) : P3(0, 1, 0), d)); o.append(Item(shape: .puff, p: p, q: simd_quatf(simd_float3x3(r, simd_cross(d, r), d)), s: P3(0.34, 0.24, 0.3), tint: SIMD4(P3(0.34, 0.36, 0.40) + flash * 0.6, 0.85 * rain), ext: SIMD4(0, f, 0, 0), soft: true, shadow: false)) }
        }
        if let t = target { o.append(Item(shape: .holo, p: t + P3(0, 0.002, 0), s: P3(0.03, 1, 0.03), tint: SIMD4(1, 0.35, 0.2, 1), ext: SIMD4(1, 0, 0, 0), soft: true, shadow: false)) }
        return o + smoke.items(eye: e)
    }
    /// Para testes e fotos.
    func demo(_ p: P3) { spot = p; confirm(eye: P3(0, 0, 0)); born = 9 }
}
