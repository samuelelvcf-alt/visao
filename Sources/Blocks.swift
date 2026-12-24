import Foundation
import simd

/// Física de caixas: gravidade, atrito, pilhas que param em pé.
final class BoxWorld {
    struct Body {
        var p: P3, q: simd_quatf, h: P3, v = P3(0, 0, 0), w = P3(0, 0, 0), im: Float, ii: P3, tint = P3(1, 1, 1), seed: Float = 0, ball = false, sleep: Float = 0, asleep = false, held = false
        var r: simd_float3x3
        init(_ p: P3, _ q: simd_quatf, _ h: P3, density: Float = 600, ball: Bool = false) {
            self.p = p; self.q = q; self.h = h; self.ball = ball; r = simd_float3x3(q)
            let m = density * (ball ? 4.19 * h.x * h.x * h.x : 8 * h.x * h.y * h.z)
            im = 1 / m
            ii = ball ? P3(1, 1, 1) * (2.5 / (m * h.x * h.x)) : P3(3 / (m * (h.y * h.y + h.z * h.z)), 3 / (m * (h.x * h.x + h.z * h.z)), 3 / (m * (h.x * h.x + h.y * h.y)))
        }
        func inv(_ t: P3) -> P3 { let l = P3(simd_dot(r[0], t), simd_dot(r[1], t), simd_dot(r[2], t)) * ii; return r[0] * l.x + r[1] * l.y + r[2] * l.z }
    }
    private struct Contact { var a: Int, b: Int, n: P3, t1: P3, t2: P3, ra: P3, rb: P3, depth: Float, mn: Float, m1: Float, m2: Float, jn: Float = 0, j1: Float = 0, j2: Float = 0, key: Int, bounce: Float = 0, mu: Float }
    var bodies: [Body] = []
    var gravity: Float = 5
    private var cache: [Int: (Float, Float, Float)] = [:]
    /// Batida mais forte do último passo, para o som.
    private(set) var knock: Float = 0
    /// Peça invisível que empurra (a mão).
    var pusher: (p: P3, v: P3, r: Float)?

    func wake(near p: P3, _ r: Float) { for i in bodies.indices where simd_length(bodies[i].p - p) < r + bodies[i].h.max() { bodies[i].asleep = false; bodies[i].sleep = 0 } }

    func step(_ dt: Float) { knock = 0; let n = 3; for _ in 0..<n { sub(dt / Float(n)) } }

