import Foundation
import simd

/// Terreno em volta da pessoa: anéis finos perto, largos longe.
enum Ground {
    static func polar(rings: Int, segs: Int, near: Float, far: Float, mat: Float, tint: P3 = P3(1, 1, 1), _ h: @escaping (Float, Float) -> Float, hollow: ((P3) -> Float)? = nil) -> [SceneVertex] {
        var g: [[P3]] = [], k = pow(far / near, 1 / Float(rings - 1)), r = near
        if !k.isFinite { k = 1.1 }
        g.append([P3](repeating: P3(0, h(0, 0), 0), count: segs))
        for _ in 0..<rings { g.append((0..<segs).map { let a = Float($0) / Float(segs) * 2 * .pi, x = cos(a) * r, z = -sin(a) * r; return P3(x, h(x, z), z) }); r *= k }
        var b = Build(); b.mat = mat; b.gloss = 0; b.plain = false; b.color = tint
        b.grid(g, closed: true, flip: true, shade: hollow.map { f in { p in (tint, f(p)) } })
        return b.v
    }
}
func ridges(_ x: Float, _ y: Float) -> Float { var a: Float = 0.5, s: Float = 0, p = x, q = y; for _ in 0..<5 { let n = 1 - abs(2 * noise(p, q) - 1); s += a * n * n; (p, q) = ((p * 1.6 + q * 1.2) * 1.02, (q * 1.6 - p * 1.2) * 1.02); a *= 0.48 }; return s }

/// A Lua, com crateras de verdade na malha.
enum MoonScene {
    private static func crater(_ x: Float, _ y: Float, _ s: Float) -> Float {
        let i = (x / s).rounded(.down), j = (y / s).rounded(.down); var h: Float = 0
        for a in -1...1 { for b in -1...1 {
            let u = i + Float(a), w = j + Float(b), r1 = hash(u * 3.1 + w * 57.3 + s), r2 = hash(u * 7.7 + w * 31.1 + s * 2), R: Float = s * (0.12 + 0.30 * r1 * r2)
            let dx: Float = x - (u + 0.25 + 0.5 * r1) * s, dz: Float = y - (w + 0.25 + 0.5 * r2) * s, d: Float = (dx * dx + dz * dz).squareRoot() / R
            let bowl: Float = 0.24 * smooth((1 - d) * 4) * (d * d - 1), e: Float = d - 1, rim: Float = 0.13 * exp(-16 * e * e)
            h += R * (bowl + rim)
        } }
        return h
    }
    static func height(_ x: Float, _ z: Float) -> Float {
        let r = (x * x + z * z).squareRoot()
        var h: Float = crater(x + 3, z + 1, 9) * smooth((75 - r) / 50) + crater(x + 4, z, 2.6) * smooth((28 - r) / 18)
        h += 0.3 * fractal(x * 0.3, z * 0.3) + smooth((r - 40) / 80) * (9 * ridges(x * 0.018, z * 0.018) + 1.5)
        if r < 26 { h += crater(x, z + 9, 0.9) * smooth((24 - r) / 12) }
        return h
    }
    private static let base = height(0, 0)
    /// Chão em y = 0 debaixo da pessoa e do foguete.
    static func level(_ x: Float, _ z: Float) -> Float {
        let r = (x * x + z * z).squareRoot(), dx = x - 1.1, dz = z + 4.2, q = (dx * dx + dz * dz).squareRoot(), k = min(smooth((r - 0.9) / 1.8), smooth((q - 0.8) / 1.6))
        return (height(x, z) - base) * k
    }
    static let vertices = Ground.polar(rings: 120, segs: 150, near: 0.18, far: 190, mat: 10, level)
    static let solids = [Solid(key: "lua", version: 1, vertices: { vertices })]
    private static let rocks: [Item] = (0..<110).map { i in
        let f = Float(i), a = hash(f) * 6.283, r = 2.6 + pow(hash(f + 40), 2) * 34, x = cos(a) * r, z = sin(a) * r, s = 0.10 + 0.55 * pow(hash(f + 9), 4) + r * 0.006
        return Item(shape: .rock, p: P3(x, level(x, z) + s * 0.12, z), q: turnY(hash(f + 3) * 6), s: P3(s, s * (0.6 + 0.5 * hash(f + 5)), s), tint: SIMD4(P3(0.42, 0.41, 0.39) * (0.75 + 0.4 * hash(f + 2)), 1))
    }
    static func items() -> [Item] { rocks }
    static func look(floor: Float) -> SceneLook {
        var l = SceneLook(); l.kind = 3; l.sun = simd_normalize(P3(-0.75, 0.42, 0.10)); l.sunColor = P3(2.7, 2.6, 2.45); l.sky = P3(0.030, 0.036, 0.055); l.ground = P3(0.10, 0.10, 0.10); l.exposure = 0.80
        l.center = P3(0, -floor + 0.5, -2); l.radius = 7; l.shadow = 1
        return l
    }
}

