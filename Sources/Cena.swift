import Foundation
import simd

/// Luz e clima de uma cena.
struct SceneLook {
    var sun = simd_normalize(P3(-0.42, 1, 0.50)), sunColor = P3(1.55, 1.45, 1.28)
    var sky = P3(0.62, 0.68, 0.78), ground = P3(0.34, 0.30, 0.27)
    /// 1 = no quarto, 2 = fundo do mar, 3 = lua.
    var kind: Float = 1
    var exposure: Float = 0.66, fog: Float = 0, fogColor = P3(0, 0, 0)
    /// Sombra: força, meio e raio da área.
    var shadow: Float = 0.62, center = P3(0, 0, 0), radius: Float = 1
    /// Quarto escuro com o celular de lanterna (0 = normal).
    var torch: Float = 0
    var night: Float = 0, wet: Float = 0, flood: Float = 0
    var lamp = SIMD4<Float>(0, 0, 0, 0), lampColor = P3(0, 0, 0)
    /// Ponta do aspirador (lugar e raio); onde a foto se abre (lugar e raio).
    var tool = SIMD4<Float>(0, 0, 0, 0), photo = SIMD4<Float>(0, 0, 0, 0)
}

/// Experiência feita com objetos 3D.
protocol SceneArena: Arena {
    var look: SceneLook { get }
    var root: Root { get }
    var solids: [Solid] { get }
    func items(eye: P3) -> [Item]
    /// Gente de verdade, com esqueleto.
    var people: [Person] { get }
}
extension SceneArena {
    var people: [Person] { [] }
    var data: [SIMD4<Float>] { [] }
    var solids: [Solid] { [] }
    var root: Root { Root() }
}

/// Botão da janela da experiência.
struct ArenaButton { var symbol: String; var title: () -> String; var big = false; var act: () -> Void }

/// Precisa escolher uma mesa ou um lugar no chão.
protocol Placeable: AnyObject {
    var needsSpot: Bool { get }
    /// Para onde a pessoa está mirando, se for uma superfície.
    var spot: P3? { get set }
    func confirm(eye: P3)
}
protocol Buttoned: AnyObject { var buttons: [ArenaButton] { get }; var panelRows: Int { get }; /// Texto de explicação, embaixo dos botões.
    var detail: String? { get } }
extension Buttoned { var panelRows: Int { 1 }; var detail: String? { nil } }

