import UIKit
import simd

/// Ponto de malha para a placa de vídeo. tangent.w: 0 = parede, 1 = risco de luz.
struct MeshVertex {
    var position: SIMD4<Float>
    var tangent: SIMD4<Float>
    var color: SIMD4<Float>

    static func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ k: SIMD4<Float>) -> [MeshVertex] {
        [a, b, c, a, c, d].map { MeshVertex(position: SIMD4($0, 0), tangent: .zero, color: k) }
    }
    static func ribbon(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ ta: SIMD3<Float>, _ tb: SIMD3<Float>, _ w: Float, _ k: SIMD4<Float>) -> [MeshVertex] {
        func v(_ p: SIMD3<Float>, _ t: SIMD3<Float>, _ s: Float) -> MeshVertex { MeshVertex(position: SIMD4(p, w * s), tangent: SIMD4(t, 1), color: k) }
        return [v(a, ta, -1), v(a, ta, 1), v(b, tb, 1), v(a, ta, -1), v(b, tb, 1), v(b, tb, -1)]
    }
    static func ribbon(_ p: [SIMD3<Float>], _ w: Float, _ k: SIMD4<Float>) -> [MeshVertex] {
        var out: [MeshVertex] = []
        for i in 1..<max(1, p.count) {
            let t0 = p[i] - p[max(0, i - 2)], t1 = p[min(p.count - 1, i + 1)] - p[i - 1], f = Float(i) / Float(p.count)
            guard simd_length(t0) > 1e-5, simd_length(t1) > 1e-5 else { continue }
            out += ribbon(p[i - 1], p[i], t0, t1, w * (0.25 + 0.75 * f), k * SIMD4(1, 1, 1, f))
        }
        return out
    }
}

/// O trilho inteiro, calculado uma vez.
struct Track {
    static let step: Float = 0.5
    private(set) var points: [SIMD3<Float>] = []
    private(set) var ups: [SIMD3<Float>] = []
    /// Quanto andou no chão em cada ponto (usado pelo cenário).
    private(set) var ground: [Float] = []
    private(set) var top: Float = 0
    var length: Float { Float(points.count - 1) * Self.step }

    /// Igual a railX em Arena.txt: o vale acompanha o trilho.
    static func railX(_ d: Float) -> Float { 26 * (1 - cos(d * 0.0125)) - 11 * (1 - cos(d * 0.031)) }

    private static let hills: [[(Float, Float)]] = [
        [(0, 0), (12, 0), (58, 23), (68, 23), (104, 2.5), (136, 14), (166, 3), (196, 11), (224, 3), (268, 21), (300, 3), (334, 10), (362, 2.5), (408, 16), (446, 3), (480, 8), (520, 1.5), (560, 1)],
        [(0, 0), (12, 0), (52, 25), (60, 25), (96, 3), (140, 3), (180, 19), (210, 4), (244, 13), (274, 3), (320, 3), (356, 18), (392, 3.5), (430, 12), (470, 3), (520, 1.5), (560, 1)],
        [(0, 0), (12, 0), (70, 30), (82, 30), (126, 3), (160, 17), (192, 5), (224, 14), (256, 3.5), (312, 26), (348, 4), (384, 12), (420, 3), (464, 14), (500, 3), (560, 1)],
        [(0, 0), (12, 0), (56, 22), (64, 22), (98, -6), (140, -6), (178, 16), (206, -4), (250, -4), (290, 24), (326, 0), (366, 0), (404, 14), (440, -5), (480, 6), (560, 0)],
        [(0, 0), (12, 0), (50, 20), (60, 20), (92, 3), (126, 16), (156, 5), (190, 18), (220, 4), (262, 22), (296, 5), (330, 15), (360, 5), (404, 17), (440, 5), (490, 10), (560, 2)],
        [(0, 0), (12, 0), (54, 14), (66, 14), (100, 3), (134, 11), (166, 3), (204, 12), (238, 3.5), (276, 13), (312, 3), (350, 10), (386, 3), (430, 11), (470, 3), (520, 5), (560, 1.5)]
    ]
    private static let loops: [[Float]] = [[], [112, 296], [], [114, 228, 344], [], []]

