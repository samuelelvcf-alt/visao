import Foundation
import simd

typealias P3 = SIMD3<Float>

/// Ponto de um modelo 3D. n.w livre; c = cor e brilho; u = uv, material, sombra de canto.
struct SceneVertex {
    var p: SIMD4<Float>, n: SIMD4<Float>, c: SIMD4<Float>, u: SIMD4<Float>
}

enum Shape: Int, CaseIterable {
    case box, tower, soft, wood, glow, water, ball, tube, cone, gable, plane, disc, puff, holo, hole
    case car, bus, truck, heli, rotor, tree, pine, person, wheel, frame, fountain, tank, antenna, lamp
    case ghost, drum, cymbal, stand, white, black
    case cart, engine, hull, cabin, nose, fin, flag, rock
    case axe, button, balloon
    case fish, coral, fan, brain, kelp, star
    case lantern, leaf, half, splat, arrow, glass
}

/// Uma coisa na cena: forma, lugar, giro, tamanho.
struct Item {
    var shape: Shape
    var p: P3
    var q = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    var s = P3(1, 1, 1)
    var tint = SIMD4<Float>(1, 1, 1, 1)
    var ext = SIMD4<Float>(0, 0, 0, 0)
    /// Transparente: desenhado depois, sem esconder o que está atrás.
    var soft = false
    var shadow = true
}

/// O que a placa de vídeo recebe de cada coisa.
struct Inst {
    var a, b, c, tint, ext: SIMD4<Float>
    init(_ i: Item, _ root: Root) {
        let q = root.q * i.q, k = root.k, x = q.act(P3(1, 0, 0)) * i.s.x * k, y = q.act(P3(0, 1, 0)) * i.s.y * k, z = q.act(P3(0, 0, 1)) * i.s.z * k, t = root.out(i.p)
        a = SIMD4(x.x, y.x, z.x, t.x); b = SIMD4(x.y, y.y, z.y, t.y); c = SIMD4(x.z, y.z, z.z, t.z)
        tint = i.tint; ext = i.ext
    }
}

/// Lugar e tamanho da miniatura no quarto.
struct Root {
    var p = P3(0, 0, 0), yaw: Float = 0, k: Float = 1
    /// Giro inteiro, para o que não fica em pé (andar no trilho).
    var tilt: simd_quatf?
    var q: simd_quatf { tilt ?? simd_quatf(angle: yaw, axis: P3(0, 1, 0)) }
    func out(_ v: P3) -> P3 { q.act(v * k) + p }
    func into(_ v: P3) -> P3 { q.inverse.act(v - p) / k }
    func dir(_ v: P3) -> P3 { q.inverse.act(v) }
}

/// Malha própria da cena (terreno, trilho), guardada pelo nome e pela versão.
struct Solid { var key: String; var version: Int; var vertices: () -> [SceneVertex]; var tint = SIMD4<Float>(1, 1, 1, 1); var shadow = true; /// Lugar próprio (o carrinho anda com a pessoa).
    var place: Root? = nil; var ext = SIMD4<Float>(0, 0, 0, 0); /// Transparente.
    var soft = false; /// Invisível, mas esconde o que está atrás.
    var hide = false }

func turnY(_ a: Float) -> simd_quatf { simd_quatf(angle: a, axis: P3(0, 1, 0)) }

struct Build {
    var v: [SceneVertex] = []
    var color = P3(1, 1, 1), gloss: Float = 0.2, mat: Float = 0, plain = false, ao: Float = 1
    init() {}
    mutating func paint(_ r: Float, _ g: Float, _ b: Float, _ gl: Float = 0.2, plain p: Bool = true, mat m: Float = 0) { color = P3(r, g, b); gloss = gl; plain = p; mat = m }
    private func vert(_ p: P3, _ n: P3, _ uv: SIMD2<Float>? = nil, _ a: Float? = nil) -> SceneVertex {
        SceneVertex(p: SIMD4(p, 1), n: SIMD4(n, 0), c: SIMD4(color, gloss), u: SIMD4(uv?.x ?? (plain ? 1 : 0), uv?.y ?? 0, mat, a ?? ao))
    }
    mutating func quad(_ a: P3, _ b: P3, _ c: P3, _ d: P3) {
        let m = simd_cross(b - a, c - a), n = simd_length(m) > 1e-9 ? simd_normalize(m) : simd_normalize(simd_cross(c - a, d - a) + P3(0, 1e-9, 0))
        v += [a, b, c, a, c, d].map { vert($0, n) }
    }
    /// Superfície lisa sobre uma grade de pontos.
    mutating func grid(_ g: [[P3]], closed: Bool, flip: Bool = false, shade: ((P3) -> (P3, Float))? = nil) {
        let R = g.count, C = g[0].count
        var n = [[P3]](repeating: [P3](repeating: P3(0, 0, 0), count: C), count: R)
        let last = closed ? C : C - 1
        for r in 0..<(R - 1) { for c in 0..<last {
            let k = (c + 1) % C, a = g[r][c], b = g[r][k], d = g[r + 1][c], e = g[r + 1][k]
            let m = (simd_cross(b - a, d - a) + simd_cross(e - b, d - b)) * (flip ? -1 : 1)
            n[r][c] += m; n[r][k] += m; n[r + 1][c] += m; n[r + 1][k] += m
        } }
        func put(_ r: Int, _ c: Int) {
            let l = simd_length(n[r][c]), m = l > 1e-12 ? n[r][c] / l : P3(0, 1, 0)
            if let s = shade { let k = color; color = s(g[r][c]).0; v.append(vert(g[r][c], m, nil, s(g[r][c]).1)); color = k } else { v.append(vert(g[r][c], m)) }
        }
        for r in 0..<(R - 1) { for c in 0..<last { let k = (c + 1) % C; put(r, c); put(r, k); put(r + 1, k); put(r, c); put(r + 1, k); put(r + 1, c) } }
    }
    mutating func box(_ c: P3, _ h: P3, taper: Float = 1) {
        func p(_ x: Float, _ y: Float, _ z: Float) -> P3 { let k: Float = y > 0 ? taper : 1; return c + P3(x * h.x * k, y * h.y, z * h.z * k) }
        quad(p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1)); quad(p(1, -1, -1), p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1))
        quad(p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1)); quad(p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1))
        quad(p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1)); quad(p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1))
    }
    /// Caixa com quina arredondada.
    mutating func soft(_ c: P3, _ h: P3, _ r: Float, _ seg: Int = 3) {
        for ax in 0..<3 { for sg in [Float(-1), 1] {
            let u = (ax + 1) % 3, w = (ax + 2) % 3, S = seg * 2 + 1
            func line(_ i: Int) -> (Float, Float) { i <= seg ? (-1, tan((Float(i) / Float(seg) - 1) * .pi / 4)) : (1, tan(Float(i - seg - 1) / Float(seg) * .pi / 4)) }
            var g: [[(P3, P3)]] = []
            for i in 0...S { var row: [(P3, P3)] = []; for j in 0...S {
                let (a, b) = line(i), (d, e) = line(j)
                var core = P3(0, 0, 0), dir = P3(0, 0, 0)
                core[ax] = sg * (h[ax] - r); core[u] = a * (h[u] - r); core[w] = d * (h[w] - r)
                dir[ax] = sg; dir[u] = b; dir[w] = e; dir = simd_normalize(dir)
                row.append((c + core + dir * r, dir)) }; g.append(row) }
            for i in 0..<S { for j in 0..<S {
                let q = [g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j], g[i + 1][j + 1], g[i][j + 1]]
                v += (sg > 0 ? q : q.reversed()).map { vert($0.0, $0.1) }
            } }
        } }
    }
    /// Perfil girado em volta do eixo y: (raio, altura).
    mutating func lathe(_ pr: [SIMD2<Float>], _ n: Int = 20, at c: P3 = P3(0, 0, 0), wob: ((Float, Float) -> Float)? = nil, shade: ((P3) -> (P3, Float))? = nil) {
        grid(pr.map { q in (0..<n).map { let a = Float($0) / Float(n) * 2 * .pi, r = q.x * (wob?(a, q.y) ?? 1); return c + P3(cos(a) * r, q.y, -sin(a) * r) } }, closed: true, shade: shade)
    }
    mutating func ball(_ c: P3, _ r: P3, _ n: Int = 14, wob: ((P3) -> Float)? = nil, shade: ((P3) -> (P3, Float))? = nil) {
        let R = max(5, n * 2 / 3)
        grid((0...R).map { i in let t = -Float.pi / 2 + Float(i) / Float(R) * .pi; return (0..<n).map { let a = Float($0) / Float(n) * 2 * .pi, d = P3(cos(a) * cos(t), sin(t), -sin(a) * cos(t)); return c + d * r * (wob?(d) ?? 1) } }, closed: true, shade: shade)
    }
    /// Cano reto entre dois pontos.
    mutating func pipe(_ a: P3, _ b: P3, _ r0: Float, _ r1: Float, _ n: Int = 10, caps: Bool = true) {
        let f = simd_normalize(b - a), s = simd_normalize(simd_cross(abs(f.y) > 0.9 ? P3(1, 0, 0) : P3(0, 1, 0), f)), t = simd_cross(f, s)
        func ring(_ c: P3, _ r: Float) -> [P3] { (0..<n).map { let k = Float($0) / Float(n) * 2 * .pi; return c + (s * cos(k) + t * sin(k)) * r } }
        let g0 = ring(a, r0), g1 = ring(b, r1)
        grid([g0, g1], closed: true)
        if caps { for i in 1..<(n - 1) { let q = [g0[0], g0[i + 1], g0[i]], w = [g1[0], g1[i], g1[i + 1]]; v += q.map { vert($0, -f) } + w.map { vert($0, f) } } }
    }
    mutating func add(_ o: Build, _ p: P3, _ q: simd_quatf = turnY(0), _ k: Float = 1) {
        v += o.v.map { var x = $0; x.p = SIMD4(q.act(P3(x.p.x, x.p.y, x.p.z) * k) + p, 1); x.n = SIMD4(q.act(P3(x.n.x, x.n.y, x.n.z)), 0); return x }
    }
}

