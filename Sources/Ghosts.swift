import Foundation
import simd

/// Caça-fantasmas: o quarto escurece e o celular vira lanterna.
final class GhostGame: SceneArena, Buttoned {
    let id: Float = 34
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    /// Para onde o celular aponta (o jogo recebe a cada quadro).
    var forward = P3(0, 0, -1)
    struct Ghost { var p: P3, goal: P3, kind: Int, life: Float = 1, seen: Float = 0, mood: Float = 0, wait: Float, yaw: Float = 0, seed: Float, caught: Float = 0, lunge: Float = 0, whisper: Float = 0 }
    private(set) var ghosts: [Ghost] = []
    private var hands = HandPair(), smoke = Smoke(), dark: Float = 0, spawn: Float = 3.5, over: Float = 0, flash: Float = 0, beat: Float = 0
    private(set) var points = 0, lives = 3, night = 1
    private var toGo = 5, best = UserDefaults.standard.integer(forKey: "fantasmas.recorde"), text = "Apagando a luz…", textTime: Float = 3
    private static let tints: [P3] = [P3(0.55, 0.95, 1.0), P3(0.55, 1.0, 0.50), P3(1.0, 0.55, 0.95), P3(1.0, 0.45, 0.25)]
    static let cone: Float = 0.955

    var buttons: [ArenaButton] { [] }
    private func say(_ s: String, _ t: Float = 2) { text = s; textTime = t }
    func add(at a: Float, kind: Int? = nil) {
        let r = uni(1.3, 2.1), y = uni(-0.45, 0.45)
        ghosts.append(Ghost(p: P3(sin(a) * (r + 1), y, -cos(a) * (r + 1)), goal: P3(sin(a) * r, y, -cos(a) * r), kind: kind ?? (toGo == 1 && night % 2 == 0 ? 3 : Int.random(in: 0...2)), wait: uni(6, 10), seed: uni(0, 99)))
        if let k = ghosts.indices.last, ghosts[k].kind == 3 { ghosts[k].life = 2.6 }
        events.append("fantasma")
    }
    func update(dt: Float, eye: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt; flash = max(0, flash - dt * 1.6); smoke.update(dt); hands.update(g, eye: eye, dt: dt)
        dark += ((over > 0 ? 0.3 : 1) - dark) * min(1, dt * 1.2)
        if textTime < 0 { text = "" }
        if over > 0 { over -= dt; if over <= 0 { points = 0; lives = 3; night = 1; toGo = 5; ghosts = []; spawn = 2; say("Noite 1") }; return }
        spawn -= dt
        if spawn <= 0, toGo > 0, ghosts.count < min(3, 1 + night / 2) {
            // muitos nascem atrás de você
            let f = atan2(forward.x, -forward.z); add(at: f + (uni(0, 1) < 0.55 ? .pi + uni(-0.9, 0.9) : uni(-1.6, 1.6))); toGo -= 1; spawn = uni(2, 4)
        }
        if toGo == 0, ghosts.isEmpty { night += 1; toGo = 4 + night; spawn = 3; say("Noite \(night)! Eles estão mais rápidos", 3); events.append("sino") }
        var near: Float = 9
        for i in ghosts.indices {
            var h = ghosts[i]
            let v = h.p - eye, d = max(0.05, simd_length(v)), look = simd_dot(v / d, forward), pace = 1 + Float(night) * 0.12
            let lit = look > Self.cone && dark > 0.5
            near = min(near, d)
            h.seen += ((lit ? 1 : 0) - h.seen) * min(1, dt * (lit ? 7 : 3))
            if h.caught > 0 {
                // sugado para dentro do celular
                h.caught += dt * 1.5; var into: P3 = eye + forward * 0.12; into.y -= 0.05; let k: Float = min(1, dt * (2 + h.caught * 6)); h.p += (into - h.p) * k; ghosts[i] = h
                continue
            }
            if h.lunge > 0 { // susto
                h.lunge += dt; let face: P3 = eye + v * (0.38 / d), k: Float = min(1, dt * 7); h.p += (face - h.p) * k; h.mood = 1
                if lit, look > 0.975 { h.lunge = 0; h.wait = uni(5, 8); h.life -= 0.3; say("Espantou!"); events.append("sopro"); h.goal = eye + v / d * 2 }
                else if d < 0.48 { lives -= 1; flash = 1; h.lunge = 0; h.wait = uni(6, 9); h.p = eye - v / d * 1.6; h.goal = h.p; events += ["susto", "dor"]; say("BUUU!", 1.5); if lives <= 0 { end() ; return } }
                ghosts[i] = h; continue
            }
            h.life -= lit ? dt * 0.42 / (h.kind == 3 ? 1 : 1) : -dt * 0.02; h.life = min(h.life, h.kind == 3 ? 2.6 : 1); h.mood += ((lit ? 1 : 0) - h.mood) * min(1, dt * 4)
            if lit { // foge da luz
                let side = simd_normalize(simd_cross(P3(0, 1, 0), v / d) + P3(0, 1e-4, 0)); h.goal = h.p + side * (sin(time * 1.3 + h.seed) > 0 ? 0.7 : -0.7) + P3(0, 0.25 * sin(time * 2 + h.seed), 0)
                if uni(0, 1) < dt * 12 { smoke.add(h.p + rnd3(0.12), rnd3(0.2), size: 0.03, grow: 0.05, life: 0.6, heat: 0, tint: Self.tints[h.kind], alpha: 0.5) }
            } else {
                h.wait -= dt * pace; h.whisper -= dt
                if look < 0.1, h.whisper < 0 { h.whisper = uni(3.5, 6); events.append("sussurro"); if textTime < 0 { say(["Atrás de você…", "Ouviu isso?", "Vire devagar…"].randomElement()!, 1.8) } }
                if simd_length(h.goal - h.p) < 0.15 { let a = atan2(v.x, -v.z) + uni(-0.8, 0.8), r = uni(1.1, 2.0); h.goal = P3(eye.x + sin(a) * r, uni(-0.4, 0.45), eye.z - cos(a) * r) }
                if h.wait <= 0 { h.lunge = 0.01; events.append("fantasma") }
            }
            let to = h.goal - h.p, l = simd_length(to); h.p += to / max(l, 0.01) * min(l, dt * (lit ? 0.75 : 0.35) * pace); h.p.y += 0.05 * cos(time * 1.7 + h.seed) * dt
            if h.life <= 0 { h.caught = 0.01; points += h.kind == 3 ? 5 : 1; say(h.kind == 3 ? "Pegou o chefe! +5" : "Capturado!"); events += ["sugou"]; for _ in 0..<12 { smoke.add(h.p + rnd3(0.15), rnd3(0.5), size: 0.05, grow: 0.08, life: 0.8, tint: Self.tints[h.kind], alpha: 0.6) } }
            // a mão também espanta
            if let q = hands.h.first(where: { $0.on && simd_length($0.palmV) > 0.7 }), aside(h.p, eye: eye, hand: q.palm).off < 0.18, d < 1.2, h.caught == 0 { h.life -= 0.25; h.goal = eye + v / d * 2.2; events.append("sopro") }
            ghosts[i] = h
        }
        ghosts.removeAll { $0.caught > 1.1 }
        // coração acelera com eles perto
        beat -= dt; if near < 1.0, beat <= 0 { beat = 0.45 + near * 0.5; events.append("coracao") }
        for i in ghosts.indices { let v = eye - ghosts[i].p; let y = atan2(v.x, v.z); ghosts[i].yaw = y }
    }
    private func end() {
        if points > best { best = points; UserDefaults.standard.set(points, forKey: "fantasmas.recorde"); text = "Recorde novo: \(points)!" } else { text = "Eles venceram. \(points) capturados" }
        textTime = 9; over = 6; ghosts = []; events.append("sino")
    }
    var score: (left: String, right: String, message: String) { (String(repeating: "♥︎ ", count: max(0, lives)), "Noite \(night)  ·  \(points)  ·  recorde \(best)", text) }
    var look: SceneLook {
        var l = SceneLook(); l.torch = dark; l.shadow = 0; l.sunColor = P3(0.1, 0.1, 0.12); l.sky = P3(0.1, 0.12, 0.16); l.ground = P3(0.03, 0.03, 0.04); l.exposure = 1; l.night = flash
        return l
    }
    func items(eye: P3) -> [Item] {
        ghosts.map { h in
            let big: Float = h.kind == 3 ? 1.45 : 1, k = h.caught > 0 ? max(0.02, 1 - h.caught * 0.9) : 1, s = 0.62 * big * k * (h.lunge > 0 ? 1.15 : 1), tremble = h.seen > 0.5 ? rnd3(0.006) : P3(0, 0, 0)
            let see = min(1, max(h.seen, h.lunge > 0 ? 0.75 : 0.10 * dark))
            return Item(shape: .ghost, p: h.p + tremble, q: turnY(h.yaw) * simd_quatf(angle: 0.12 * sin(time * 1.6 + h.seed), axis: P3(0, 0, 1)), s: P3(s, s * (1 + 0.04 * sin(time * 3 + h.seed)), s), tint: SIMD4(Self.tints[h.kind], 1), ext: SIMD4(see, h.mood, h.seed, 0), soft: true, shadow: false)
        } + smoke.items(eye: eye)
    }
}
