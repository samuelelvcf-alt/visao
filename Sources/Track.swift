import Foundation
import simd

/// Trilho que a pessoa desenha no ar com a pinça. Fica guardado enquanto o app estiver aberto.
final class TrackLine {
    static let shared = TrackLine()
    static let step: Float = 0.02
    var frame: LocalFrame?
    private(set) var points: [P3] = []
    private(set) var ups: [P3] = []
    private(set) var closed = false
    private(set) var version = 0
    private var marks: [Int] = []
    private var raw: [P3] = []
    var length: Float { Float(max(0, points.count - 1)) * Self.step }
    var end: P3? { points.last }

    func begin(at p: P3) {
        guard !closed else { return }
        marks.append(points.count)
        raw = []
        if let e = points.last, points.count > 3 { // liga no que já existe, sem quina
            let d = simd_length(p - e)
            if d > 0.05 { bridge(e, heading(points.count - 1), p, simd_normalize(p - e)) }
        }
        extend(to: p)
    }
    /// Puxa o trilho até a mão, alisando o tremor.
    func extend(to p: P3) {
        guard !closed, points.count < 4000 else { return }
        raw.append(p); if raw.count > 7 { raw.removeFirst() }
        let g = raw.reduce(P3(0, 0, 0), +) / Float(raw.count)
        guard let e = points.last else { points = [g]; ups = [P3(0, 1, 0)]; version += 1; return }
        var d = simd_length(g - e), at = e
        guard d >= Self.step else { return }
        while d >= Self.step { at += (g - at) * (Self.step / d); add(at); d -= Self.step }
        relax(18, 3)
        snap()
    }
    /// Alisa a ponta: quina de mão vira curva de trilho.
    private func relax(_ k: Int, _ times: Int) {
        let n = points.count, a = max(1, n - k); guard n - a > 2 else { return }
        for _ in 0..<times { let c = points; for i in a..<(n - 1) { let m: P3 = (c[i - 1] + c[i + 1]) * 0.5; points[i] = c[i] + (m - c[i]) * 0.5 } }
        for i in a..<n { ups[i] = lift(ups[i - 1], i) }
    }
    func finish() { raw = []; relax(22, 8); snap() }
    private func heading(_ i: Int) -> P3 { let a = points[max(0, i - 3)], b = points[min(points.count - 1, max(1, i))]; let d = b - a; return simd_length(d) > 1e-5 ? simd_normalize(d) : P3(0, 0, -1) }
    private func add(_ p: P3) {
        points.append(p); version += 1
        ups.append(lift(ups.last ?? P3(0, 1, 0), points.count - 1))
    }
    private func lift(_ last: P3, _ i: Int) -> P3 {
        let f = heading(i)
        var u = last
        u = simd_normalize(u - f * simd_dot(u, f))
        // volta a ficar em pé aos poucos, menos de cabeça para baixo ou subindo parede
        let w = P3(0, 1, 0) - f * f.y, l = simd_length(w)
        if l > 0.45, simd_dot(u, w) > 0 { u = simd_normalize(u + w / l * 0.14) }
        return u
    }
    private func bridge(_ a: P3, _ ta: P3, _ b: P3, _ tb: P3) {
        let L = simd_length(b - a) * 1.1, n = max(6, Int(L / 0.008)); var acc: Float = 0, last = a
        for i in 1...n {
            let t = Float(i) / Float(n), t2 = t * t, t3 = t2 * t
            let h0: Float = 2 * t3 - 3 * t2 + 1, h1: Float = t3 - 2 * t2 + t, h2: Float = 3 * t2 - 2 * t3, h3: Float = t3 - t2
            var p: P3 = a * h0 + b * h2; p += ta * (h1 * L); p += tb * (h3 * L)
            var d = simd_length(p - last)
            while acc + d >= Self.step { let k = (Self.step - acc) / d; last += (p - last) * k; add(last); acc = 0; d = simd_length(p - last); if d < 1e-6 { break } }
            acc += d; last = p
        }
    }
    /// Chegou perto do começo: fecha o circuito.
    private func snap() {
        guard !closed, length > 0.9, let e = points.last, simd_length(e - points[0]) < 0.11 else { return }
        let t0 = simd_normalize(points[4] - points[0])
        bridge(e, heading(points.count - 1), points[0], t0)
        closed = true
        // o giro do fim encontra o do começo
        let n = min(60, points.count / 3)
        for i in 0..<n { let k = Float(i + 1) / Float(n), j = points.count - n + i; ups[j] = simd_normalize(ups[j] + (ups[0] - ups[j]) * smooth(k) + P3(0, 1e-4, 0)) }
        version += 1
    }
    /// Põe um looping na ponta.
    func loop() {
        guard !closed, points.count > 8 else { return }
        marks.append(points.count)
        let e = points[points.count - 1]; var f = heading(points.count - 1); f.y *= 0.2; f = simd_normalize(f)
        let s = simd_normalize(simd_cross(f, P3(0, 1, 0))), R: Float = 0.16, n = Int(2 * .pi * R / Self.step)
        for i in 1...n { let t = Float(i) / Float(n) * 2 * .pi; var p: P3 = e + f * (sin(t) * R) + s * (0.075 * Float(i) / Float(n)); p.y += R * (1 - cos(t)); add(p) }
        for _ in 0..<5 { add(points[points.count - 1] + f * Self.step) }
    }
    func undo() {
        guard let m = marks.popLast() else { return }
        closed = false; points = Array(points.prefix(m)); ups = Array(ups.prefix(m)); version += 1
    }
    func clear() { points = []; ups = []; marks = []; closed = false; version += 1 }