    init(kind: Int, seat: Float, end: Float = 560) {
        let h = Self.hills[kind], loops = Self.loops[kind]
        func height(_ d: Float) -> Float {
            guard let i = h.indices.dropLast().first(where: { d < h[$0 + 1].0 }) else { return h[h.count - 1].1 }
            let k = (d - h[i].0) / (h[i + 1].0 - h[i].0)
            return h[i].1 + (h[i + 1].1 - h[i].1) * (k * k * (3 - 2 * k))
        }
        func base(_ d: Float, _ off: SIMD3<Float>) -> SIMD3<Float> { SIMD3(Self.railX(d), height(d) - seat, -d) + off }
        var raw: [(p: SIMD3<Float>, up: SIMD3<Float>?, g: Float)] = []
        var d: Float = 0, side = SIMD3<Float>(repeating: 0), next = 0
        while d < end {
            if next < loops.count, d >= loops[next] {
                next += 1
                let a = base(d, side), f0 = base(d + 0.5, side) - a, f = simd_normalize(SIMD3(f0.x, 0, f0.z)), s = SIMD3<Float>(-f.z, 0, f.x), R: Float = 6.5
                for i in 1...120 {
                    let q = Float(i) / 120, t = q * 2 * .pi
                    let c = a + SIMD3(0, R, 0) + s * 3.4 * q
                    raw.append((c + f * R * sin(t) - SIMD3(0, R * cos(t), 0), simd_normalize(SIMD3(0, cos(t), 0) - f * sin(t)), d))
                }
                side += s * 3.4
                d += 0.25
                continue
            }
            raw.append((base(d, side), nil, d))
            side *= 0.996
            d += 0.25
        }
        // passo igual em todo o trilho
        var acc: Float = 0
        points = [raw[0].p]; ups = [SIMD3(0, 1, 0)]; ground = [0]
        for i in 1..<raw.count {
            let a = raw[i - 1].p, b = raw[i].p, l = simd_length(b - a)
            guard l > 1e-5 else { continue }
            var at = Self.step - acc
            while at <= l {
                let k = at / l
                points.append(a + (b - a) * k); ups.append(raw[i].up ?? SIMD3(0, 0, 0)); ground.append(raw[i].g)
                at += Self.step
            }
            acc = l - (at - Self.step)
        }
        top = points.map(\.y).max() ?? 0
        // inclina nas curvas
        let raws = ups
        for i in points.indices {
            let a = points[max(0, i - 4)], b = points[min(points.count - 1, i + 4)], f = simd_normalize(b - a)
            var u = raws[i]
            if simd_length(u) < 0.5 {
                let p = points[max(0, i - 10)], n = points[min(points.count - 1, i + 10)]
                let bend = n + p - points[i] * 2
                u = SIMD3(0, 1, 0) + SIMD3(bend.x, 0, bend.z) * 0.35
            }
            ups[i] = simd_normalize(u - f * simd_dot(u, f))
        }
        for _ in 0..<3 { let c = ups; for i in 1..<(ups.count - 1) { ups[i] = simd_normalize(c[i - 1] + c[i] + c[i + 1]) } }
    }

    func sample(_ s: Float) -> (p: SIMD3<Float>, f: SIMD3<Float>, up: SIMD3<Float>, ground: Float) {
        let x = max(0, min(Float(points.count) - 1.001, s / Self.step)), i = Int(x), k = x - Float(i)
        let p = points[i] + (points[i + 1] - points[i]) * k, u = simd_normalize(ups[i] + (ups[i + 1] - ups[i]) * k)
        let a = points[max(0, i - 1)] + (points[i] - points[max(0, i - 1)]) * k, b = points[min(points.count - 1, i + 1)] + (points[min(points.count - 1, i + 2)] - points[min(points.count - 1, i + 1)]) * k
        return (p, simd_normalize(b - a), u, ground[i] + (ground[i + 1] - ground[i]) * k)
    }