func hash(_ n: Float) -> Float { let s = sin(n * 127.1 + 11.7) * 43758.547; return s - s.rounded(.down) }
func noise(_ x: Float, _ y: Float) -> Float {
    let i = x.rounded(.down), j = y.rounded(.down); var f = x - i, g = y - j; f = f * f * (3 - 2 * f); g = g * g * (3 - 2 * g)
    func h(_ a: Float, _ b: Float) -> Float { hash(a * 1.31 + b * 57.17) }
    let a = h(i, j), b = h(i + 1, j), c = h(i, j + 1), d = h(i + 1, j + 1)
    return a + (b - a) * f + (c - a) * g + (a - b - c + d) * f * g
}
func fractal(_ x: Float, _ y: Float) -> Float { 0.5 * noise(x, y) + 0.25 * noise(x * 2.03 + 5, y * 2.03) + 0.125 * noise(x * 4.1, y * 4.1 + 3) + 0.0625 * noise(x * 8.2 + 1, y * 8.2) }

enum Models {
    /// Todos os modelos numa lista só, e onde cada um começa.
    static let all: (vertices: [SceneVertex], ranges: [Range<Int>]) = {
        var v: [SceneVertex] = [], r: [Range<Int>] = []
        for s in Shape.allCases { let m = make(s).v; r.append(v.count..<(v.count + m.count)); v += m }
        return (v, r)
    }()
    /// Peixe de verdade (CC0): pontos, uv e ordem.
    private static func fishMesh() -> [SceneVertex] {
        guard let u = Bundle(for: Marker.self).url(forResource: "Fish", withExtension: "bin"), let d = try? Data(contentsOf: u), d.count == 2188 * 32 + 11592 * 2 else { return [] }
        return d.withUnsafeBytes { b in
            func f(_ i: Int) -> Float { b.loadUnaligned(fromByteOffset: i * 4, as: Float.self) }
            return (0..<11592).map { k in
                let i = Int(b.loadUnaligned(fromByteOffset: 2188 * 32 + k * 2, as: UInt16.self)) * 8
                return SceneVertex(p: SIMD4(f(i), f(i + 1), f(i + 2), 1), n: SIMD4(f(i + 3), f(i + 4), f(i + 5), 0), c: SIMD4(1, 1, 1, 0.5), u: SIMD4(f(i + 6), f(i + 7), 4, 1))
            }
        }
    }
    private final class Marker {}
    private static func rr(_ hw: Float, _ y0: Float, _ y1: Float, _ r: Float, _ z: Float) -> [P3] {
        var o: [P3] = []
        let h: Float = .pi / 2, X: Float = hw - r, T: Float = y1 - r, B: Float = y0 + r
        for k in 0..<4 { let cx: Float = k == 0 || k == 3 ? X : -X, cy: Float = k < 2 ? T : B; for i in 0...3 { let a: Float = (Float(k) + Float(i) / 3) * h; o.append(P3(cx + cos(a) * r, cy + sin(a) * r, z)) } }
        return o
    }
    private static func loft(_ b: inout Build, _ s: [(z: Float, w: Float, y0: Float, y1: Float, r: Float)]) {
        var g = s.map { rr($0.w, $0.y0, $0.y1, min($0.r, min($0.w, ($0.y1 - $0.y0) / 2) * 0.98), $0.z) }
        let a = s[0], z = s[s.count - 1]
        g.insert([P3](repeating: P3(0, (a.y0 + a.y1) / 2, a.z), count: 16), at: 0); g.append([P3](repeating: P3(0, (z.y0 + z.y1) / 2, z.z), count: 16))
        b.grid(g, closed: true)
    }
    private static func wheels(_ b: inout Build, _ z: [Float], _ x: Float, _ r: Float) {
        for k in z { for s in [Float(-1), 1] { b.paint(0.05, 0.05, 0.06, 0.1); b.pipe(P3(s * x, r, k), P3(s * (x - 0.07), r, k), r, r, 12); b.paint(0.7, 0.71, 0.74, 0.7); b.pipe(P3(s * (x + 0.004), r, k), P3(s * (x - 0.02), r, k), r * 0.55, r * 0.55, 8) } }
    }
    private static func leaves(_ b: inout Build, _ c: P3, _ r: Float, _ sd: Float, _ k: P3) {
        b.paint(k.x, k.y, k.z, 0.05, plain: false)
        b.ball(c, P3(r, r * 0.88, r), 13, wob: { (d: P3) -> Float in let n1: Float = noise(d.x * 3.1 + sd, d.y * 3.1 + d.z * 2.7 + 9); let n2: Float = noise(d.x * 9 + sd, d.z * 9 + d.y * 7); return 0.86 + 0.30 * n1 + 0.10 * n2 }, shade: { (p: P3) -> (P3, Float) in
            let h: Float = (p.y - c.y) / r, g: P3 = p * (6 / r), m: Float = noise(g.x + sd, g.z + g.y * 0.66)
            let l: Float = (0.72 + 0.55 * m) * (0.72 + 0.28 * h), a: Float = 0.45 + 0.55 * smooth(h * 0.6 + 0.6)
            return (k * l, a) })
    }