/// Fundo do mar com corais, algas e peixes de verdade.
final class SeaScene {
    static let still = SeaScene(ride: false), ride = SeaScene(ride: true)
    let isRide: Bool
    private var fixed: [Item] = []
    private(set) var vertices: [SceneVertex] = []
    static let surface: Float = 9

    static func height(_ x: Float, _ z: Float, ride: Bool) -> Float {
        let r: Float
        if ride { r = abs(x - Self.rail(-z)) } else { r = (x * x + z * z).squareRoot() }
        let dune: Float = 0.45 * (fractal(x * 0.30, z * 0.30) - 0.45) + 0.05 * fractal(x * 1.6, z * 1.6), rip: Float = 0.012 * sin(x * 9 + 4 * noise(x * 0.8, z * 0.8)) * smooth((14 - r) / 8)
        let e: Float = r + 7 * (noise(x * 0.09 + 3, z * 0.09) - 0.5), wall: Float = smooth((e - (ride ? 8 : 6.5)) / 22) * (ride ? 13 : 5.5) * ridges(x * 0.055 + 2, z * 0.055)
        let lump: Float = max(0, noise(x * 0.42 + 9, z * 0.42) - 0.62) * 3.4 * smooth((r - 2.2) / 2.5)
        return dune + rip + wall + lump
    }
    /// Igual ao vale das montanhas-russas.
    static func rail(_ d: Float) -> Float { 26 * (1 - cos(d * 0.0125)) - 11 * (1 - cos(d * 0.031)) }