    /// Malha do fim para o começo: o que está longe é desenhado antes. starts[i] = onde começa o pedaço i.
    func mesh(kind: Int, floor: Float) -> (vertices: [MeshVertex], starts: [Int]) {
        let look: [(SIMD3<Float>, SIMD3<Float>)] = [(SIMD3(0.80, 0.12, 0.08), SIMD3(0.62, 0.55, 0.48)), (SIMD3(1.0, 0.45, 0.08), SIMD3(0.20, 0.17, 0.18)), (SIMD3(0.35, 0.85, 1.0), SIMD3(0.55, 0.68, 0.80)), (SIMD3(0.65, 0.35, 1.0), SIMD3(0.18, 0.16, 0.34)), (SIMD3(1.0, 0.20, 0.65), SIMD3(0.12, 0.10, 0.22)), (SIMD3(1.0, 0.78, 0.15), SIMD3(0.20, 0.42, 0.46))]
        let (rail, wood) = look[kind], L = simd_normalize(SIMD3<Float>(-0.35, 0.8, 0.45)), glow = kind == 3 || kind == 4
        func lit(_ c: SIMD3<Float>, _ n: SIMD3<Float>) -> SIMD4<Float> { SIMD4(c * (glow ? 0.8 + 0.3 * n.y : 0.42 + 0.62 * max(0, simd_dot(n, L))), 1) }
        var v: [MeshVertex] = [], starts = [Int](repeating: 0, count: points.count)
        v.reserveCapacity(points.count * 54)
        func axes(_ i: Int) -> (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>) {
            let f = simd_normalize(points[min(points.count - 1, i + 1)] - points[max(0, i - 1)]); return (f, simd_normalize(simd_cross(f, ups[i])), ups[i])
        }
        func beam(_ i: Int, _ x: Float, _ y: Float, _ w: Float, _ h: Float, _ c: SIMD3<Float>) {
            let (_, r0, u0) = axes(i), (_, r1, u1) = axes(i + 1)
            func q(_ e: Int, _ dx: Float, _ dy: Float) -> SIMD3<Float> { e == 0 ? points[i] + r0 * (x + dx) + u0 * (y + dy) : points[i + 1] + r1 * (x + dx) + u1 * (y + dy) }
            v += MeshVertex.quad(q(0, -w, -h), q(1, -w, -h), q(1, w, -h), q(0, w, -h), lit(c, -u0))
            v += MeshVertex.quad(q(0, x > 0 ? w : -w, -h), q(1, x > 0 ? w : -w, -h), q(1, x > 0 ? w : -w, h), q(0, x > 0 ? w : -w, h), lit(c, x > 0 ? r0 : -r0))
            v += MeshVertex.quad(q(0, x > 0 ? -w : w, -h), q(1, x > 0 ? -w : w, -h), q(1, x > 0 ? -w : w, h), q(0, x > 0 ? -w : w, h), lit(c, x > 0 ? -r0 : r0))
            v += MeshVertex.quad(q(0, -w, h), q(1, -w, h), q(1, w, h), q(0, w, h), lit(c, u0))
        }
        for i in stride(from: points.count - 2, through: 0, by: -1) {
            starts[i] = v.count
            let (f, r, u) = axes(i)
            // pilar até o chão
            if i % 22 == 0, u.y > 0.8, kind != 3, kind != 4, points[i].y > -floor + 1.6 {
                let t = points[i] - u * 0.4, b = SIMD3<Float>(t.x, -floor - 1.5, t.z), w: Float = 0.13
                for s in [f * w, r * w] { v += MeshVertex.quad(b - s, b + s, t + s, t - s, lit(wood, simd_normalize(s))) }
            }
            beam(i, 0.001, -0.30, 0.11, 0.11, wood)
            if i % 2 == 0 { let c = points[i], s = f * 0.09; v += MeshVertex.quad(c - r * 0.62 - s - u * 0.08, c - r * 0.62 + s - u * 0.08, c + r * 0.62 + s - u * 0.08, c + r * 0.62 - s - u * 0.08, lit(wood * 1.15, u)) }
            beam(i, -0.46, 0, 0.045, 0.05, rail); beam(i, 0.46, 0, 0.045, 0.05, rail)
        }
        return (v, starts)
    }