    func sample(_ s: Float) -> (p: P3, f: P3, u: P3) {
        let n = points.count, x = max(0, min(Float(n) - 1.001, s / Self.step)), i = Int(x), k = x - Float(i)
        let a = points[max(0, i - 1)], b = points[i], c = points[min(n - 1, i + 1)], d = points[min(n - 1, i + 2)]
        let f0 = c - a, f1 = d - b, f = f0 + (f1 - f0) * k
        return (b + (c - b) * k, simd_length(f) > 1e-6 ? simd_normalize(f) : P3(0, 0, -1), simd_normalize(ups[i] + (ups[min(n - 1, i + 1)] - ups[i]) * k))
    }

    static let gauge: Float = 0.022
    /// Trilhos, dormentes e pés até o chão.
    func mesh(floor: Float, color: P3) -> [SceneVertex] {
        var b = Build()
        let n = points.count
        guard n > 2 else { return [] }
        var L: [[P3]] = [[], [], []]
        for i in 0..<n {
            let f = heading2(i), u = ups[i], r = simd_normalize(simd_cross(f, u)), v = simd_cross(r, f)
            for (k, x) in [-Self.gauge, Self.gauge, 0].enumerated() {
                let w: Float = k == 2 ? 0.0055 : 0.0032, c = points[i] + r * x - v * (k == 2 ? 0.013 : 0)
                L[k] += [c + r * w, c - v * w, c - r * w, c + v * w]
            }
        }
        for k in 0..<3 {
            if k == 2 { b.paint(0.20, 0.21, 0.25, 0.4) } else { b.paint(color.x, color.y, color.z, 0.9) }
            b.grid((0..<n).map { Array(L[k][($0 * 4)..<($0 * 4 + 4)]) }, closed: true)
        }
        for i in stride(from: 0, to: n, by: 2) {
            let f = heading2(i), r = simd_normalize(simd_cross(f, ups[i])), v = simd_cross(r, f), c = points[i] - v * 0.004
            b.paint(0.30, 0.31, 0.36, 0.3)
            let a = r * (Self.gauge + 0.001), d = f * 0.003, h = v * 0.0022
            b.quad(c - a - d + h, c + a - d + h, c + a + d + h, c - a + d + h); b.quad(c - a - d - h, c - a + d - h, c + a + d - h, c + a - d - h)
            b.quad(c - a + d - h, c - a + d + h, c + a + d + h, c + a + d - h); b.quad(c + a - d - h, c + a - d + h, c - a - d + h, c - a - d - h)
        }
        b.paint(0.78, 0.79, 0.83, 0.6)
        for i in stride(from: 8, to: n, by: 26) where ups[i].y > 0.75 {
            let t = points[i] - ups[i] * 0.017, h = t.y + floor
            guard h > 0.03 else { continue }
            b.pipe(P3(t.x, -floor, t.z), t, 0.0045, 0.0045, 6, caps: false); b.pipe(P3(t.x, -floor, t.z), P3(t.x, -floor + 0.006, t.z), 0.022, 0.018, 10)
        }
        return b.v
    }
    private func heading2(_ i: Int) -> P3 { let d = points[min(points.count - 1, i + 1)] - points[max(0, i - 1)]; return simd_length(d) > 1e-6 ? simd_normalize(d) : P3(0, 0, -1) }
}

/// Monte a sua montanha-russa pela casa e solte o carrinho.
final class TrackGame: SceneArena, Buttoned {
    let id: Float = 31
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    private var hands = HandPair(), line = TrackLine.shared
    private(set) var drawing = false
    private(set) var running = false
    private(set) var s: Float = 0, speed: Float = 0
    private var wagons = 2, paint = 0, clack: Float = 0, laps = 0, best: Float = 0
    private var crash: [Chunk] = [], again: Float = 0, sparks = Smoke()
    private var text = "", textTime: Float = 0, highest: Float = 0
    static let colors: [P3] = [P3(0.90, 0.08, 0.07), P3(0.10, 0.45, 0.95), P3(1.0, 0.72, 0.05), P3(0.15, 0.75, 0.35), P3(0.75, 0.20, 0.90)]
    static let gap: Float = 0.105, cart: Float = 0.088