/// As duas mãos, com a pinça firme e a velocidade.
struct HandTrack {
    var on = false, palm = P3(0, 0, 0), tip = P3(0, 0, 0), pinch = P3(0, 0, 0)
    var palmV = P3(0, 0, 0), tipV = P3(0, 0, 0), pinchV = P3(0, 0, 0)
    var lastTip = P3(0, 0, 0)
    var pinching = false, began = false, ended = false, pointing = false, open = false, poked = false, fresh = false
    fileprivate var time = 0.0, lost: Float = 0, loose: Float = 0, reach: [(Float, Double)] = [], rest: Float = 0
}
struct HandPair {
    private(set) var h = [HandTrack(), HandTrack()]
    var began: HandTrack? { h.first { $0.began } }
    mutating func update(_ g: [GameHand], eye: P3, dt: Float) {
        var free = g
        for i in 0..<2 {
            h[i].began = false; h[i].ended = false; h[i].poked = false; h[i].fresh = false; h[i].rest -= dt
            let near = h[i].on ? free.indices.filter { simd_length(free[$0].position - h[i].palm) < 0.35 }.min { simd_length(free[$0].position - h[i].palm) < simd_length(free[$1].position - h[i].palm) } : nil
            guard let k = near ?? (h[i].on ? nil : (i == 0 || h[0].on ? free.indices.first : nil)) else {
                h[i].lost += dt
                if h[i].lost > 0.22, h[i].on { if h[i].pinching { h[i].ended = true }; h[i].on = false; h[i].pinching = false; h[i].reach = [] }
                continue
            }
            let a = free.remove(at: k)
            h[i].lost = 0
            if !h[i].on { let r = h[i].rest; h[i] = HandTrack(); h[i].rest = r; h[i].on = true; h[i].palm = a.position; h[i].tip = a.tip; h[i].lastTip = a.tip; h[i].time = a.time; continue }
            if a.time != h[i].time {
                let d = Float(min(0.2, max(0.008, a.time - h[i].time))), f: Float = 0.7
                h[i].fresh = true; h[i].lastTip = h[i].tip
                let p = h[i].palm + (a.position - h[i].palm) * f, t = h[i].tip + (a.tip - h[i].tip) * 0.8
                h[i].palmV += ((p - h[i].palm) / d - h[i].palmV) * 0.6; h[i].tipV += ((t - h[i].tip) / d - h[i].tipV) * 0.6
                h[i].palm = p; h[i].tip = t; h[i].time = a.time; h[i].pointing = a.pointing; h[i].open = a.open
                // cutucão: o dedo apontado avança rápido
                if a.pointing { h[i].reach.append((simd_length(t - eye), a.time)) }
                h[i].reach.removeAll { a.time - $0.1 > 0.32 }
                if a.pointing, h[i].rest <= 0, let m = h[i].reach.map(\.0).min(), simd_length(t - eye) - m > 0.042 { h[i].poked = true; h[i].reach = []; h[i].rest = 0.6 }
            }
            if let q = a.pinch {
                h[i].loose = 0
                if !h[i].pinching { h[i].pinching = true; h[i].began = true; h[i].pinch = q; h[i].pinchV = P3(0, 0, 0) } else {
                    let n = h[i].pinch + (q - h[i].pinch) * min(1, dt * 20)
                    let now: P3 = (n - h[i].pinch) / max(dt, 0.004), k: Float = min(1, dt * 14); h[i].pinchV += (now - h[i].pinchV) * k; h[i].pinch = n
                }
            } else if h[i].pinching { h[i].loose += dt; if h[i].loose > 0.11 { h[i].pinching = false; h[i].ended = true } }
        }
    }
}

/// Fumaça, poeira, fogo.
struct Puff { var p: P3, v: P3, size: Float, grow: Float, life: Float, max: Float, heat: Float, tint: P3, alpha: Float, seed: Float, lift: Float = 0 }
struct Smoke {
    private(set) var all: [Puff] = []
    var limit = 130
    mutating func add(_ p: P3, _ v: P3, size: Float, grow: Float, life: Float, heat: Float = 0, tint: P3 = P3(0.55, 0.52, 0.48), alpha: Float = 0.6, lift: Float = 0) {
        if all.count >= limit { all.removeFirst(all.count - limit + 1) }
        all.append(Puff(p: p, v: v, size: size, grow: grow, life: life, max: life, heat: heat, tint: tint, alpha: alpha, seed: uni(0, 9), lift: lift))
    }
    mutating func burst(_ p: P3, _ n: Int, speed: Float, size: Float, life: Float, heat: Float = 0, tint: P3 = P3(0.55, 0.52, 0.48), alpha: Float = 0.6) {
        for _ in 0..<n { let a = uni(0, 6.28), u = uni(0, 1), d = P3(cos(a) * (1 - u * 0.6), 0.25 + u, sin(a) * (1 - u * 0.6)); add(p + d * size * 0.3, d * speed * uni(0.4, 1), size: size * uni(0.6, 1.1), grow: size * 1.4, life: life * uni(0.6, 1.1), heat: heat, tint: tint, alpha: alpha, lift: speed * 0.25) }
    }
    mutating func update(_ dt: Float) {
        for i in all.indices { all[i].life -= dt; all[i].p += all[i].v * dt; all[i].v *= max(0, 1 - dt * 1.8); all[i].v.y += all[i].lift * dt; all[i].size += all[i].grow * dt }
        all.removeAll { $0.life <= 0 }
    }
    func items(eye: P3) -> [Item] {
        all.map { p in
            let k = p.life / p.max, f = eye - p.p, d = simd_length(f) > 0.001 ? simd_normalize(f) : P3(0, 0, 1)
            let r = simd_normalize(simd_cross(abs(d.y) > 0.98 ? P3(0, 0, -1) : P3(0, 1, 0), d))
            return Item(shape: .puff, p: p.p, q: simd_quatf(simd_float3x3(r, simd_cross(d, r), d)), s: P3(p.size, p.size, p.size), tint: SIMD4(p.tint, p.alpha * min(1, k * 1.8) * min(1, (1 - k) * 8 + 0.2)), ext: SIMD4(p.heat * smooth(k * 1.7 - 0.5), p.seed, 0, 0), soft: true, shadow: false)
        }
    }
}