    /// O carrinho, preso em você.
    static func cart(kind: Int, seat: Float) -> [MeshVertex] {
        let c: [SIMD3<Float>] = [SIMD3(0.75, 0.10, 0.08), SIMD3(0.85, 0.35, 0.05), SIMD3(0.12, 0.45, 0.75), SIMD3(0.42, 0.18, 0.80), SIMD3(0.80, 0.10, 0.50), SIMD3(0.85, 0.62, 0.08)]
        let k = c[kind], y: Float = -seat
        func col(_ s: Float) -> SIMD4<Float> { SIMD4(k * s, 1) }
        let a = SIMD3<Float>(-0.52, y + 0.08, -1.55), b = SIMD3<Float>(0.52, y + 0.08, -1.55), t0 = SIMD3<Float>(-0.38, y + 0.66, -1.25), t1 = SIMD3<Float>(0.38, y + 0.66, -1.25), s0 = SIMD3<Float>(-0.50, y + 0.82, -0.72), s1 = SIMD3<Float>(0.50, y + 0.82, -0.72)
        var v: [MeshVertex] = []
        v += MeshVertex.quad(SIMD3(-0.5, y + 0.06, -0.72), SIMD3(0.5, y + 0.06, -0.72), SIMD3(0.5, y + 0.06, 0.6), SIMD3(-0.5, y + 0.06, 0.6), SIMD4(0.10, 0.10, 0.12, 1))
        v += MeshVertex.quad(a, b, t1, t0, col(0.55))
        for x in [Float(-0.52), 0.52] { v += MeshVertex.quad(SIMD3(x, y + 0.05, -0.75), SIMD3(x, y + 0.05, 0.6), SIMD3(x, y + 0.52, 0.6), SIMD3(x, y + 0.80, -0.75), col(0.62)) }
        v += MeshVertex.quad(t0, t1, s1, s0, col(1.05))
        v += MeshVertex.quad(SIMD3(-0.09, y + 0.662, -1.24), SIMD3(0.09, y + 0.662, -1.24), SIMD3(0.12, y + 0.822, -0.73), SIMD3(-0.12, y + 0.822, -0.73), SIMD4(0.95, 0.95, 0.95, 1))
        v += MeshVertex.quad(s0, s1, SIMD3(0.52, y + 0.05, -0.70), SIMD3(-0.52, y + 0.05, -0.70), SIMD4(0.07, 0.07, 0.09, 1))
        v += MeshVertex.quad(SIMD3(-0.42, y + 0.60, -0.50), SIMD3(0.42, y + 0.60, -0.50), SIMD3(0.42, y + 0.66, -0.52), SIMD3(-0.42, y + 0.66, -0.52), SIMD4(0.75, 0.76, 0.80, 1))
        return v
    }
}