    var buttons: [ArenaButton] {
        [ArenaButton(symbol: running ? "stop.fill" : "play.fill", title: { [weak self] in self?.running == true ? "PARAR" : "START" }, big: true) { [weak self] in self?.start() },
         ArenaButton(symbol: "arrow.uturn.backward", title: { "Desfazer" }) { [weak self] in self?.stop(); TrackLine.shared.undo() },
         ArenaButton(symbol: "arrow.triangle.2.circlepath", title: { "Looping" }) { [weak self] in self?.addLoop() },
         ArenaButton(symbol: "tram.fill", title: { [weak self] in "Vagões: \(self?.wagons ?? 1)" }) { [weak self] in if let g = self { g.wagons = g.wagons % 4 + 1 } },
         ArenaButton(symbol: "paintpalette.fill", title: { "Cor" }) { [weak self] in if let g = self { g.paint = (g.paint + 1) % Self.colors.count } },
         ArenaButton(symbol: "trash", title: { "Apagar tudo" }) { [weak self] in self?.stop(); TrackLine.shared.clear() }]
    }
    var panelRows: Int { 2 }
    private func say(_ t: String, _ k: Float = 2.5) { text = t; textTime = k }
    private func addLoop() { stop(); if line.closed { say("O circuito já fechou. Desfaça o último pedaço") } else if line.points.count < 9 { say("Desenhe um pedaço de trilho antes") } else { line.loop(); events.append("portal") } }
    func stop() { running = false; speed = 0; crash = [] }
    func start() {
        if running { stop(); return }
        guard line.length > 0.35 else { say("Desenhe o trilho primeiro: pinça e mova a mão", 4); events.append("dor"); return }
        highest = line.points.map(\.y).max() ?? 0
        running = true; crash = []; s = Float(wagons - 1) * Self.gap * (line.closed ? 0 : 1) + 0.02; speed = 0.25; laps = 0; best = 0; say("Lá vai!"); events += ["sino"]
    }
    func update(dt: Float, eye: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt; hands.update(g, eye: eye, dt: dt); sparks.update(dt)
        let was = line.closed
        if let k = hands.h.firstIndex(where: { $0.pinching || $0.ended }) {
            let h = hands.h[k]
            if h.began { stop(); if line.closed { say("Circuito fechado! Aperte START, ou desfaça para mudar") } else { line.begin(at: h.pinch); drawing = true; events.append("toque") } }
            else if h.ended { line.finish(); drawing = false } else if drawing { let n = line.points.count; line.extend(to: h.pinch); clack += Float(line.points.count - n) * TrackLine.step; if clack > 0.10 { clack = 0; events.append("trilho") } }
        } else if drawing { line.finish(); drawing = false }
        if line.closed, !was { drawing = false; say("Circuito fechado! Aperte START", 5); events += ["ponto"] }
        if textTime < 0 { text = drawing ? "Trilho: \(cm(line.length))" : (running ? "" : (line.points.isEmpty ? "Pinça e mova a mão: o trilho sai dela" : "Pinça na ponta para continuar")) }
        ride(dt)
    }
    private func cm(_ m: Float) -> String { m < 1 ? "\(Int(m * 100)) cm" : String(format: "%.1f m", m).replacingOccurrences(of: ".", with: ",") }
    private func ride(_ dt: Float) {
        for i in crash.indices {
            crash[i].v.y -= 3.2 * dt; crash[i].p += crash[i].v * dt; crash[i].q = spin(crash[i].q, crash[i].w, dt)
            if crash[i].p.y < -floor + 0.018 { crash[i].p.y = -floor + 0.018; let v = crash[i].v; if abs(v.y) > 0.4 { events.append("quebra") }; crash[i].v = P3(v.x * 0.6, abs(v.y) > 0.15 ? -v.y * 0.35 : 0, v.z * 0.6); crash[i].w *= 0.5 }
        }
        if again > 0 { again -= dt; if again <= 0, running { crash = []; s = Float(wagons - 1) * Self.gap + 0.02; speed = 0.25 } }
        guard running, crash.isEmpty, line.points.count > 4 else { return }
        // a altura vira velocidade; a corrente puxa nas subidas
        let y = line.sample(s).p.y, goal = sqrt(max(0.10, 2 * 1.5 * (highest + 0.05 - y)))
        speed += (min(2.6, goal) - speed) * min(1, dt * (goal > speed ? 2.4 : 1.6)); best = max(best, speed)
        s += speed * dt; clack -= speed * dt
        if clack <= 0 { clack = max(0.045, speed * 0.075); events.append("trilho") }
        if speed > 1.5, uni(0, 1) < dt * 14 { let q = line.sample(s); sparks.add(q.p, -q.f * 0.4 + rnd3(0.12), size: 0.012, grow: 0.01, life: 0.25, heat: 1, tint: P3(0.3, 0.2, 0.1), alpha: 0.9) }
        if s >= line.length {
            if line.closed { s -= line.length; laps += 1; say("Volta \(laps)"); if laps % 5 == 0 { events.append("sino") } } else {
                // acabou o trilho: o carrinho voa
                for i in 0..<wagons { let q = line.sample(line.length - 0.01 - Float(i) * Self.gap), c = turn(q); crash.append(Chunk(p: q.p + q.u * 0.004, v: q.f * speed * (1 - Float(i) * 0.06) + rnd3(0.05), q: c, w: rnd3(3) + simd_cross(P3(0, 1, 0), q.f) * 3, s: P3(1, 1, 1) * Self.cart, tint: P3(1, 1, 1), life: 9)) }
                say("Voou! Leve a ponta até o começo para fechar o circuito", 4); events += ["sopro"]; again = 3.2
            }
        }
    }
    private func turn(_ q: (p: P3, f: P3, u: P3)) -> simd_quatf { let r = simd_normalize(simd_cross(q.f, q.u)), v = simd_cross(r, q.f); return simd_quatf(simd_float3x3(r, v, -q.f)).normalized }
    var score: (left: String, right: String, message: String) { (running ? "\(Int(speed * 3.6 * 20)) km/h" : cm(line.length), running ? (line.closed ? "Voltas \(laps)" : "") : (line.closed ? "Circuito" : ""), text) }
    var solids: [Solid] {
        let c = Self.colors[paint], f = floor
        return line.points.count > 2 ? [Solid(key: "trilho", version: (drawing ? line.version / 4 * 4 : line.version) * 100 + paint * 10 + Int((f * 20).rounded()) * 100_000_000, vertices: { TrackLine.shared.mesh(floor: f, color: c) })] : []
    }
    var look: SceneLook {
        var l = SceneLook(); var a = P3(repeating: -0.5), b = P3(repeating: 0.5)
        if let p = line.points.first { a = p; b = p; for p in line.points { a = simd_min(a, p); b = simd_max(b, p) } }
        a.y = -floor; l.center = (a + b) / 2; l.radius = max(0.6, min(3, simd_length(b - a) * 0.55)); l.shadow = 0.5
        return l
    }
    func items(eye: P3) -> [Item] {
        var o: [Item] = []
        if !line.points.isEmpty { o.append(Item(shape: .disc, p: P3(look.center.x, -floor + 0.001, look.center.z), s: P3(1, 1, 1) * look.radius * 1.3, tint: SIMD4(0, 0, 0, 0.8), soft: true, shadow: false)) }
        let tints: [SIMD4<Float>] = [SIMD4(0.95, 0.75, 0.05, 1), SIMD4(0.85, 0.08, 0.08, 1), SIMD4(0.06, 0.35, 0.85, 1), SIMD4(0.08, 0.6, 0.3, 1)]
        for (i, c) in crash.enumerated() { o.append(Item(shape: .cart, p: c.p, q: c.q, s: c.s, tint: tints[i % 4])) }
        if crash.isEmpty, line.points.count > 6 {
            for i in 0..<wagons {
                var k = (running ? s : Float(wagons - 1) * Self.gap + 0.05) - Float(i) * Self.gap
                if k < 0 { if line.closed { k += line.length } else { k = 0 } }
                let q = line.sample(k); o.append(Item(shape: .cart, p: q.p + q.u * 0.002, q: turn(q), s: P3(1, 1, 1) * Self.cart, tint: tints[i % 4]))
            }
        }
        // a ponta brilha: dali o trilho continua
        if !line.closed, !running {
            if let e = line.end { o.append(Item(shape: .glow, p: e, s: P3(1, 1, 1) * (0.016 + 0.004 * sin(time * 5)), tint: SIMD4(0.15, 0.9, 1, 1), ext: SIMD4(0, 0, 1.5, 0), shadow: false)); if let a = line.points.first, line.length > 0.9 { o.append(Item(shape: .glow, p: a, s: P3(1, 1, 1) * (0.022 + 0.006 * sin(time * 5)), tint: SIMD4(0.2, 1, 0.3, 1), ext: SIMD4(0, 0, 1.5, 0), shadow: false)) } }
            if let h = hands.h.first(where: { $0.on && !$0.pinching && !$0.open }) { o.append(Item(shape: .glow, p: h.tip, s: P3(1, 1, 1) * 0.010, tint: SIMD4(1, 1, 1, 1), ext: SIMD4(0, 0, 0.5, 0), shadow: false)) }
        }
        return o + sparks.items(eye: eye)
    }
}