/// Pedaço solto que cai, quica e gira.
struct Chunk { var p: P3, v: P3, q: simd_quatf, w: P3, s: P3, tint: P3, life: Float, shape = Shape.box, gloss: Float = 0 }
func spin(_ q: simd_quatf, _ w: P3, _ dt: Float) -> simd_quatf { let l = simd_length(w); return l * dt < 1e-5 ? q : (simd_quatf(angle: l * dt, axis: w / l) * q).normalized }
struct Rubble {
    private(set) var all: [Chunk] = []
    var limit = 240, gravity: Float = 2.4
    mutating func add(_ c: Chunk) { if all.count >= limit { all.removeFirst(all.count - limit + 1) }; all.append(c) }
    mutating func clear() { all = [] }
    mutating func update(_ dt: Float, ground: (P3) -> Float) {
        for i in all.indices {
            all[i].life -= dt
            guard simd_length(all[i].v) > 0.0001 || all[i].p.y > ground(all[i].p) + all[i].s.max() else { continue }
            all[i].v.y -= gravity * dt; all[i].p += all[i].v * dt; all[i].q = spin(all[i].q, all[i].w, dt)
            let g = ground(all[i].p) + min(all[i].s.x, min(all[i].s.y, all[i].s.z)) * 0.5
            if all[i].p.y < g { all[i].p.y = g; let v = all[i].v; all[i].v = P3(v.x * 0.6, -v.y * 0.32, v.z * 0.6); all[i].w *= 0.55; if abs(v.y) < 0.12 { all[i].v = P3(0, 0, 0); all[i].w = P3(0, 0, 0) } }
        }
        all.removeAll { $0.life <= 0 }
    }
    var items: [Item] { all.map { c in let k = min(1, c.life / 0.8); return Item(shape: c.shape, p: c.p, q: c.q, s: c.s * k, tint: SIMD4(c.tint, 1)) } }
}
func uni(_ a: Float, _ b: Float) -> Float { Float.random(in: a...b) }
func rnd3(_ k: Float) -> P3 { P3(uni(-k, k), uni(-k, k), uni(-k, k)) }
/// Quão longe um ponto está da reta do olho até a mão, e quanto na frente ou atrás dela.
func aside(_ p: P3, eye: P3, hand: P3) -> (off: Float, along: Float) {
    let l = max(0.01, simd_length(hand - eye)), d = (hand - eye) / l, v = p - eye, k = simd_dot(v, d)
    return (simd_length(v - d * k), k - l)
}

extension SceneLook {
    /// Dados da luz para a placa de vídeo (S[0..15]).
    func pack(eye: P3, time: Float, forward: P3, brightness: Float = 1) -> [SIMD4<Float>] {
        let z = sun, x = simd_normalize(simd_cross(abs(z.y) > 0.99 ? P3(1, 0, 0) : P3(0, 1, 0), z)), y = simd_cross(z, x), k = 1 / (2 * radius)
        return [SIMD4(sun, shadow), SIMD4(sunColor * brightness, kind), SIMD4(sky * brightness, time), SIMD4(ground * brightness, exposure), SIMD4(eye, fog), SIMD4(fogColor, 0),
                SIMD4(x * k, 0.5 - simd_dot(x, center) * k), SIMD4(-y * k, 0.5 + simd_dot(y, center) * k), SIMD4(-z * k * 0.5, 0.5 + simd_dot(z, center) * k * 0.5),
                SIMD4(forward, torch), SIMD4(night, wet, flood, 0), lamp, SIMD4(lampColor, 0), SIMD4(0, 0, 0, radius * 0.006), tool, photo]
    }
}