struct RideGame: Arena {
    let id: Float = 19
    var floor: Float = 1.3
    var wall: Float = 2.4
    var events: [String] = []
    let kind: Int
    static let seat: Float = 1.05
    /// Conforto: a vista não vira junto com o trilho.
    static var comfort: Bool { get { UserDefaults.standard.bool(forKey: "russa.conforto") } set { UserDefaults.standard.set(newValue, forKey: "russa.conforto") } }
    static var calm: Bool { get { UserDefaults.standard.bool(forKey: "russa.calma") } set { UserDefaults.standard.set(newValue, forKey: "russa.calma") } }
    var forceComfort = false
    private(set) var time: Float = 0
    private(set) var track: Track
    private(set) var s: Float = 0
    private(set) var speed: Float = 0
    private(set) var axes: (x: SIMD3<Float>, y: SIMD3<Float>, z: SIMD3<Float>) = (SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1))
    private(set) var place = SIMD3<Float>(repeating: 0)
    private var ground: Float = 0, clack: Float = 0, fastest: Float = 0, finished = false

    init(kind k: Int) { kind = max(0, min(5, k)); track = Track(kind: max(0, min(5, k)), seat: Self.seat) }
    var done: Bool { finished }
    var score: (left: String, right: String, message: String) { ("\(Int(speed * 3.6)) km/h", "\(Int(min(1, s / track.length) * 100))%", time < 2.5 ? "Segure firme!" : (finished ? "Chegou! Máxima: \(Int(fastest * 3.6)) km/h" : "")) }
    var data: [SIMD4<Float>] {
        [SIMD4(Float(kind), smooth((time - 0.4) / 2.2), ground, 1 - smooth((s - 14) / 34)), SIMD4(place, 0), SIMD4(axes.x, 0), SIMD4(axes.y, 0), SIMD4(axes.z, 0), SIMD4(speed, 0, 0, 0)]
    }
    /// Do trilho para o lugar da pessoa.
    var toLocal: simd_float4x4 {
        let r = simd_float3x3(axes.x, axes.y, axes.z).transpose, t = -(r * place)
        return simd_float4x4(SIMD4(r[0], 0), SIMD4(r[1], 0), SIMD4(r[2], 0), SIMD4(t, 1))
    }
    mutating func skip(to d: Float) { s = d; time = max(time, 6); speed = 10; follow(1) }
    private mutating func follow(_ k: Float) {
        let a = track.sample(s)
        ground = a.ground
        var f = a.f, u = a.up
        if Self.comfort || forceComfort { f.y = 0; f = simd_length(f) < 0.2 ? -axes.z : simd_normalize(f); if simd_dot(f, -axes.z) < -0.2 { f = -axes.z }; u = SIMD3(0, 1, 0) }
        // vira macio
        f = simd_normalize(-axes.z + (f + axes.z) * k); u = simd_normalize(axes.y + (u - axes.y) * k)
        let x = simd_normalize(simd_cross(f, u))
        axes = (x, simd_cross(x, f), -f)
        // a pessoa senta em cima do trilho; no conforto, a altura não gira com ele
        place = a.p + (Self.comfort || forceComfort ? a.up * 0.55 + SIMD3(0, 0.5, 0) : axes.y * Self.seat)
    }
    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        time += dt
        if time - dt < 0.05 { events.append("rachando") }
        let y = track.sample(s).p.y, left = track.length - s
        var goal = sqrt(max(9, 2 * 6 * (track.top + 1.5 - y))) * (Self.calm ? 0.62 : 1)
        if track.sample(s).ground < 60 { goal = 7 }
        if s < 6 { goal = time < 2.6 ? 0 : 2.2 }
        if left < 45 { goal = min(goal, max(0, left * 0.28 - 0.3)) }
        speed += (goal - speed) * min(1, dt * (goal > speed ? 0.9 : 1.4))
        if left < 1.5, !finished { finished = true; events.append("sino") }
        if finished { speed = max(0, speed - dt * 4) }
        fastest = max(fastest, speed)
        s = min(track.length - 1, s + speed * dt)
        follow(min(1, dt * 14))
        clack -= speed * dt
        if clack <= 0, speed > 0.5 { clack = max(1.1, speed * 0.16); events.append("trilho") }
    }
}