    private func sub(_ dt: Float) {
        for i in bodies.indices where !bodies[i].asleep && !bodies[i].held { bodies[i].v.y -= gravity * dt; bodies[i].v *= 1 - 0.05 * dt; bodies[i].w *= 1 - 0.6 * dt }
        var c: [Contact] = []
        c.reserveCapacity(bodies.count * 6)
        for i in bodies.indices where !bodies[i].asleep { ground(i, &c, dt) }
        let order = bodies.indices.sorted { bodies[$0].p.x < bodies[$1].p.x }
        let rad = bodies.map { $0.ball ? $0.h.x : simd_length($0.h) }, big = rad.max() ?? 0
        for a in 0..<order.count {
            let i = order[a]
            for b in (a + 1)..<max(a + 1, order.count) {
                let j = order[b]; if bodies[j].p.x - bodies[i].p.x > rad[i] + big { break }
                if bodies[i].asleep && bodies[j].asleep { continue }
                let d = bodies[j].p - bodies[i].p, r = rad[i] + rad[j]
                if simd_dot(d, d) < r * r { let k = c.count; pair(min(i, j), max(i, j), &c, dt); if c.count > k { touch(i, j) } }
            }
        }
        if let s = pusher { for i in bodies.indices where !bodies[i].held { push(i, s, dt) } }
        for k in c.indices { if let w = cache[c[k].key] { c[k].jn = w.0; c[k].j1 = w.1; c[k].j2 = w.2; apply(c[k], c[k].n * w.0 + c[k].t1 * w.1 + c[k].t2 * w.2) } }
        for _ in 0..<10 { for k in c.indices { solve(&c[k], dt) } }
        cache.removeAll(keepingCapacity: true)
        for x in c { cache[x.key] = (x.jn, x.j1, x.j2) }
        for i in bodies.indices where !bodies[i].asleep {
            if bodies[i].held { bodies[i].r = simd_float3x3(bodies[i].q); continue }
            bodies[i].p += bodies[i].v * dt; bodies[i].q = spin(bodies[i].q, bodies[i].w, dt); bodies[i].r = simd_float3x3(bodies[i].q)
            let e = simd_length_squared(bodies[i].v) + simd_length_squared(bodies[i].w) * 0.0006
            bodies[i].sleep = e < 0.00022 ? bodies[i].sleep + dt : 0
            if bodies[i].sleep > 0.7 { bodies[i].asleep = true; bodies[i].v = P3(0, 0, 0); bodies[i].w = P3(0, 0, 0) }
        }
        bodies.removeAll { simd_length($0.p) > 6 || $0.p.y < -3 }
    }
    private func touch(_ i: Int, _ j: Int) {
        func moving(_ b: Body) -> Bool { !b.asleep && (b.held || simd_length_squared(b.v) > 0.0025 || simd_length_squared(b.w) > 0.9) }
        if bodies[i].asleep, moving(bodies[j]) { bodies[i].asleep = false; bodies[i].sleep = 0 }
        if bodies[j].asleep, moving(bodies[i]) { bodies[j].asleep = false; bodies[j].sleep = 0 }
    }
    private func im(_ i: Int) -> Float { i < 0 || bodies[i].held || bodies[i].asleep ? 0 : bodies[i].im }
    private func iv(_ i: Int, _ t: P3) -> P3 { i < 0 || bodies[i].held || bodies[i].asleep ? P3(0, 0, 0) : bodies[i].inv(t) }
    private func make(_ a: Int, _ b: Int, _ p: P3, _ n: P3, _ depth: Float, _ feature: Int, _ c: inout [Contact]) {
        let ra = p - bodies[a].p, rb = b < 0 ? P3(0, 0, 0) : p - bodies[b].p
        let t1 = simd_normalize(simd_cross(abs(n.x) > 0.7 ? P3(0, 1, 0) : P3(1, 0, 0), n)), t2 = simd_cross(n, t1), m = im(a) + im(b)
        func k(_ d: P3) -> Float { let x = simd_cross(iv(a, simd_cross(ra, d)), ra), y = simd_cross(iv(b, simd_cross(rb, d)), rb); let s = m + simd_dot(x + y, d); return s > 0 ? 1 / s : 0 }
        let vn = simd_dot(velocity(b, rb) - velocity(a, ra), n)
        if vn < -0.25 { knock = max(knock, -vn) }
        c.append(Contact(a: a, b: b, n: n, t1: t1, t2: t2, ra: ra, rb: rb, depth: depth, mn: k(n), m1: k(t1), m2: k(t2), key: (a * 1024 + b + 1) * 64 + feature, bounce: vn < -0.7 ? -vn * (bodies[a].ball ? 0.45 : 0.12) : 0, mu: 0.55))
    }
    private func velocity(_ i: Int, _ r: P3) -> P3 { i < 0 ? P3(0, 0, 0) : bodies[i].v + simd_cross(bodies[i].w, r) }
    /// n aponta de a para b (chão = -1, com n para baixo).
    private func apply(_ c: Contact, _ j: P3) {
        if im(c.a) > 0 { bodies[c.a].v -= j * bodies[c.a].im; bodies[c.a].w -= bodies[c.a].inv(simd_cross(c.ra, j)) }
        if c.b >= 0, im(c.b) > 0 { bodies[c.b].v += j * bodies[c.b].im; bodies[c.b].w += bodies[c.b].inv(simd_cross(c.rb, j)) }
    }
    private func solve(_ c: inout Contact, _ dt: Float) {
        var v = velocity(c.b, c.rb) - velocity(c.a, c.ra)
        for (t, m, k) in [(c.t1, c.m1, 0), (c.t2, c.m2, 1)] {
            let o = k == 0 ? c.j1 : c.j2, l = c.mu * c.jn, n = max(-l, min(l, o - simd_dot(v, t) * m)); if k == 0 { c.j1 = n } else { c.j2 = n }; apply(c, t * (n - o))
        }
        v = velocity(c.b, c.rb) - velocity(c.a, c.ra)
        let push = c.depth > 0 ? min(0.5, 0.16 / dt * max(0, c.depth - 0.0004)) : c.depth / dt
        let o = c.jn, n = max(0, o + (-simd_dot(v, c.n) + max(push, c.bounce)) * c.mn)
        c.jn = n; apply(c, c.n * (n - o))
    }
    private func ground(_ i: Int, _ c: inout [Contact], _ dt: Float) {
        let b = bodies[i]
        if b.ball { if b.p.y < b.h.x + 0.004 { make(i, -1, P3(b.p.x, 0, b.p.z), P3(0, -1, 0), b.h.x - b.p.y, 0, &c) }; return }
        guard b.p.y < simd_length(b.h) + 0.004 else { return }
        for k in 0..<8 { let s = P3(k & 1 == 0 ? -1 : 1, k & 2 == 0 ? -1 : 1, k & 4 == 0 ? -1 : 1) * b.h, w = b.p + b.r * s; if w.y < 0.003 { make(i, -1, P3(w.x, 0, w.z), P3(0, -1, 0), -w.y, k, &c) } }
    }
    private func push(_ i: Int, _ s: (p: P3, v: P3, r: Float), _ dt: Float) {
        let b = bodies[i], d = s.p - b.p, l = P3(simd_dot(b.r[0], d), simd_dot(b.r[1], d), simd_dot(b.r[2], d)), q = simd_clamp(l, -b.h, b.h), e = l - q, n = simd_length(e)
        guard n < s.r else { return }
        bodies[i].asleep = false; bodies[i].sleep = 0
        let out = n > 1e-5 ? -(b.r * (e / n)) : simd_normalize(b.p - s.p + P3(0, 0.001, 0)), at = b.r * q, v = b.v + simd_cross(b.w, at), want = max(simd_dot(s.v, out), 0) + (s.r - n) * 6, k = want - simd_dot(v, out)
        guard k > 0 else { return }
        let x = simd_cross(b.inv(simd_cross(at, out)), at), j = min(k / (b.im + simd_dot(x, out)), 1.2 / b.im * dt * 60)
        bodies[i].v += out * j * b.im; bodies[i].w += b.inv(simd_cross(at, out * j))
    }
    private func pair(_ i: Int, _ j: Int, _ c: inout [Contact], _ dt: Float) {
        let a = bodies[i], b = bodies[j]
        if a.ball && b.ball { let d = b.p - a.p, l = max(1e-5, simd_length(d)), o = a.h.x + b.h.x - l; if o > -0.002 { make(i, j, a.p + d / l * a.h.x, d / l, o, 0, &c) }; return }
        if a.ball || b.ball {
            let s = a.ball ? a : b, x = a.ball ? b : a, d = s.p - x.p, l = P3(simd_dot(x.r[0], d), simd_dot(x.r[1], d), simd_dot(x.r[2], d)), q = simd_clamp(l, -x.h, x.h), e = l - q, n = simd_length(e)
            guard n > 1e-5, n < s.h.x + 0.002 else { return }
            let out = x.r * (e / n); make(i, j, x.p + x.r * q, a.ball ? -out : out, s.h.x - n, 0, &c); return
        }
        // eixos que separam duas caixas
        let d = b.p - a.p, m: Float = 0.003
        var best = -Float.greatestFiniteMagnitude, axis = P3(0, 1, 0), code = -1
        func test(_ n: P3, _ k: Int, _ bias: Float) -> Bool {
            let l = simd_length(n); if l < 1e-4 { return true }
            let u = n / l
            let A = P3(abs(simd_dot(a.r[0], u)), abs(simd_dot(a.r[1], u)), abs(simd_dot(a.r[2], u))), ra: Float = simd_dot(A, a.h)
            let B = P3(abs(simd_dot(b.r[0], u)), abs(simd_dot(b.r[1], u)), abs(simd_dot(b.r[2], u))), rb: Float = simd_dot(B, b.h)
            let t = simd_dot(d, u), g = abs(t) - ra - rb
            if g > m { return false }
            if g - bias > best { best = g - bias; axis = t < 0 ? -u : u; code = k }
            return true
        }
        for k in 0..<3 { if !test(a.r[k], k, 0) { return } }
        for k in 0..<3 { if !test(b.r[k], 3 + k, 0.0004) { return } }
        for x in 0..<3 { for y in 0..<3 { if !test(simd_cross(a.r[x], b.r[y]), 6 + x * 3 + y, 0.0016) { return } } }
        if code >= 6 {
            // aresta com aresta
            let x = (code - 6) / 3, y = (code - 6) % 3
            var pa = a.p, pb = b.p
            for k in 0..<3 where k != x { pa += a.r[k] * (simd_dot(a.r[k], axis) > 0 ? a.h[k] : -a.h[k]) }
            for k in 0..<3 where k != y { pb -= b.r[k] * (simd_dot(b.r[k], axis) > 0 ? b.h[k] : -b.h[k]) }
            let u = a.r[x], v = b.r[y], w = pb - pa, uv: Float = simd_dot(u, v), den: Float = 1 - uv * uv, wu: Float = simd_dot(w, u), wv: Float = simd_dot(w, v)
            let s: Float = den > 1e-4 ? (wu - wv * uv) / den : 0, t: Float = den > 1e-4 ? (wu * uv - wv) / den : 0, ca: P3 = pa + u * s, cb: P3 = pb + v * t
            make(i, j, (ca + cb) * 0.5, axis, -(best + 0.0016), 40, &c)
            return
        }
        // face com face: corta uma na outra
        let flip = code >= 3, R = flip ? b : a, I = flip ? a : b, n = flip ? -axis : axis, f = code % 3
        var g = 0; var low: Float = 2
        for k in 0..<3 { let t = simd_dot(I.r[k], n); if -abs(t) < low { low = -abs(t); g = k } }
        let sg: Float = simd_dot(I.r[g], n) > 0 ? -1 : 1, u = (g + 1) % 3, w = (g + 2) % 3, o = I.p + I.r[g] * (sg * I.h[g])
        let eu: P3 = I.r[u] * I.h[u], ew: P3 = I.r[w] * I.h[w], e1: P3 = eu + ew, e2: P3 = ew - eu
        var poly: [P3] = [o + e1, o + e2, o - e1, o - e2]
        for k in 1...2 { let e = (f + k) % 3; for s in [Float(1), -1] {
            let pn = R.r[e] * s, off = simd_dot(R.p, pn) + R.h[e]; var out: [P3] = []
            for q in poly.indices { let A = poly[q], B = poly[(q + 1) % poly.count], da = simd_dot(A, pn) - off, db = simd_dot(B, pn) - off; if da <= 0 { out.append(A) }; if da * db < 0 { out.append(A + (B - A) * (da / (da - db))) } }
            poly = out; if poly.isEmpty { return }
        } }
        let top = simd_dot(R.p, n) + R.h[f]
        var hit = poly.map { ($0, top - simd_dot($0, n)) }.filter { $0.1 > -m }
        if hit.count > 4 { // guarda os 4 mais afastados
            var keep = [hit.max { $0.1 < $1.1 }!]
            while keep.count < 4 {
                var x = hit[0], far: Float = -1
                for h in hit { var m = Float.greatestFiniteMagnitude; for k in keep { m = min(m, simd_length(k.0 - h.0)) }; if m > far { far = m; x = h } }
                keep.append(x)
            }
            hit = keep
        }
        var mid = P3(0, 0, 0); for h in hit { mid += h.0 }; if !hit.isEmpty { mid /= Float(hit.count) }
        var used = 0
        for (p, dep) in hit {
            // nome do canto pelo lado em que está, para lembrar da força entre quadros
            var name = (simd_dot(I.r[u], p - mid) > 0 ? 1 : 0) + (simd_dot(I.r[w], p - mid) > 0 ? 2 : 0)
            while used & (1 << name) != 0 { name = (name + 1) % 4 }
            used |= 1 << name; if flip { name += 4 }
            make(i, j, p + n * (dep * 0.5), axis, dep, name, &c)
        }
    }
}