    private init(ride: Bool) {
        isRide = ride
        func h(_ x: Float, _ z: Float) -> Float { Self.height(x, z, ride: ride) }
        let zero = ride ? 0 : h(0, 0)
        if ride {
            var g: [[P3]] = []
            for i in 0...230 { let d = Float(i) * 2.7 - 30, c = Self.rail(d); var row: [P3] = []; for j in -22...22 { let t = Float(j) / 22, x = c + t * (12 + 52 * abs(t)); row.append(P3(x, h(x, -d), -d)) }; g.append(row) }
            var b = Build(); b.mat = 5; b.gloss = 0; b.plain = false; b.grid(g, closed: false, flip: false); vertices = b.v
        } else { vertices = Ground.polar(rings: 110, segs: 130, near: 0.2, far: 62, mat: 5) { h($0, $1) - zero } }
        // enfeites em cima do chão
        let paints: [P3] = [P3(1.0, 0.30, 0.22), P3(0.95, 0.42, 0.62), P3(1.0, 0.62, 0.18), P3(0.55, 0.28, 0.75), P3(0.92, 0.82, 0.45), P3(0.35, 0.62, 0.72)]
        for i in 0..<(ride ? 560 : 190) {
            let f = Float(i) + (ride ? 900 : 0), u = hash(f * 1.7 + 3); var x: Float, z: Float
            if ride { let d = hash(f) * 575, s: Float = hash(f + 5) < 0.5 ? -1 : 1; x = Self.rail(d) + s * (2.2 + 11 * pow(hash(f + 8), 1.5)); z = -d } else { let a = hash(f) * 6.283, r = 2.3 + 17 * pow(hash(f + 8), 0.9); x = cos(a) * r; z = sin(a) * r }
            // juntos em manchas
            if noise(x * 0.35 + 20, z * 0.35) < 0.40, i % 5 != 0 { let k = noise(x * 0.5, z * 0.5 + 9) - 0.5; x += k * 3; z += k * 2 }
            let y = h(x, z) - zero, q = turnY(hash(f + 1) * 6.28), c = paints[min(5, Int(hash(f + 2) * 6))], big: Float = ride ? 2.6 : 1, k = 0.7 + 0.8 * hash(f + 4)
            var it = Item(shape: .coral, p: P3(x, y - 0.03, z), q: q)
            if u < 0.26 { it.s = P3(1, 1, 1) * 0.62 * k * big; it.tint = SIMD4(c, 1) }
            else if u < 0.42 { it.shape = .fan; it.s = P3(1, 1, 1) * 0.85 * k * big; it.tint = SIMD4([P3(0.62, 0.12, 0.42), P3(0.95, 0.42, 0.12), P3(0.85, 0.75, 0.15)][Int(hash(f + 6) * 2.99)], 1) }
            else if u < 0.58 { it.shape = .brain; it.s = P3(1, 0.8, 1) * 0.62 * k * big; it.tint = SIMD4([P3(0.75, 0.62, 0.30), P3(0.42, 0.62, 0.35), P3(0.72, 0.45, 0.42)][Int(hash(f + 6) * 2.99)], 1) }
            else if u < 0.80 { it.shape = .kelp; it.s = P3(1.6, 1, 1.6) * (1.1 + 1.6 * hash(f + 7)) * big; it.tint = SIMD4([P3(0.30, 0.42, 0.08), P3(0.16, 0.40, 0.14), P3(0.45, 0.36, 0.08)][Int(hash(f + 6) * 2.99)], 1) }
            else if u < 0.95 { it.shape = .rock; let s = 0.35 + 1.0 * hash(f + 3); it.s = P3(s, s * 0.8, s) * big; it.tint = SIMD4(P3(0.34, 0.33, 0.27) * (0.8 + 0.4 * hash(f + 9)), 1) }
            else { it.shape = .star; it.p.y += 0.035; it.s = P3(1, 1, 1) * 0.26; it.tint = SIMD4(0.95, 0.35, 0.12, 1) }
            fixed.append(it)
        }
    }
    var solids: [Solid] { [Solid(key: isRide ? "mar2" : "mar", version: 1, vertices: { [vertices] in vertices }, shadow: false)] }
    /// eye no lugar do mar; ahead = até onde vale a pena desenhar.
    func items(eye: P3, time t: Float) -> [Item] {
        let reach: Float = isRide ? 62 : 26
        var o = fixed.filter { simd_length($0.p - eye) < reach }
        let c = isRide ? P3(Self.rail(-eye.z + 15), max(0, eye.y - 4.5), eye.z - 15) : P3(0, 0, 0)
        o.append(Item(shape: .water, p: P3(eye.x, isRide ? 24 : Self.surface, eye.z), s: P3(180, 1, 180), soft: false, shadow: false))
        // cardumes
        let looks: [(P3, P3, Float)] = [(P3(1.0, 0.42, 0.04), P3(0.95, 0.95, 0.92), 2), (P3(0.10, 0.32, 0.95), P3(0.98, 0.82, 0.10), 5), (P3(0.98, 0.85, 0.12), P3(0.10, 0.10, 0.14), 3), (P3(0.75, 0.80, 0.85), P3(0.62, 0.68, 0.76), 1)]
        for i in 0..<34 {
            let f = Float(i), g = i / 9, G = Float(g), dir: Float = g % 2 == 0 ? 1 : -1, sp: Float = 0.13 + 0.03 * G
            let a: Float = dir * t * sp + G * 1.9 + (f - G * 9) * 0.085 + 0.05 * sin(t * 0.7 + f), R: Float = (2.7 + G * 1.25 + 0.7 * hash(f + 5)) * (isRide ? 1.6 : 1)
            let y: Float = 0.75 + G * 0.45 + 0.75 * hash(f + 9) + 0.10 * sin(t * 0.8 + f * 2)
            let p = c + P3(cos(a) * R, y * (isRide ? 1.7 : 1), sin(a) * R), v = P3(-sin(a), 0.06 * cos(t * 0.8 + f * 2), cos(a)) * dir, L = looks[g % 4], s: Float = 0.17 + 0.10 * hash(f + 3) + (g == 3 ? 0.10 : 0) + (isRide ? 0.22 : 0)
            o.append(Item(shape: .fish, p: p, q: turnY(atan2(-v.x, -v.z)) * simd_quatf(angle: v.y, axis: P3(1, 0, 0)), s: P3(1.15, 1.1, 1) * s, tint: SIMD4(L.0, t * (7 + 2 * hash(f)) + f), ext: SIMD4(L.1, L.2)))
        }
        // os grandes, com a pele de verdade
        for i in 0..<5 {
            let f = Float(i), a: Float = -t * (0.075 + 0.012 * f) + f * 1.35, R: Float = 3.4 + f * 1.5, p = c + P3(cos(a) * R, 1.1 + 0.55 * f + 0.2 * sin(t * 0.3 + f) + (isRide ? 1 : 0), sin(a) * R), v = P3(sin(a), 0, -cos(a)), s: Float = (0.85 + 0.35 * hash(f + 30)) * (isRide ? 2 : 1)
            o.append(Item(shape: .fish, p: p, q: turnY(atan2(-v.x, -v.z)), s: P3(1, 1, 1) * s, tint: SIMD4(1.05, 1.1, 1.15, t * 3.2 + f * 2)))
        }
        for i in 0..<26 { // bolhas
            let f = Float(i), b = (hash(f + 60) * 7 + t * (0.35 + 0.25 * hash(f))).truncatingRemainder(dividingBy: 7), x: Float = (hash(f + 61) - 0.5) * 7 + 0.05 * sin(t * 3 + f), z: Float = (hash(f + 62) - 0.5) * 7, s: Float = 0.014 + 0.022 * hash(f + 63)
            o.append(Item(shape: .ball, p: (isRide ? eye - P3(0, 3, 0) : P3(0, 0, 0)) + P3(x, b, z), s: P3(1, 1, 1) * s, tint: SIMD4(0.62, 0.92, 0.95, 0.55), soft: true, shadow: false))
        }
        return o
    }
    func look(center: P3, up: P3 = P3(0, 1, 0), night: Float = 0) -> SceneLook {
        var l = SceneLook(); l.kind = 2; l.sun = simd_normalize(P3(-0.28, 1, 0.22)); l.sunColor = P3(0.86, 1.10, 1.12); l.sky = P3(0.20, 0.44, 0.58); l.ground = P3(0.12, 0.18, 0.20); l.exposure = 0.80
        l.fog = isRide ? 0.026 : 0.062; l.fogColor = P3(0.010, 0.135, 0.235); if isRide { l.sunColor *= 1.35; l.sky *= 1.25 }; l.center = center; l.radius = isRide ? 16 : 6; l.shadow = 0.8
        return l
    }
}
/// Mundos do Multiverso feitos com objetos de verdade, no lugar dos desenhados por conta.
struct WorldScene: SceneArena {
    let id: Float = 40
    let env: Int
    var floor: Float = 1.6, wall: Float = 2.4, events: [String] = [], time: Float = 0
    static func has(_ e: Int) -> Bool { e == 5 || e == 6 }
    mutating func update(dt: Float, eye: P3, hands: [GameHand]) { time += dt }
    var score: (left: String, right: String, message: String) { ("", "", "") }
    var root: Root { Root(p: P3(0, -floor, 0)) }
    var look: SceneLook { env == 5 ? MoonScene.look(floor: floor) : SeaScene.still.look(center: P3(0, -floor + 1, -1)) }
    var solids: [Solid] { env == 5 ? MoonScene.solids : SeaScene.still.solids }
    func items(eye: P3) -> [Item] {
        guard env == 5 else { return SeaScene.still.items(eye: root.into(eye), time: time) }
        return MoonScene.items() + [Item(shape: .flag, p: P3(-1.3, MoonScene.level(-1.3, -3), -3), q: turnY(-0.3), ext: SIMD4(0, 0, 0.32, 0))]
    }
}