    static func make(_ s: Shape) -> Build {
        var b = Build()
        switch s {
        case .box: boxM(&b)
        case .tower: towerM(&b)
        case .wood: woodM(&b)
        case .glow: glowM(&b)
        case .water: waterM(&b)
        case .soft: softM(&b)
        case .ball: ballM(&b)
        case .tube: tubeM(&b)
        case .cone: coneM(&b)
        case .gable: gableM(&b)
        case .plane: planeM(&b)
        case .disc: discM(&b)
        case .puff: puffM(&b)
        case .holo: holoM(&b)
        case .hole: holeM(&b)
        case .car: carM(&b)
        case .bus: busM(&b)
        case .truck: truckM(&b)
        case .heli: heliM(&b)
        case .rotor: rotorM(&b)
        case .tree: treeM(&b)
        case .pine: pineM(&b)
        case .person: personM(&b)
        case .wheel: wheelM(&b)
        case .frame: frameM(&b)
        case .fountain: fountainM(&b)
        case .tank: tankM(&b)
        case .antenna: antennaM(&b)
        case .lamp: lampM(&b)
        case .ghost: ghostM(&b)
        case .drum: drumM(&b)
        case .cymbal: cymbalM(&b)
        case .stand: standM(&b)
        case .white: whiteM(&b)
        case .black: blackM(&b)
        case .cart: cartM(&b)
        case .engine: engineM(&b)
        case .hull: hullM(&b)
        case .cabin: cabinM(&b)
        case .nose: noseM(&b)
        case .fin: finM(&b)
        case .flag: flagM(&b)
        case .rock: rockM(&b)
        case .axe: axeM(&b)
        case .button: buttonM(&b)
        case .balloon: balloonM(&b)
        case .fish: fishM(&b)
        case .coral: coralM(&b)
        case .fan: fanM(&b)
        case .brain: brainM(&b)
        case .kelp: kelpM(&b)
        case .star: starM(&b)
        case .lantern: lanternM(&b)
        case .leaf: leafM(&b)
        case .half: halfM(&b)
        case .splat: splatM(&b)
        case .arrow: arrowM(&b)
        case .glass: glassM(&b)
        }
        return b
    }
    /// Lanterna de papel com gomos e tampas de madeira.
    private static func lanternM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.12, plain: false)
        var side: [SIMD2<Float>] = []
        for i in 0...14 { let t: Float = Float(i) / 14 * .pi, bulge: Float = pow(max(0, sin(t)), 0.72), rib: Float = 1 - 0.045 * abs(sin(t * 7)); side.append(SIMD2<Float>(0.40 * bulge * rib + 0.10, -0.44 * cos(t))) }
        b.lathe(side, 24)
        b.paint(0.16, 0.08, 0.05, 0.4)
        for s in [Float(-1), 1] { b.pipe(P3(0, 0.42 * s, 0), P3(0, 0.50 * s, 0), 0.17, 0.15, 16) }
        b.paint(0.75, 0.16, 0.10, 0.2); b.pipe(P3(0, -0.50, 0), P3(0, -0.72, 0), 0.03, 0.05, 8)
    }
    /// Folha fininha, com o talo no meio; de y = 0 a 1.
    private static func leafM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.35, plain: false)
        for z in [Float(1), -1] {
            var g: [[P3]] = []
            for i in 0...12 { let y: Float = Float(i) / 12, a: Float = .pi * pow(y, 0.75), w: Float = 0.5 * pow(max(0, sin(a)), 0.8), m: Float = 0.10 * z * w, t: Float = 0.22 * z * w; g.append([P3(-w, y, 0), P3(-w * 0.45, y, m), P3(0, y, t), P3(w * 0.45, y, m), P3(w, y, 0)]) }
            b.grid(g, closed: false, flip: z < 0)
        }
    }
    /// Meia bola: a casca de uma fruta cortada, com o corte em y = 0.
    private static func halfM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.6, plain: false)
        var dome: [SIMD2<Float>] = []
        for i in 0...9 { let t: Float = Float(i) / 9 * .pi / 2; dome.append(SIMD2<Float>(0.5 * cos(t), 0.5 * sin(t))) }
        b.lathe(dome, 24)
        b.lathe([SIMD2(0, 0), SIMD2(0.5, 0)], 24)
    }
    /// Mancha de tinta deitada no chão, com respingos e a beirada gordinha.
    private static func splatM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.8, plain: false)
        func edge(_ a: Float) -> Float { let s1: Float = sin(a * 5 + 0.6), s2: Float = sin(a * 2 + 1), u: Float = 0.16 * s1 * s2, v: Float = 0.13 * max(0, sin(a * 9)); return 0.74 + u + v }
        let R: [(Float, Float)] = [(1, 0), (0.95, 0.0035), (0.80, 0.0050), (0.45, 0.0042), (0, 0.0040)]
        func ring(_ n: Int, _ c: P3, _ y: Float, _ f: (Float) -> Float) -> [P3] { (0..<n).map { i -> P3 in let a: Float = Float(i) / Float(n) * 2 * .pi, r: Float = f(a); return c + P3(cos(a) * r, y, -sin(a) * r) } }
        b.grid(R.map { k in ring(40, P3(0, 0, 0), k.1) { k.0 * edge($0) } }, closed: true)
        for (a, d, r) in [(Float(0.4), Float(1.10), Float(0.10)), (1.7, 1.18, 0.07), (2.9, 1.05, 0.12), (4.1, 1.22, 0.06), (5.3, 1.12, 0.09)] {
            let c = P3(cos(a) * d, 0, -sin(a) * d)
            b.grid([ring(12, c, 0) { _ in r }, ring(12, c, 0.0035) { _ in r * 0.8 }, ring(12, c, 0.0045) { _ in 0 }], closed: true)
        }
    }
    /// Flecha apontando para a frente (-z), com a ponta em z = 0.
    private static func arrowM(_ b: inout Build) {
        b.paint(0.72, 0.52, 0.28, 0.3); b.pipe(P3(0, 0, 0.92), P3(0, 0, -0.02), 0.009, 0.009, 8)
        b.paint(0.75, 0.80, 0.88, 0.95); b.pipe(P3(0, 0, 0.03), P3(0, 0, -0.07), 0.026, 0.001, 8)
        b.paint(0.98, 0.72, 0.18, 0.1)
        for i in 0..<3 {
            let a: Float = Float(i) / 3 * 2 * .pi, u = P3(sin(a), cos(a), 0), lo: P3 = u * 0.008, hi: P3 = u * 0.055
            let q: [P3] = [P3(lo.x, lo.y, 0.72), P3(hi.x, hi.y, 0.80), P3(hi.x, hi.y, 0.92), P3(lo.x, lo.y, 0.88)]
            b.quad(q[0], q[1], q[2], q[3]); b.quad(q[3], q[2], q[1], q[0])
        }
    }
    /// Jarra de vidro, de y = 0 a 1.
    private static func glassM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.9, plain: false, mat: 20)
        b.lathe([SIMD2(0, 0), SIMD2(0.47, 0), SIMD2(0.50, 0.04), SIMD2(0.50, 0.80), SIMD2(0.44, 0.90), SIMD2(0.50, 1.0)], 28)
        var hold: [[P3]] = []
        for i in 0...10 { let t: Float = Float(i) / 10 * .pi, st: Float = sin(t), ct: Float = cos(t), c = P3(0.48 + 0.26 * st, 0.50 + 0.24 * ct, 0); var row: [P3] = []; for j in 0..<8 { let a: Float = Float(j) / 8 * 2 * .pi, ca: Float = cos(a), d = P3(ca * st, ca * ct, sin(a)); row.append(c + d * 0.035) }; hold.append(row) }
        b.grid(hold, closed: true)
    }
    private static func boxM(_ b: inout Build) {
        b.gloss = 0.1; b.box(P3(0, 0.5, 0), P3(0.5, 0.5, 0.5))
    }
    private static func towerM(_ b: inout Build) {
        b.mat = 1; b.box(P3(0, 0.5, 0), P3(0.5, 0.5, 0.5))
    }
    private static func woodM(_ b: inout Build) {
        b.mat = 17; b.soft(P3(0, 0, 0), P3(0.5, 0.5, 0.5), 0.035, 2)
    }
    private static func glowM(_ b: inout Build) {
        b.mat = 3; b.gloss = 0; b.ball(P3(0, 0, 0), P3(0.5, 0.5, 0.5), 12)
    }
    private static func waterM(_ b: inout Build) {
        b.mat = 7; b.quad(P3(-0.5, 0, 0.5), P3(0.5, 0, 0.5), P3(0.5, 0, -0.5), P3(-0.5, 0, -0.5))
    }
    private static func softM(_ b: inout Build) {
        b.mat = 0; b.gloss = 0.45; b.soft(P3(0, 0, 0), P3(0.5, 0.5, 0.5), 0.045, 2)
    }
    private static func ballM(_ b: inout Build) {
        b.gloss = 0.7; b.ball(P3(0, 0, 0), P3(0.5, 0.5, 0.5), 24)
    }
    private static func tubeM(_ b: inout Build) {
        b.gloss = 0.4; b.pipe(P3(0, 0, 0), P3(0, 1, 0), 0.5, 0.5, 20)
    }
    private static func coneM(_ b: inout Build) {
        b.gloss = 0.3; b.pipe(P3(0, 0, 0), P3(0, 1, 0), 0.5, 0.002, 18)
    }
    private static func gableM(_ b: inout Build) {
        b.gloss = 0.08
            let a = P3(-0.56, 0, 0.56), c = P3(0.56, 0, 0.56), d = P3(0.56, 0, -0.56), e = P3(-0.56, 0, -0.56), f = P3(-0.56, 1, 0), g = P3(0.56, 1, 0)
            b.quad(a, c, g, f); b.quad(d, e, f, g); b.quad(c, d, g, g); b.quad(e, a, f, f); b.quad(a, e, d, c)
    }
    private static func planeM(_ b: inout Build) {
        b.mat = 6; b.quad(P3(-0.5, 0, 0.5), P3(0.5, 0, 0.5), P3(0.5, 0, -0.5), P3(-0.5, 0, -0.5))
    }
    private static func discM(_ b: inout Build) {
        b.mat = 8; b.quad(P3(-1, 0, 1), P3(1, 0, 1), P3(1, 0, -1), P3(-1, 0, -1))
    }
    private static func puffM(_ b: inout Build) {
        b.mat = 12; b.quad(P3(-0.5, -0.5, 0), P3(0.5, -0.5, 0), P3(0.5, 0.5, 0), P3(-0.5, 0.5, 0))
    }
    private static func holoM(_ b: inout Build) {
        b.mat = 14; b.quad(P3(-1, 0, 1), P3(1, 0, 1), P3(1, 0, -1), P3(-1, 0, -1))
    }
    private static func holeM(_ b: inout Build) {
        b.mat = 11; b.quad(P3(-1, 0, -1), P3(1, 0, -1), P3(1, 0, 1), P3(-1, 0, 1))
    }
    private static func carM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.92, plain: false)
            loft(&b, [(-0.50, 0.17, 0.10, 0.17, 0.03), (-0.47, 0.205, 0.07, 0.205, 0.05), (-0.30, 0.215, 0.06, 0.235, 0.05), (0.10, 0.218, 0.06, 0.245, 0.05), (0.40, 0.21, 0.06, 0.245, 0.05), (0.48, 0.20, 0.08, 0.225, 0.05), (0.50, 0.17, 0.11, 0.19, 0.03)])
            b.paint(0.03, 0.04, 0.05, 1); loft(&b, [(-0.21, 0.180, 0.22, 0.24, 0.01), (-0.06, 0.165, 0.22, 0.355, 0.03), (0.18, 0.165, 0.22, 0.360, 0.03), (0.36, 0.180, 0.22, 0.25, 0.01)])
            b.paint(1, 1, 1, 0.92, plain: false); b.box(P3(0, 0.360, 0.06), P3(0.145, 0.006, 0.115))
            for x in [Float(-1), 1] { b.paint(1, 0.97, 0.85, 0, mat: 3); b.box(P3(x * 0.145, 0.165, -0.485), P3(0.035, 0.018, 0.012)); b.paint(0.9, 0.05, 0.04, 0, mat: 3); b.box(P3(x * 0.15, 0.18, 0.490), P3(0.035, 0.016, 0.010)) }
            wheels(&b, [-0.30, 0.31], 0.218, 0.078)
    }
    private static func busM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.7, plain: false); loft(&b, [(-0.50, 0.125, 0.06, 0.33, 0.03), (-0.47, 0.135, 0.05, 0.345, 0.03), (0.47, 0.135, 0.05, 0.345, 0.03), (0.50, 0.125, 0.06, 0.33, 0.03)])
            b.paint(0.03, 0.04, 0.05, 1); for x in [Float(-1), 1] { for i in 0..<7 { b.box(P3(x * 0.1345, 0.235, -0.38 + Float(i) * 0.125), P3(0.003, 0.050, 0.052)) } }; b.box(P3(0, 0.225, -0.499), P3(0.108, 0.065, 0.004))
            for x in [Float(-1), 1] { b.paint(1, 0.97, 0.85, 0, mat: 3); b.box(P3(x * 0.09, 0.10, -0.500), P3(0.022, 0.012, 0.005)); b.paint(0.9, 0.05, 0.04, 0, mat: 3); b.box(P3(x * 0.10, 0.12, 0.500), P3(0.015, 0.020, 0.005)) }
            wheels(&b, [-0.33, 0.30], 0.137, 0.052)
    }
    private static func truckM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.8, plain: false); loft(&b, [(-0.50, 0.14, 0.07, 0.27, 0.03), (-0.46, 0.15, 0.06, 0.32, 0.04), (-0.26, 0.15, 0.06, 0.33, 0.04), (-0.25, 0.14, 0.07, 0.32, 0.03)])
            b.paint(0.03, 0.04, 0.05, 1); b.box(P3(0, 0.245, -0.492), P3(0.115, 0.042, 0.012)); b.paint(0.86, 0.86, 0.84, 0.3); b.box(P3(0, 0.25, 0.13), P3(0.155, 0.155, 0.355)); b.paint(0.15, 0.15, 0.17, 0.2); b.box(P3(0, 0.08, 0.12), P3(0.12, 0.02, 0.36))
            for x in [Float(-1), 1] { b.paint(1, 0.97, 0.85, 0, mat: 3); b.box(P3(x * 0.10, 0.12, -0.505), P3(0.022, 0.014, 0.006)); b.paint(0.9, 0.05, 0.04, 0, mat: 3); b.box(P3(x * 0.12, 0.09, 0.486), P3(0.022, 0.012, 0.004)) }
            wheels(&b, [-0.36, 0.22, 0.36], 0.155, 0.058)
    }
    private static func heliM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.85, plain: false); b.ball(P3(0, 0, -0.12), P3(0.13, 0.14, 0.24), 16); b.pipe(P3(0, 0.04, 0.05), P3(0, 0.07, 0.50), 0.055, 0.018, 10); b.box(P3(0, 0.13, 0.49), P3(0.008, 0.075, 0.035))
            b.paint(0.03, 0.05, 0.07, 1); b.ball(P3(0, 0.015, -0.185), P3(0.118, 0.115, 0.185), 14); b.paint(0.25, 0.25, 0.28, 0.5); b.pipe(P3(0, 0.12, -0.08), P3(0, 0.20, -0.08), 0.016, 0.016, 8)
            for x in [Float(-1), 1] { b.pipe(P3(x * 0.11, -0.19, -0.34), P3(x * 0.11, -0.19, 0.12), 0.009, 0.009, 6); for z in [Float(-0.2), 0] { b.pipe(P3(x * 0.11, -0.19, z), P3(x * 0.06, -0.09, z), 0.007, 0.007, 6) } }
    }
    private static func rotorM(_ b: inout Build) {
        b.paint(0.12, 0.12, 0.14, 0.4); for i in 0..<4 { var o = Build(); o.paint(0.12, 0.12, 0.14, 0.4); o.box(P3(0.23, 0, 0), P3(0.23, 0.003, 0.017)); b.add(o, P3(0, 0, 0), turnY(Float(i) * .pi / 2)) }
    }
    private static func treeM(_ b: inout Build) {
        b.paint(0.32, 0.21, 0.13, 0.03); b.pipe(P3(0, 0, 0), P3(0.02, 0.42, 0), 0.055, 0.035, 8); b.pipe(P3(0.02, 0.36, 0), P3(0.16, 0.56, 0.06), 0.026, 0.012, 6); b.pipe(P3(0.02, 0.34, 0), P3(-0.14, 0.55, -0.05), 0.026, 0.012, 6)
            let k = P3(0.26, 0.42, 0.12)
            leaves(&b, P3(0, 0.74, 0), 0.25, 1, k); leaves(&b, P3(0.18, 0.60, 0.07), 0.19, 5, k * 0.95); leaves(&b, P3(-0.17, 0.61, -0.06), 0.20, 9, k * 1.05); leaves(&b, P3(0.02, 0.60, -0.17), 0.18, 13, k * 0.92); leaves(&b, P3(-0.02, 0.58, 0.18), 0.17, 17, k)
    }
    private static func pineM(_ b: inout Build) {
        b.paint(0.30, 0.20, 0.13, 0.03); b.pipe(P3(0, 0, 0), P3(0, 0.3, 0), 0.035, 0.03, 7); let k = P3(0.12, 0.27, 0.13); b.paint(k.x, k.y, k.z, 0.05, plain: false)
            for i in 0..<5 { let f = Float(i), y = 0.16 + f * 0.155, r = 0.26 - f * 0.045; b.lathe([SIMD2(r * 0.25, y + 0.02), SIMD2(r, y - 0.02), SIMD2(r * 0.62, y + 0.085), SIMD2(0.012, y + 0.25)], 14, wob: { (a: Float, h: Float) -> Float in let m: Float = h < y ? 0.20 : 0.08; return 0.86 + m * sin(a * 7 + f * 2) }, shade: { p in let d = simd_length(SIMD2(p.x, p.z)) / r; return (k * (0.7 + 0.6 * d), 0.4 + 0.6 * d) }) }
    }
    private static func personM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.1, plain: false); b.soft(P3(0, 0.62, 0), P3(0.13, 0.19, 0.08), 0.06, 1); for x in [Float(-1), 1] { b.pipe(P3(x * 0.155, 0.76, 0), P3(x * 0.19, 0.48, -0.03), 0.040, 0.032, 6) }
            b.paint(0.12, 0.14, 0.24, 0.1); for x in [Float(-1), 1] { b.pipe(P3(x * 0.065, 0.46, 0), P3(x * 0.075, 0.0, -0.04 * x), 0.060, 0.045, 6) }
            b.paint(0.72, 0.50, 0.36, 0.2); b.ball(P3(0, 0.91, 0), P3(0.082, 0.098, 0.088), 10); b.paint(0.13, 0.08, 0.05, 0.2); b.ball(P3(0, 0.935, 0.018), P3(0.088, 0.090, 0.088), 10)
    }
    private static func wheelM(_ b: inout Build) {
        // roda-gigante, gira no eixo z
            b.paint(0.92, 0.93, 0.95, 0.5); let N = 16
            for z in [Float(-0.05), 0.05] { for i in 0..<N { let a = Float(i) / Float(N) * 2 * .pi, c = Float(i + 1) / Float(N) * 2 * .pi, p = P3(cos(a) * 0.44, sin(a) * 0.44, z), q = P3(cos(c) * 0.44, sin(c) * 0.44, z); b.pipe(p, q, 0.009, 0.009, 5, caps: false); b.pipe(P3(0, 0, z), p, 0.004, 0.004, 4, caps: false) } }
            b.pipe(P3(0, 0, -0.09), P3(0, 0, 0.09), 0.03, 0.03, 10)
            for i in 0..<N where i % 2 == 0 { let a = Float(i) / Float(N) * 2 * .pi; b.paint(1, 0.85, 0.4, 0, mat: 3); b.ball(P3(cos(a) * 0.455, sin(a) * 0.455, 0.055), P3(0.012, 0.012, 0.012), 6) }
    }
    private static func frameM(_ b: inout Build) {
        b.paint(0.85, 0.20, 0.22, 0.5); for x in [Float(-1), 1] { for z in [Float(-0.085), 0.085] { b.pipe(P3(x * 0.24, 0, z * 1.4), P3(0, 0.5, z), 0.016, 0.013, 6) } }; b.box(P3(0, 0.012, 0), P3(0.28, 0.012, 0.15))
    }
    private static func fountainM(_ b: inout Build) {
        b.paint(0.70, 0.68, 0.62, 0.15); b.lathe([SIMD2(0.5, 0), SIMD2(0.5, 0.14), SIMD2(0.44, 0.14), SIMD2(0.43, 0.06), SIMD2(0.001, 0.06)], 24); b.lathe([SIMD2(0.07, 0.06), SIMD2(0.05, 0.3), SIMD2(0.2, 0.36), SIMD2(0.2, 0.39), SIMD2(0.001, 0.36)], 16)
            b.paint(0.12, 0.42, 0.55, 1); b.lathe([SIMD2(0.435, 0.115), SIMD2(0.001, 0.115)], 24); b.lathe([SIMD2(0.18, 0.378), SIMD2(0.001, 0.378)], 16)
    }
    private static func tankM(_ b: inout Build) {
        b.paint(0.45, 0.33, 0.24, 0.1); b.pipe(P3(0, 0.35, 0), P3(0, 0.85, 0), 0.3, 0.3, 14); b.paint(0.35, 0.25, 0.2, 0.1); b.pipe(P3(0, 0.85, 0), P3(0, 1.05, 0), 0.33, 0.02, 14); for i in 0..<4 { let a = Float(i) * .pi / 2 + 0.78; b.pipe(P3(cos(a) * 0.26, 0, sin(a) * 0.26), P3(cos(a) * 0.24, 0.36, sin(a) * 0.24), 0.025, 0.025, 5) }
    }
    private static func antennaM(_ b: inout Build) {
        b.paint(0.75, 0.76, 0.78, 0.5); b.pipe(P3(0, 0, 0), P3(0, 0.96, 0), 0.03, 0.008, 6); b.paint(1, 0.1, 0.08, 0, mat: 3); b.ball(P3(0, 0.97, 0), P3(0.035, 0.03, 0.035), 8)
    }
    private static func lampM(_ b: inout Build) {
        b.paint(0.2, 0.21, 0.23, 0.4); b.pipe(P3(0, 0, 0), P3(0, 0.95, 0), 0.022, 0.016, 6); b.pipe(P3(0, 0.94, 0), P3(0.22, 1.0, 0), 0.013, 0.013, 5); b.paint(1, 0.86, 0.6, 1, mat: 3); b.gloss = 0; b.box(P3(0.24, 0.985, 0), P3(0.05, 0.012, 0.03))
    }
    private static func ghostM(_ b: inout Build) {
        b.mat = 9; b.gloss = 0
            var pr: [SIMD2<Float>] = []
            for i in 0...22 { let t = Float(i) / 22, y = -0.52 + t * 0.95; let h: Float = (y - 0.17) / 0.262, r: Float = y > 0.17 ? 0.235 * sqrt(max(0, 1 - h * h)) : 0.235 + 0.055 * pow((0.17 - y) / 0.69, 1.3); pr.append(SIMD2(max(0.001, r), y)) }
            b.lathe(pr, 34, wob: { (a: Float, y: Float) -> Float in let m: Float = 0.16 * smooth((0.02 - y) * 1.9); return 1 + m * sin(a * 7) })
            b.ball(P3(0.27, 0.02, 0.05), P3(0.055, 0.10, 0.055), 10); b.ball(P3(-0.27, 0.02, 0.05), P3(0.055, 0.10, 0.055), 10)
    }
    private static func drumM(_ b: inout Build) {
        // raio 1, altura 1, pele em cima
            b.paint(1, 1, 1, 0.9, plain: false); b.pipe(P3(0, 0.03, 0), P3(0, 0.95, 0), 0.97, 0.97, 32, caps: false); b.paint(0.82, 0.83, 0.86, 1)
            for y in [Float(0.94), 0.02] { b.lathe([SIMD2(1.0, y - 0.03), SIMD2(1.035, y), SIMD2(1.035, y + 0.05), SIMD2(0.97, y + 0.075), SIMD2(0.955, y + 0.05)], 32) }
            for i in 0..<8 { let a = Float(i) / 8 * 2 * .pi; b.pipe(P3(cos(a) * 1.02, 0.1, sin(a) * 1.02), P3(cos(a) * 1.02, 0.9, sin(a) * 1.02), 0.022, 0.022, 6) }
            b.paint(0.93, 0.92, 0.88, 0.25); b.lathe([SIMD2(0.96, 0.985), SIMD2(0.5, 0.988), SIMD2(0.001, 0.99)], 32, shade: { p in let r = simd_length(SIMD2(p.x, p.z)); return (P3(0.93, 0.92, 0.88) * (r < 0.6 ? 1.0 : 0.94), 1) })
    }
    private static func cymbalM(_ b: inout Build) {
        b.paint(0.93, 0.70, 0.26, 1); b.lathe([SIMD2(1, 0), SIMD2(0.6, 0.035), SIMD2(0.26, 0.06), SIMD2(0.2, 0.12), SIMD2(0.06, 0.15), SIMD2(0.001, 0.152)], 36, shade: { p in let r = simd_length(SIMD2(p.x, p.z)); return (P3(0.93, 0.70, 0.26) * (0.82 + 0.18 * sin(r * 90)), 1) }); b.lathe([SIMD2(0.001, 0.146), SIMD2(0.2, 0.112), SIMD2(0.26, 0.052), SIMD2(1, -0.006)], 36)
    }
    private static func standM(_ b: inout Build) {
        b.paint(0.75, 0.76, 0.8, 1); b.pipe(P3(0, 0, 0), P3(0, 1, 0), 0.5, 0.5, 10)
    }
    private static func whiteM(_ b: inout Build) {
        b.paint(0.97, 0.965, 0.94, 0.75, plain: false); b.soft(P3(0, -0.5, 0), P3(0.485, 0.5, 0.5), 0.06, 1)
    }
    private static func blackM(_ b: inout Build) {
        b.paint(0.035, 0.035, 0.04, 0.9, plain: false); b.soft(P3(0, 0.5, 0), P3(0.46, 0.5, 0.5), 0.10, 2)
    }
    private static func cartM(_ b: inout Build) {
        // carrinho da montanha-russa: 1 de comprimento, frente em -z
            b.paint(1, 1, 1, 0.95, plain: false); loft(&b, [(-0.52, 0.14, 0.16, 0.26, 0.04), (-0.44, 0.23, 0.12, 0.34, 0.07), (-0.22, 0.27, 0.11, 0.44, 0.08), (-0.16, 0.27, 0.11, 0.34, 0.06), (0.36, 0.27, 0.11, 0.34, 0.06), (0.42, 0.27, 0.11, 0.56, 0.08), (0.50, 0.24, 0.13, 0.54, 0.07)])
            b.paint(0.06, 0.06, 0.07, 0.2); b.box(P3(0, 0.345, 0.10), P3(0.215, 0.004, 0.22)); for z in [Float(0.0), 0.28] { b.soft(P3(0, 0.43, z + 0.05), P3(0.20, 0.10, 0.035), 0.03, 1) }
            b.paint(1, 0.85, 0.15, 0.8); b.box(P3(0, 0.30, -0.02), P3(0.273, 0.012, 0.40)); b.paint(1, 0.97, 0.85, 0, mat: 3); for x in [Float(-1), 1] { b.ball(P3(x * 0.10, 0.23, -0.505), P3(0.035, 0.035, 0.03), 8) }
            for (x, k) in [(Float(-0.1), P3(0.15, 0.45, 0.85)), (0.1, P3(0.90, 0.35, 0.10))] { b.paint(k.x, k.y, k.z, 0.2); b.soft(P3(x, 0.44, 0.02), P3(0.065, 0.10, 0.05), 0.04, 1); b.paint(0.78, 0.56, 0.42, 0.2); b.ball(P3(x, 0.60, 0.02), P3(0.055, 0.06, 0.055), 10); for s in [Float(-1), 1] { b.pipe(P3(x + s * 0.06, 0.50, 0.02), P3(x + s * 0.085, 0.68, -0.04), 0.018, 0.016, 6) }; b.paint(0.12, 0.08, 0.05, 0.2); b.ball(P3(x, 0.618, 0.032), P3(0.058, 0.056, 0.055), 10) }
            for z in [Float(-0.30), 0.30] { for x in [Float(-1), 1] { b.paint(0.15, 0.15, 0.17, 0.6); b.pipe(P3(x * 0.24, 0.05, z), P3(x * 0.17, 0.05, z), 0.055, 0.055, 12) } }
    }
    private static func engineM(_ b: inout Build) {
        // peças do foguete, base em y = 0, raio 0.5
            b.paint(0.35, 0.36, 0.40, 1); for i in 0..<5 { let a = Float(i) / 4 * 2 * .pi, c = i == 4 ? P3(0, 0, 0) : P3(cos(a) * 0.27, 0, sin(a) * 0.27); b.lathe([SIMD2(0.15, 0), SIMD2(0.12, 0.12), SIMD2(0.06, 0.26), SIMD2(0.05, 0.32)], 16, at: c); b.lathe([SIMD2(0.05, 0.30), SIMD2(0.11, 0.12), SIMD2(0.14, 0.0)], 16, at: c) }
            b.paint(0.20, 0.21, 0.24, 0.6); b.pipe(P3(0, 0.30, 0), P3(0, 0.62, 0), 0.5, 0.5, 32); b.paint(0.9, 0.35, 0.05, 0.6); b.pipe(P3(0, 0.62, 0), P3(0, 0.70, 0), 0.505, 0.505, 32)
    }
    private static func hullM(_ b: inout Build) {
        b.paint(0.94, 0.94, 0.95, 0.7); b.pipe(P3(0, 0, 0), P3(0, 1.5, 0), 0.5, 0.5, 32); b.paint(0.05, 0.06, 0.07, 0.6); b.pipe(P3(0, 0.03, 0), P3(0, 0.11, 0), 0.504, 0.504, 32); b.pipe(P3(0, 1.38, 0), P3(0, 1.45, 0), 0.504, 0.504, 32)
            for i in 0..<4 { let a = Float(i) * .pi / 2; b.paint(0.05, 0.06, 0.07, 0.6); var o = Build(); o.paint(0.05, 0.06, 0.07, 0.6); o.box(P3(0.49, 0.75, 0), P3(0.016, 0.20, 0.12)); b.add(o, P3(0, 0, 0), turnY(a)) }
    }
    private static func cabinM(_ b: inout Build) {
        b.paint(0.88, 0.15, 0.13, 0.85); b.pipe(P3(0, 0, 0), P3(0, 0.9, 0), 0.5, 0.5, 32); b.paint(0.94, 0.94, 0.95, 0.7); b.pipe(P3(0, 0.32, 0), P3(0, 0.60, 0), 0.503, 0.503, 32)
            for i in 0..<4 { let q = turnY(Float(i) * .pi / 2); var o = Build(); o.paint(0.75, 0.76, 0.8, 1); o.pipe(P3(0.47, 0.46, 0), P3(0.53, 0.46, 0), 0.115, 0.115, 18); o.paint(0.03, 0.10, 0.16, 1); o.pipe(P3(0.50, 0.46, 0), P3(0.536, 0.46, 0), 0.085, 0.085, 18); b.add(o, P3(0, 0, 0), q) }
    }
    private static func noseM(_ b: inout Build) {
        b.paint(0.94, 0.94, 0.95, 0.75); b.lathe([SIMD2(0.5, 0), SIMD2(0.47, 0.22), SIMD2(0.38, 0.5), SIMD2(0.24, 0.78), SIMD2(0.10, 0.98), SIMD2(0.03, 1.04)], 32); b.paint(0.88, 0.15, 0.13, 0.85); b.lathe([SIMD2(0.245, 0.785), SIMD2(0.105, 0.985), SIMD2(0.03, 1.05), SIMD2(0.02, 1.25), SIMD2(0.001, 1.26)], 24)
    }
    private static func finM(_ b: inout Build) {
        // as quatro aletas juntas
            for i in 0..<4 { var o = Build(); o.paint(0.88, 0.15, 0.13, 0.85); let t: Float = 0.03; let A = P3(0.48, 0.62, 0), B = P3(0.95, 0.05, 0), C = P3(0.95, -0.12, 0), D = P3(0.48, 0.08, 0), z = P3(0, 0, t); o.quad(A + z, D + z, C + z, B + z); o.quad(D - z, A - z, B - z, C - z); o.quad(A - z, A + z, B + z, B - z); o.quad(B - z, B + z, C + z, C - z); o.quad(C - z, C + z, D + z, D - z); b.add(o, P3(0, 0, 0), turnY(Float(i) * .pi / 2 + .pi / 4)) }
    }
    private static func flagM(_ b: inout Build) {
        b.paint(0.8, 0.81, 0.84, 0.9); b.pipe(P3(0, 0, 0), P3(0, 1.6, 0), 0.014, 0.014, 8); b.pipe(P3(0, 1.58, 0), P3(0.86, 1.58, 0), 0.009, 0.009, 6)
            // bandeira do Brasil
            var g: [[P3]] = []; for r in 0...44 { var row: [P3] = []; for c in 0...64 { let x: Float = Float(c) / 64, y: Float = Float(r) / 44, z: Float = 0.022 * sin(x * 9 + y * 2.2) * (0.3 + x); row.append(P3(0.012 + x * 0.84, 1.0 + y * 0.57, z)) }; g.append(row) }
            func br(_ p: P3) -> (P3, Float) { let x: Float = (p.x - 0.432) / 0.42, y: Float = (p.y - 1.285) / 0.285, X: Float = x * 1.47; let d: Float = sqrt(X * X + y * y); if d < 0.50 { let u: Float = X + 0.15, w: Float = y + 1.05, arc: Float = abs(sqrt(u * u + w * w) - 1.12); return (arc < 0.055 ? P3(0.95, 0.97, 0.95) : P3(0.02, 0.10, 0.42), 1) }; let lo: Float = abs(x) / 0.83 + abs(y) / 0.76; if lo < 1 { return (P3(0.98, 0.85, 0.05), 1) }; return (P3(0.0, 0.48, 0.18), 1) }
            b.paint(1, 1, 1, 0.1); b.grid(g, closed: false, flip: true, shade: br); b.grid(g.map { $0.map { $0 - P3(0, 0, 0.001) } }, closed: false, shade: br)
    }
    private static func rockM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.02, plain: false); b.ball(P3(0, 0, 0), P3(0.5, 0.38, 0.44), 16, wob: { (d: P3) -> Float in let n1: Float = noise(d.x * 1.9 + 3, d.y * 1.9 + d.z * 2.3); let n2: Float = noise(d.x * 6, d.z * 6 + d.y * 5); return 0.72 + 0.42 * n1 + 0.16 * n2 }, shade: { (p: P3) -> (P3, Float) in let l: Float = 0.72 + 0.45 * noise(p.x * 14 + 3, p.z * 14 + p.y * 11); return (P3(l, l, l), 0.55 + 0.45 * smooth(p.y * 2 + 0.7)) })
    }
    /// Machado de pêndulo: pendurado em (0,0,0), lâmina 1,35 para baixo, corta em x.
    private static func axeM(_ b: inout Build) {
        b.paint(0.09, 0.09, 0.11, 0.6); b.pipe(P3(0, 0.02, 0), P3(0, -1.42, 0), 0.020, 0.020, 12); b.pipe(P3(0, 0, -0.07), P3(0, 0, 0.07), 0.05, 0.05, 14); b.box(P3(0, -1.32, 0), P3(0.055, 0.075, 0.030)); b.paint(0.7, 0.72, 0.76, 1); b.pipe(P3(0, -1.42, 0), P3(0, -1.50, 0), 0.02, 0.002, 10)
        for s in [Float(-1), 1] {
            // lâmina em leque, grossa no meio e fina no corte
            var f: [[P3]] = [], k: [[P3]] = []
            for i in 0...6 { let t = Float(i) / 6, x = s * (0.05 + 0.24 * t), h: Float = 0.055 + 0.20 * pow(t, 1.7), z: Float = 0.020 * (1 - t) + 0.001; var r0: [P3] = [], r1: [P3] = []; for j in 0...10 { let u = Float(j) / 5 - 1, cut: Float = 0.05 * t * (1 - u * u), p = P3(x + s * cut, -1.32 + u * h, 0); r0.append(p + P3(0, 0, z)); r1.append(p - P3(0, 0, z)) }; f.append(r0); k.append(r1) }
            b.paint(0.42, 0.45, 0.50, 1); b.grid(f, closed: false, flip: s > 0); b.grid(k, closed: false, flip: s < 0)
        }
    }
    private static func buttonM(_ b: inout Build) {
        b.paint(0.14, 0.14, 0.16, 0.7); b.lathe([SIMD2(0.17, 0), SIMD2(0.17, 0.03), SIMD2(0.06, 0.06), SIMD2(0.045, 0.5), SIMD2(0.055, 0.88), SIMD2(0.12, 0.94), SIMD2(0.12, 0.985), SIMD2(0.001, 0.985)], 32); b.paint(0.95, 0.70, 0.15, 1); b.lathe([SIMD2(0.122, 0.955), SIMD2(0.128, 0.965), SIMD2(0.128, 0.985), SIMD2(0.085, 0.992), SIMD2(0.08, 0.985)], 32)
    }
    private static func balloonM(_ b: inout Build) {
        b.gloss = 1; b.lathe([SIMD2(0.001, -0.60), SIMD2(0.035, -0.61), SIMD2(0.018, -0.565), SIMD2(0.07, -0.52), SIMD2(0.22, -0.38), SIMD2(0.37, -0.18), SIMD2(0.445, 0.05), SIMD2(0.43, 0.24), SIMD2(0.33, 0.40), SIMD2(0.17, 0.49), SIMD2(0.001, 0.52)], 30)
    }
    private static func fishM(_ b: inout Build) {
        b.v = fishMesh()
    }
    private static func coralM(_ b: inout Build) {
        // coral de galhos
            func branch(_ p: P3, _ d: P3, _ l: Float, _ r: Float, _ n: Int, _ sd: Float) {
                let e = p + d * l; b.paint(1, 1, 1, 0.12, plain: false); b.color = P3(1, 1, 1) * (0.62 + 0.16 * Float(3 - n)); b.pipe(p, e, r, r * 0.80, 5, caps: false); b.color = P3(1, 1, 1) * (n == 0 ? 1.35 : 0.9); b.ball(e, P3(r, r, r) * (n == 0 ? 0.95 : 0.80), 5)
                guard n > 0 else { return }
                for i in 0..<(n > 2 ? 3 : 2) { let h: Float = sd * 3.7 + Float(i) * 1.9, jx: Float = hash(h) - 0.5, jz: Float = hash(h + 9) - 0.5, v: P3 = simd_normalize(d + P3(jx * 1.55, 0.186, jz * 1.55)), l2: Float = l * (0.70 + 0.2 * hash(h + 4)); branch(e, v, l2, r * 0.76, n - 1, h) }
            }
            for i in 0..<5 { let a = Float(i) * 1.256; branch(P3(cos(a) * 0.05, 0, sin(a) * 0.05), simd_normalize(P3(cos(a) * 0.65, 1, sin(a) * 0.65)), 0.28, 0.050, 3, Float(i) + 1) }
    }
    private static func fanM(_ b: inout Build) {
        // leque
            b.mat = 16; b.gloss = 0.05; b.plain = false
            func rib(_ p: P3, _ a: Float, _ l: Float, _ r: Float, _ n: Int, _ sd: Float) { let e = p + P3(sin(a), cos(a), 0.10 * (hash(sd) - 0.5)) * l; b.color = P3(1, 1, 1) * (0.65 + 0.07 * Float(6 - n)); b.pipe(p, e, r, r * 0.8, 4, caps: false); guard n > 0 else { return }; rib(e, a - 0.20 - 0.22 * hash(sd + 1), l * 0.86, r * 0.75, n - 1, sd * 2 + 1); rib(e, a + 0.20 + 0.22 * hash(sd + 2), l * 0.86, r * 0.75, n - 1, sd * 2 + 2) }
            rib(P3(0, 0, 0), 0, 0.19, 0.022, 6, 1)
    }
    private static func brainM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.08, plain: false); func f(_ d: P3) -> Float { let a: Float = 5 * noise(d.x * 3, d.z * 3 + 2), c: Float = 5 * noise(d.z * 3 + 7, d.y * 3); let w: Float = sin(d.x * 17 + a) * sin(d.z * 17 + c); return 0.94 + 0.05 * w }; b.ball(P3(0, 0.05, 0), P3(0.5, 0.42, 0.5), 44, wob: f, shade: { p in let k = f(simd_normalize((p - P3(0, 0.05, 0)) / P3(0.5, 0.42, 0.5))); return (P3(1, 1, 1) * (0.45 + 6.5 * (k - 0.89)), 0.35 + 0.65 * smooth(p.y * 2.4)) })
    }
    private static func kelpM(_ b: inout Build) {
        // alga: balança no desenho
            b.mat = 16; b.gloss = 0.3; b.plain = false; for (i, a) in [Float(0.2), 1.2, 2.3, 3.4, 4.4, 5.4].enumerated() { let bx = P3(cos(a) * 0.06, 0, sin(a) * 0.06), H: Float = 0.7 + 0.3 * hash(Float(i)); var l: [[P3]] = []; for r in 0...16 { let t: Float = Float(r) / 16, t5: Float = t * t * t * t * t, w0: Float = 0.021 * (0.6 + t) * (1 - t5), w: Float = w0 * (1 + 0.16 * sin(t * 25)), tw: Float = a + t * 1.4, off: Float = 0.05 * sin(t * 4 + a); var row: [P3] = []; for e in [Float(-1), 0, 1] { let x: Float = cos(tw) * w * e + off, z: Float = sin(tw) * w * e + 0.012 * (1 - e * e); row.append(bx + P3(x, t * H, z)) }; l.append(row) }; b.grid(l, closed: false, shade: { (p: P3) -> (P3, Float) in let l: Float = 0.5 + 0.7 * p.y; return (P3(l, l, l), 0.4 + 0.6 * p.y) }) }
    }
    private static func starM(_ b: inout Build) {
        b.paint(1, 1, 1, 0.1, plain: false); let R = 40; var g: [[P3]] = []; for i in 0...5 { let t: Float = Float(i) / 5; var row: [P3] = []; for j in 0..<R { let a: Float = Float(j) / Float(R) * 2 * .pi, m: Float = pow(0.5 + 0.5 * cos(a * 5), 1.6), r: Float = 0.23 + 0.27 * m, k: Float = r * (1 - t); row.append(P3(cos(a) * k, 0.11 * sqrt(t) * (0.55 + r), -sin(a) * k)) }; g.append(row) }; b.grid(g, closed: true)
    }
}