/// Blocos de madeira e dominós pela casa.
final class BlockGame: SceneArena, Placeable, Buttoned {
    let id: Float = 33
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    private(set) var root = Root(p: P3(0, -0.5, -0.8), yaw: 0, k: 1)
    private(set) var needsSpot = true
    var spot: P3?
    let world = BoxWorld()
    private var hands = HandPair(), smoke = Smoke(), quiet: Float = 0
    enum Piece: Int, CaseIterable { case cube, plank, column, domino, ball }
    private(set) var piece = Piece.cube
    private(set) var held: Int?
    private var line: [P3] = [], text = "", textTime: Float = 0, fuse: Float = 0, bombAt = P3(0, 0, 0), color = 0
    static let paints: [P3] = [P3(0.86, 0.62, 0.36), P3(0.86, 0.20, 0.14), P3(0.12, 0.46, 0.82), P3(0.96, 0.74, 0.12), P3(0.22, 0.62, 0.30), P3(0.93, 0.90, 0.84)]
    static let limit = 110

    private func size(_ p: Piece) -> P3 { switch p { case .cube: return P3(0.0275, 0.0275, 0.0275); case .plank: return P3(0.075, 0.0075, 0.0275); case .column: return P3(0.0135, 0.0525, 0.0135); case .domino: return P3(0.0170, 0.0340, 0.0055); case .ball: return P3(0.026, 0.026, 0.026) } }
    var buttons: [ArenaButton] {
        let names = ["Cubo", "Tábua", "Coluna", "Dominó", "Bola"], icons = ["cube.fill", "rectangle.fill", "rectangle.portrait.fill", "rectangle.split.1x2.fill", "circle.fill"]
        return [ArenaButton(symbol: "square.stack.3d.up.fill", title: { [weak self] in "Peça: " + names[self?.piece.rawValue ?? 0] }) { [weak self] in if let g = self { g.piece = Piece(rawValue: (g.piece.rawValue + 1) % 5)!; g.say(g.piece == .domino ? "Pinça e arraste: faz a fila de dominós" : "Pinça: nasce \(names[g.piece.rawValue].lowercased())") } },
                ArenaButton(symbol: "building.columns.fill", title: { "Torre pronta" }) { [weak self] in self?.tower() },
                ArenaButton(symbol: icons[3], title: { "Dominó pronto" }) { [weak self] in self?.spiral() },
                ArenaButton(symbol: "burst.fill", title: { "Explodir" }) { [weak self] in self?.bomb() },
                ArenaButton(symbol: "arrow.uturn.backward", title: { "Desfazer" }) { [weak self] in if let g = self, !g.world.bodies.isEmpty { g.held = nil; g.world.bodies.removeLast(); g.world.wake(near: P3(0, 0, 0), 9) } },
                ArenaButton(symbol: "trash", title: { "Apagar tudo" }) { [weak self] in self?.held = nil; self?.world.bodies = [] },
                ArenaButton(symbol: "table.furniture.fill", title: { "Outro lugar" }) { [weak self] in self?.needsSpot = true }]
    }
    var panelRows: Int { 2 }
    private func say(_ s: String, _ t: Float = 3) { text = s; textTime = t }
    func confirm(eye: P3) { guard needsSpot, let s = spot else { return }; let f = s - eye; root.p = s; root.yaw = atan2(-f.x, -f.z); needsSpot = false; say("Pinça: nasce uma peça. Dedo: empurra", 6); events.append("portal") }
    @discardableResult private func spawn(_ k: Piece, _ p: P3, _ q: simd_quatf = turnY(0), _ c: P3? = nil) -> Int {
        while world.bodies.count >= Self.limit { world.bodies.removeFirst(); if let h = held { held = h > 0 ? h - 1 : nil } }
        var b = BoxWorld.Body(p, q, size(k), density: k == .ball ? 1800 : 600, ball: k == .ball); color += 1
        b.tint = c ?? (k == .ball ? P3(0.80, 0.82, 0.86) : Self.paints[k == .domino ? 1 + color / 1 % 4 : color % Self.paints.count]); b.seed = hash(Float(color)) * 9
        world.bodies.append(b); return world.bodies.count - 1
    }
    func tower() {
        held = nil; world.bodies = []
        let c = size(.column), p = size(.plank)
        for f in 0..<6 {
            let y = Float(f) * (c.y + p.y) * 2, q = turnY(f % 2 == 0 ? 0 : .pi / 2)
            for x in [Float(-1), 1] { for z in [Float(-1), 1] { spawn(.column, P3(x * 0.052, y + c.y, z * 0.052 - 0.05), turnY(0), Self.paints[f % 2 == 0 ? 0 : 5]) } }
            for z in [Float(-1), 1] { spawn(.plank, P3(0, y + c.y * 2 + p.y, -0.05) + q.act(P3(0, 0, z * 0.042)), q, Self.paints[1 + f % 4]) }
        }
        say("Derrube com o dedo, a bola ou Explodir"); events.append("mesa")
    }
    func spiral() {
        held = nil; world.bodies = []
        var a: Float = 0; for i in 0..<84 { let r = 0.075 + a * 0.0165; let p = P3(cos(a) * r, size(.domino).y, sin(a) * r), n = a + 0.0275 / r, r2 = 0.075 + n * 0.0165, d = P3(cos(n) * r2, p.y, sin(n) * r2) - p; spawn(.domino, p, turnY(atan2(-d.x, -d.z)), Self.paints[1 + i / 6 % 4]); a = n }
        say("Empurre o primeiro dominó com o dedo", 5); events.append("mesa")
    }
    func bomb() { guard fuse <= 0 else { return }; let b = world.bodies; bombAt = b.isEmpty ? P3(0, 0.02, 0) : b.map(\.p).reduce(P3(0, 0, 0), +) / Float(b.count); bombAt.y = 0.03; fuse = 1.6; say("Cuidado…") }

