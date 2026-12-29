import Foundation
import simd

/// Controle Remoto: um carrinho ou um helicóptero de brinquedo no chão de verdade, pela alavanca.
final class RemoteGame: SceneArena, Buttoned, PadArena {
    let id: Float = 46
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = [], buzz: [(Int, Float)] = [], pad = PadState()
    var wallRay: ((P3, P3) -> (p: P3, n: P3)?)?
    var usesStick: Bool { true }
    private(set) var time: Float = 0
    /// Altura acima do chão em y.
    private(set) var p = P3(0, 0, -1.3), yaw: Float = 0, speed: Float = 0, up: Float = 0, fly = false
    private var roll: Float = 0, pitch: Float = 0, wheel: Float = 0, was = false, smoke = Smoke(), feel: Float = 0, blades: Float = 0
    struct Gem { var p: P3, got: Float = 0 }
    struct Cone { var p: P3, v = P3(0, 0, 0), q = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), w = P3(0, 0, 0), down = false }
    private(set) var gems: [Gem] = [], cones: [Cone] = []
    private(set) var lap: Float = 0, running = false
    private var best = [UserDefaults.standard.float(forKey: "remoto.carro"), UserDefaults.standard.float(forKey: "remoto.heli")], text = "Alavanca dirige. Gatilho pula", textTime: Float = 7, marks: [(P3, Float)] = []
    static let ramp = (p: P3(0.55, 0, -1.75), yaw: Float(0.5), long: Float(0.42), wide: Float(0.34), high: Float(0.13)), size: Float = 0.30
    init() { lay() }
    private func say(_ s: String, _ t: Float = 1.6) { text = s; textTime = t }
    var buttons: [ArenaButton] {
        [ArenaButton(symbol: "arrow.triangle.2.circlepath", title: { [weak self] in self?.fly == true ? "Usar o carrinho" : "Usar o helicóptero" }) { [weak self] in self?.change() },
         ArenaButton(symbol: "scope", title: { "Trazer para cá" }) { [weak self] in if let g = self { g.p = P3(0, g.fly ? 0.5 : 0, -1.1); g.speed = 0; g.yaw = 0 } },
         ArenaButton(symbol: "flag.checkered", title: { "Nova corrida" }) { [weak self] in self?.lay() }]
    }
    func change() { fly.toggle(); speed = 0; up = 0; p = P3(0, fly ? 0.5 : 0, -1.3); lay(); say(fly ? "Alavanca voa. Gatilho direito sobe, esquerdo desce" : "Alavanca dirige. Gatilho pula", 5) }
    func lay() {
        gems = []; running = false; lap = 0
        for i in 0..<9 { let a = Float(i) / 9 * 2 * .pi + 0.3, r = uni(0.45, 0.95); gems.append(Gem(p: P3(sin(a) * r * 1.15, fly ? uni(0.25, 1.1) : 0.10, -1.65 + cos(a) * r * 0.85))) }
        // uma em cima do pulo da rampa
        if !fly { let d = P3(-sin(Self.ramp.yaw), 0, -cos(Self.ramp.yaw)); gems[0].p = Self.ramp.p + d * 0.62 + P3(0, 0.30, 0) }
        cones = (0..<6).map { i in Cone(p: P3(-0.75 + Float(i % 3) * 0.16 + 0.08 * Float(i / 3), 0, -1.35 - Float(i / 3) * 0.14)) }
    }
    /// Altura do chão embaixo do carrinho: a rampa conta.
    static func ground(_ q: P3) -> Float {
        let r = ramp, d = q - r.p, f = P3(-sin(r.yaw), 0, -cos(r.yaw)), s = P3(cos(r.yaw), 0, -sin(r.yaw)), u = simd_dot(d, f) / r.long + 0.5, w = simd_dot(d, s)
        return u > 0 && u < 1 && abs(w) < r.wide / 2 ? r.high * u : 0
    }
    var front: P3 { P3(-sin(yaw), 0, -cos(yaw)) }
    func update(dt: Float, eye: P3, hands: [GameHand]) {
        time += dt; textTime -= dt; smoke.update(dt); if textTime < 0 { text = "" }
        for i in marks.indices { marks[i].1 -= dt }; marks.removeAll { $0.1 <= 0 }
        let s = pad.any, press = pad.fire[0] || pad.fire[1], hit = press && !was; was = press
        if simd_length(s) > 0.2, !running, gems.contains(where: { $0.got == 0 }) { running = true; lap = 0; say("Valendo! Pegue os cristais") }
        if running { lap += dt }
        let old = p
        if fly {
            blades += dt * 38
            // com dois controles: um anda, o outro gira e sobe
            let move = pad.two ? pad.stick[0] : s, turnBy = pad.two ? pad.stick[1].x : 0, lift = (pad.fire[1] ? 1 : 0) - (pad.fire[0] && pad.two ? 1 : 0) + (pad.two ? pad.stick[1].y : 0) + (pad.grip[0] || pad.grip[1] ? -1 : 0)
            yaw -= (turnBy * 2.2 + (pad.two ? 0 : move.x * 1.9)) * dt
            speed += (move.y * 1.5 - speed) * min(1, dt * 2.2); up += (max(-1, min(1, lift)) * 0.8 - up) * min(1, dt * 3)
            let slide = pad.two ? move.x * 1.1 : 0, right = P3(cos(yaw), 0, -sin(yaw))
            p += (front * speed + right * slide + P3(0, up + 0.03 * sin(time * 2.1), 0)) * dt; p.y = max(0.02, min(1.9, p.y))
            pitch += (-speed * 0.22 - pitch) * min(1, dt * 5); roll += (-(slide * 0.22 + (pad.two ? turnBy : move.x) * 0.16) - roll) * min(1, dt * 5)
        } else {
            let g = Self.ground(p), air = p.y > g + 0.012
            if !air {
                speed += (s.y * 1.9 - speed) * min(1, dt * (s.y * speed < 0 ? 5 : 2.4))
                yaw -= s.x * 2.6 * dt * max(-1, min(1, speed / 0.5)); wheel += (s.x * 0.45 - wheel) * min(1, dt * 10)
                if hit { up = 1.35; events.append("sopro"); buzz.append((1, 0.5)) }
                if abs(speed) > 1.1, abs(s.x) > 0.7, uni(0, 1) < dt * 24 { marks.append((p + P3(0, 0.004, 0), 5)); if marks.count > 60 { marks.removeFirst() }; smoke.add(P3(p.x, p.y - floor + 0.02, p.z) - front * 0.12, rnd3(0.1), size: 0.03, grow: 0.10, life: 0.6, alpha: 0.35) }
            }
            p += front * speed * dt; let n = Self.ground(p)
            // subiu a rampa: guarda o embalo para o pulo
            if !air, up <= 0 { if n < p.y - 0.03 { up = max(0, speed * 0.62) } else { let climb = n - p.y; p.y = n; pitch += (atan2(climb, max(0.002, abs(speed) * dt)) * (speed < 0 ? -1 : 1) - pitch) * min(1, dt * 14) } }
            if air || up > 0 { up -= 4.2 * dt; p.y += up * dt; pitch += (max(-0.5, min(0.5, up * 0.35)) - pitch) * min(1, dt * 5); if p.y <= n { if up < -0.9 { events.append("mesa"); buzz.append((1, 0.6)) }; p.y = n; up = 0 } }
            roll += (s.x * speed * 0.05 - roll) * min(1, dt * 8)
            // o lado alto da rampa é parede
            if n > old.y + 0.05 { p = old; speed = -speed * 0.3 }
        }
        // bate na parede de verdade
        feel -= dt; let go = p - old
        if feel <= 0, simd_length(SIMD2(go.x, go.z)) > 0.0005 {
            feel = 0.08; let d = unit(P3(go.x, 0, go.z)), from = P3(p.x, p.y - floor + 0.07, p.z)
            if let h = wallRay?(from, d), abs(h.n.y) < 0.5, simd_length(h.p - from) < 0.18 + abs(speed) * 0.08 { speed = -speed * 0.35; p = old - d * 0.02; events.append("madeira"); buzz.append((1, 0.9)) }
        }
        let flat = SIMD2(p.x, p.z + 1.4), l = simd_length(flat); if l > 3.2 { p.x = flat.x / l * 3.2; p.z = flat.y / l * 3.2 - 1.4; speed *= 0.5 }
        for i in gems.indices {
            if gems[i].got > 0 { gems[i].got += dt * 2.5; continue }
            if simd_length(gems[i].p - p - P3(0, 0.08, 0)) < 0.19 { gems[i].got = 0.01; events.append("ponto"); buzz.append((1, 0.5)); let q = gems[i].p - P3(0, floor, 0); for _ in 0..<10 { smoke.add(q, rnd3(0.7), size: 0.022, grow: 0.01, life: 0.5, tint: P3(0.4, 0.9, 1), alpha: 0.9) } }
        }
        for i in cones.indices {
            var c = cones[i]; let d = c.p - p
            if !fly, !c.down || simd_length(c.v) < 0.1, simd_length(SIMD2(d.x, d.z)) < 0.13, p.y < 0.12, abs(speed) > 0.15 {
                let push: P3 = unit(P3(d.x, 0, d.z)), hard: Float = abs(speed) * 0.9; c.v = P3(push.x * hard, 0.5, push.z * hard); c.w = simd_cross(P3(0, 1, 0), push) * 7; if !c.down { events.append("bola") }; c.down = true; speed *= 0.93
            }
            if c.down, simd_length(c.v) > 0.01 {
                c.v.y -= 4 * dt; c.p += c.v * dt; c.q = spin(c.q, c.w, dt)
                if c.p.y < 0.03 {
                    c.p.y = 0.03; c.v = P3(c.v.x * 0.7, -c.v.y * 0.25, c.v.z * 0.7); c.w *= 0.6
                    if simd_length(c.v) < 0.12 { let top: P3 = c.q.act(P3(0, 1, 0)), flat: P3 = unit(P3(top.x, 0.15, top.z), P3(1, 0, 0)); c.v = P3(0, 0, 0); c.q = turn(P3(0, 1, 0), to: flat) }
                }
            }
            cones[i] = c
        }
        if running, gems.allSatisfy({ $0.got > 0 }) {
            running = false; let k = fly ? 1 : 0, new = best[k] == 0 || lap < best[k]; if new { best[k] = lap; UserDefaults.standard.set(lap, forKey: k == 0 ? "remoto.carro" : "remoto.heli") }
            say(String(format: new ? "Recorde: %.1f segundos!" : "%.1f segundos", lap) + " · Nova corrida?", 8); events.append("sino")
        }
    }
    var score: (left: String, right: String, message: String) {
        let k = best[fly ? 1 : 0]
        return ("◆ \(gems.filter { $0.got > 0 }.count) de \(gems.count)", String(format: "%.1f s", lap) + (k > 0 ? String(format: "  ·  recorde %.1f", k) : ""), text)
    }
    var look: SceneLook { var l = SceneLook(); l.center = P3(0, -floor + 0.2, -1.5); l.radius = 1.7; l.shadow = 0.7; return l }
    func items(eye: P3) -> [Item] {
        let g = P3(0, -floor, 0), K = Self.size, q = turnY(yaw) * simd_quatf(angle: pitch, axis: P3(1, 0, 0)) * simd_quatf(angle: roll, axis: P3(0, 0, 1))
        var o: [Item] = [Item(shape: .disc, p: P3(0, -floor + 0.002, -1.5), s: P3(2.4, 1, 2.4), soft: true, shadow: false)]
        if fly {
            o.append(Item(shape: .heli, p: g + p, q: q, s: P3(K, K, K), tint: SIMD4(0.85, 0.07, 0.03, 1)))
            o.append(Item(shape: .rotor, p: g + p + q.act(P3(0, 0.36 * K, 0)), q: q * turnY(blades), s: P3(K, K, K), tint: SIMD4(1, 1, 1, 1)))
        } else { o.append(Item(shape: .car, p: g + p, q: q, s: P3(K, K, K), tint: SIMD4(0.01, 0.14, 0.75, 1))) }
        for m in marks { o.append(Item(shape: .splat, p: g + m.0, s: P3(0.022, 1, 0.022) * min(1, m.1), tint: SIMD4(0.05, 0.05, 0.05, 1), shadow: false)) }
        for (i, e) in gems.enumerated() where e.got < 1 {
            let k = (1 - e.got) * 0.055, r = turnY(time * 2 + Float(i)), c = SIMD4<Float>(0.03, 0.50, 0.85, 1), y = g + e.p + P3(0, 0.012 * sin(time * 3 + Float(i)) + e.got * 0.25, 0)
            o.append(Item(shape: .cone, p: y, q: r, s: P3(k * 1.1, k * 1.3, k * 1.1), tint: c, ext: SIMD4(0, 0, 0.35, 0))); o.append(Item(shape: .cone, p: y, q: r * simd_quatf(angle: .pi, axis: P3(1, 0, 0)), s: P3(k * 1.1, k * 1.3, k * 1.1), tint: c, ext: SIMD4(0, 0, 0.35, 0)))
        }
        for c in cones {
            let u = c.q.act(P3(0, 1, 0))
            o.append(Item(shape: .cone, p: g + c.p, q: c.q, s: P3(0.075, 0.13, 0.075), tint: SIMD4(1, 0.15, 0.01, 1))); o.append(Item(shape: .tube, p: g + c.p + u * 0.05, q: c.q, s: P3(0.053, 0.022, 0.053), tint: SIMD4(0.96, 0.96, 0.96, 1))); o.append(Item(shape: .soft, p: g + c.p, q: c.q, s: P3(0.10, 0.012, 0.10), tint: SIMD4(1, 0.15, 0.01, 1)))
        }
        // rampa de madeira, em cima de dois calços
        if !fly {
            let r = Self.ramp, t = atan2(r.high, r.long), rq = turnY(r.yaw) * simd_quatf(angle: t, axis: P3(1, 0, 0)), L = r.long / cos(t), f = P3(-sin(r.yaw), 0, -cos(r.yaw))
            o.append(Item(shape: .wood, p: g + r.p + P3(0, r.high / 2 - 0.008, 0), q: rq, s: P3(r.wide, 0.016, L), tint: SIMD4(0.80, 0.56, 0.30, 1), ext: SIMD4(r.wide, 0.016, L, 5)))
            let across = P3(cos(r.yaw), 0, -sin(r.yaw)), foot: P3 = g + r.p + f * (r.long * 0.40) + P3(0, r.high * 0.42, 0), off: Float = r.wide * 0.36, tall: Float = r.high * 0.84
            for s in [Float(-1), 1] { let at: P3 = foot + across * (s * off); o.append(Item(shape: .wood, p: at, q: turnY(r.yaw), s: P3(0.03, tall, 0.05), tint: SIMD4(0.55, 0.34, 0.16, 1), ext: SIMD4(0.03, r.high, 0.05, 8))) }
        }
        return o + smoke.items(eye: eye)
    }
}