    func update(dt: Float, eye: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt; quiet -= dt; hands.update(g, eye: eye, dt: dt); smoke.update(dt)
        if textTime < 0 { text = "" }
        if needsSpot { text = spot == nil ? "Aponte o celular para uma mesa ou para o chão" : "Clique aí: pinça, dedo ou toque na tela"; textTime = 0.2; if hands.h.contains(where: { $0.began || $0.poked }) { confirm(eye: eye) }; return }
        let e = root.into(eye)
        if fuse > 0 {
            fuse -= dt; if Int(fuse * 6) != Int((fuse + dt) * 6) { events.append("clique") }
            if fuse <= 0 { for i in world.bodies.indices { let d = world.bodies[i].p - bombAt + P3(0, 0.05, 0), l = max(0.04, simd_length(d)); world.bodies[i].asleep = false; world.bodies[i].sleep = 0; world.bodies[i].v += d / l * min(4.5, 0.22 / l); world.bodies[i].w += rnd3(14) }; smoke.burst(bombAt, 12, speed: 0.7, size: 0.13, life: 0.7, heat: 1, tint: P3(0.14, 0.12, 0.1), alpha: 0.95); smoke.burst(bombAt, 9, speed: 0.4, size: 0.16, life: 2.2); events += ["explode"] }
        }
        world.pusher = nil
        for h in hands.h where h.on || h.ended {
            let pinch = root.into(h.pinch), top = h.pinch - eye
            _ = top
            if h.began, held == nil {
                // pega a peça que está na mira, ou cria uma
                let near = world.bodies.indices.map { i -> (Int, Float) in let a = aside(world.bodies[i].p, eye: e, hand: pinch), r = min(0.035, simd_length(world.bodies[i].h)); return (i, a.off < r + 0.008 && abs(a.along) < 0.09 ? a.off + abs(a.along) * 0.2 : 9) }.min { $0.1 < $1.1 }
                if let n = near, n.1 < 8 { held = n.0; world.wake(near: world.bodies[n.0].p, 0.1) }
                else if piece == .domino { line = [P3(pinch.x, 0, pinch.z)]; drop(line[0], to: nil) }
                else { let f = P3(pinch.x - e.x, 0, pinch.z - e.z); held = spawn(piece, pinch, turnY(simd_length(f) > 0.01 ? atan2(-f.x, -f.z) : 0)) }
                events.append("toque")
            }
            if let i = held, i < world.bodies.count, h.pinching {
                world.bodies[i].held = true; world.bodies[i].asleep = false
                var t = pinch; t.y = max(world.bodies[i].h.y + 0.001, t.y)
                let v = (t - world.bodies[i].p) * 14, l = simd_length(v); world.bodies[i].v = l > 1.6 ? v * 1.6 / l : v
                world.bodies[i].p += world.bodies[i].v * dt
                // deixa a peça reta e alinhada
                let f = world.bodies[i].q.act(P3(0, 0, -1)), y = (atan2(-f.x, -f.z) / (.pi / 12)).rounded() * (.pi / 12)
                if !world.bodies[i].ball { world.bodies[i].q = simd_slerp(world.bodies[i].q, turnY(y), min(1, dt * 9)) }; world.bodies[i].w = P3(0, 0, 0)
            }
            if h.ended, let i = held { if i < world.bodies.count { world.bodies[i].held = false; let v = root.dir(h.pinchV); world.bodies[i].v = simd_length(v) > (world.bodies[i].ball ? 0.25 : 0.7) ? v * (world.bodies[i].ball ? 1.5 : 1) : P3(0, 0, 0) }; held = nil }
            if h.pinching, let l = line.last { let p = P3(pinch.x, 0, pinch.z), d = simd_length(p - l); if d > 0.027 { let u = (p - l) / d, n = l + u * 0.027; drop(n, to: u); line.append(n) } }
            if h.ended { line = [] }
            if h.pointing, !h.pinching { world.pusher = (root.into(h.tip), simd_clamp(root.dir(h.tipV), P3(repeating: -2), P3(repeating: 2)), 0.016) }
        }
        if held == nil { for i in world.bodies.indices where world.bodies[i].held { world.bodies[i].held = false } }
        world.step(min(dt, 1 / 30))
        if world.knock > 0.35, quiet <= 0 { events.append(world.knock > 1.2 ? "quebra" : "madeira"); quiet = 0.07 }
    }
    private func drop(_ p: P3, to u: P3?) {
        let y = size(.domino).y
        if let u { if line.count == 1, let i = world.bodies.indices.last { world.bodies[i].q = turnY(atan2(-u.x, -u.z)); world.bodies[i].asleep = false }; spawn(.domino, p + P3(0, y, 0), turnY(atan2(-u.x, -u.z))) } else { spawn(.domino, p + P3(0, y, 0)) }
        events.append("clique")
    }
    var score: (left: String, right: String, message: String) {
        if needsSpot { return ("", "", text) }
        var top: Float = 0; for b in world.bodies where !b.held { top = max(top, b.p.y + b.h.y) }
        return ("Peças \(world.bodies.count)", top > 0 ? "Altura \(Int(top * 100)) cm" : "", text)
    }
    var look: SceneLook { var l = SceneLook(); l.center = root.p + P3(0, 0.15, 0); l.radius = 0.75; l.shadow = 0.6; return l }
    func items(eye: P3) -> [Item] {
        if needsSpot { guard let s = spot else { return [] }; return [Item(shape: .holo, p: root.into(s) + P3(0, 0.004, 0), s: P3(0.3, 1, 0.3), tint: SIMD4(1, 0.7, 0.25, 0.9), ext: SIMD4(1, 0, 0, 0), soft: true, shadow: false)] }
        var o = [Item(shape: .disc, p: P3(0, 0.0008, 0), s: P3(1.1, 1, 1.1), tint: SIMD4(0, 0, 0, 1), soft: true, shadow: false)]
        for b in world.bodies { o.append(Item(shape: b.ball ? .ball : .wood, p: b.p, q: b.q, s: b.h * 2, tint: SIMD4(b.ball ? b.tint * 0.5 : b.tint, 1), ext: b.ball ? SIMD4(0, 0, 0, 0) : SIMD4(b.h * 2, b.seed))) }
        if fuse > 0 { o.append(Item(shape: .glow, p: bombAt + P3(0, 0.02, 0), s: P3(1, 1, 1) * (0.05 + 0.012 * sin(time * 30)), tint: SIMD4(1, 0.15, 0.05, 1), ext: SIMD4(0, 0, 1, 0), shadow: false)) }
        return o + smoke.items(eye: root.into(eye))
    }
    func demo(_ p: P3) { spot = p; confirm(eye: P3(0, 0, 0)) }
}
