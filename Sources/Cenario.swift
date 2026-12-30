import Foundation
import simd

/// Os cenários do Vision Dance. Tudo em metros, com o chão em y = 0 e a pessoa no meio.
enum Stage {
    static let names = ["Rua Tropical", "Cidade Neon", "Sertão", "Nuvens Doces", "Palácio"]
    /// Tipo de céu no desenho (5 em diante).
    static func kind(_ s: Int) -> Float { Float(5 + s) }
    static func look(_ s: Int, floor: Float) -> SceneLook {
        var l = SceneLook(); l.kind = kind(s); l.center = P3(0, -floor + 0.8, -3.0); l.radius = 2.7; l.shadow = 0.6; l.exposure = 0.70
        l.sun = simd_normalize(P3(-0.40, 0.95, 0.75))
        switch s {
        case 0: l.sunColor = P3(1.55, 1.25, 1.00); l.sky = P3(0.80, 0.58, 0.78); l.ground = P3(0.52, 0.34, 0.32)
        case 1: l.sunColor = P3(0.95, 0.85, 1.35); l.sky = P3(0.42, 0.34, 0.74); l.ground = P3(0.40, 0.16, 0.42); l.night = 1
        case 2: l.sunColor = P3(1.80, 1.35, 0.85); l.sky = P3(0.66, 0.62, 0.62); l.ground = P3(0.50, 0.34, 0.20)
        case 3: l.sunColor = P3(1.35, 1.22, 1.22); l.sky = P3(0.92, 0.86, 1.02); l.ground = P3(0.72, 0.55, 0.68)
        default: l.sunColor = P3(1.40, 1.15, 0.80); l.sky = P3(0.62, 0.50, 0.48); l.ground = P3(0.44, 0.30, 0.22)
        }
        return l
    }
    static func solids(_ s: Int, floor: Float, pulse: Float, beat: Float) -> [Solid] {
        let r = Root(p: P3(0, -floor, 0))
        return [Solid(key: "danca-chao", version: 1, vertices: { var b = Build(); b.mat = 27; b.gloss = 0.5; let k: Float = 5; for i in -7..<7 { for j in -7..<7 { let x = Float(i) * k, z = Float(j) * k; b.quad(P3(x, 0, z + k), P3(x + k, 0, z + k), P3(x + k, 0, z), P3(x, 0, z)) } }; return b.v }, shadow: false, place: r, ext: SIMD4(pulse, Float(s), beat.rounded(.down), 0)),
                Solid(key: "danca-cen", version: s + 1, vertices: { build(s).v }, shadow: false, place: r)]
    }
    private static func paint(_ b: inout Build, _ c: P3, _ g: Float = 0.12) { b.paint(c.x, c.y, c.z, g) }
    private static func light(_ b: inout Build, _ c: P3) { b.paint(c.x, c.y, c.z, 0, plain: true, mat: 3) }
    static func build(_ s: Int) -> Build { var b = Build(); switch s { case 0: tropical(&b); case 1: neon(&b); case 2: sertao(&b); case 3: candy(&b); default: palace(&b) }; return b }

    // MARK: rua tropical
    private static func palm(_ b: inout Build, _ x: Float, _ z: Float, _ h: Float, _ lean: Float, _ sd: Float) {
        func at(_ t: Float) -> P3 { P3(x + lean * t * t, h * t, z) }
        for i in 0..<9 { let t = Float(i) / 9, u = Float(i + 1) / 9; paint(&b, i % 2 == 0 ? P3(0.46, 0.27, 0.17) : P3(0.40, 0.22, 0.14), 0.05); b.pipe(at(t), at(u), 0.17 - 0.06 * t, 0.15 - 0.06 * u, 9, caps: false) }
        let top = at(1)
        for k in 0..<11 {
            let a = Float(k) / 11 * 2 * .pi + sd, d = P3(cos(a), 0, sin(a)), w = P3(-d.z, 0, d.x), L: Float = 2.3 + 0.5 * hash(sd + Float(k)), up: Float = 0.5 + 0.6 * hash(Float(k) * 3 + sd)
            func c(_ u: Float) -> P3 { top + d * (L * u) + P3(0, up * u * 1.6 - 2.5 * u * u, 0) }
            for i in 1..<13 {
                let u = Float(i) / 13, q = 0.60 * sin(.pi * min(1, u + 0.10)), g: Float = 0.75 + 0.45 * u
                paint(&b, P3(0.10, 0.50, 0.20) * g, 0.25)
                for r in [Float(-1), 1] { let p = c(u - 0.055), e = c(u + 0.02), t = c(u) + w * (r * q) + d * 0.26 - P3(0, 0.24 * q + 0.08, 0); r > 0 ? b.quad(p, e, t, t) : b.quad(e, p, t, t) }
            }
        }
        paint(&b, P3(0.42, 0.25, 0.10)); for k in 0..<3 { let a = Float(k) * 2.1 + sd; b.ball(top + P3(cos(a) * 0.17, -0.16, sin(a) * 0.17), P3(0.12, 0.13, 0.12), 9) }
    }
    private static func house(_ b: inout Build, x: Float, z: Float, side s: Float, h: Float, wall: P3, shut: P3, _ sd: Float) {
        // s = lado da rua: a frente da casa olha para o meio
        let f = x - s * 1.4
        paint(&b, wall, 0.04); b.box(P3(x, h / 2, z), P3(1.4, h / 2, 1.78)); paint(&b, P3(0.97, 0.93, 0.88)); b.box(P3(x - s * 0.05, h + 0.09, z), P3(1.52, 0.10, 1.88)); b.box(P3(f - s * 0.03, 0.16, z), P3(0.05, 0.16, 1.80))
        for (fl, y) in [Float(1.32), 3.42].enumerated() where y + 0.8 < h { for q in 0..<2 {
            let w = z - 0.86 + Float(q) * 1.72, on = hash(sd * 3.1 + Float(fl * 2 + q)) < 0.72
            paint(&b, P3(0.97, 0.93, 0.88)); b.box(P3(f - s * 0.02, y, w), P3(0.05, 0.76, 0.46))
            if on { light(&b, P3(1, 0.80, 0.42)) } else { paint(&b, P3(0.22, 0.12, 0.16), 0.5) }; b.box(P3(f - s * 0.05, y, w), P3(0.035, 0.66, 0.36))
            paint(&b, P3(0.97, 0.93, 0.88)); b.box(P3(f - s * 0.07, y, w), P3(0.03, 0.66, 0.022)); b.box(P3(f - s * 0.07, y + 0.12, w), P3(0.03, 0.022, 0.36))
            for r in [Float(-1), 1] { paint(&b, shut, 0.15); b.box(P3(f - s * 0.07, y, w + r * 0.60), P3(0.03, 0.70, 0.17)); paint(&b, shut * 0.72); for g in 0..<6 { b.box(P3(f - s * 0.102, y - 0.52 + Float(g) * 0.21, w + r * 0.60), P3(0.008, 0.022, 0.13)) } }
        } }
        guard h > 4.2 else { return }
        paint(&b, P3(0.97, 0.93, 0.88)); b.box(P3(f - s * 0.42, 2.44, z), P3(0.45, 0.045, 1.60)); b.box(P3(f - s * 0.84, 3.16, z), P3(0.03, 0.03, 1.60))
        for g in 0..<13 { b.box(P3(f - s * 0.84, 2.80, z - 1.56 + Float(g) * 0.26), P3(0.016, 0.34, 0.016)) }
        // vasinhos na varanda
        for g in 0..<3 { let p = P3(f - s * 0.62, 2.60, z - 1.1 + Float(g) * 1.1); paint(&b, P3(0.72, 0.32, 0.18)); b.pipe(p - P3(0, 0.12, 0), p + P3(0, 0.08, 0), 0.09, 0.12, 9); paint(&b, P3(0.14, 0.52, 0.20)); b.ball(p + P3(0, 0.20, 0), P3(0.17, 0.15, 0.17), 9); paint(&b, g % 2 == 0 ? P3(1, 0.25, 0.45) : P3(1, 0.75, 0.15)); for q in 0..<6 { let a = Float(q) * 1.05; b.ball(p + P3(cos(a) * 0.14, 0.27, sin(a) * 0.14), P3(0.045, 0.04, 0.045), 6) } }
    }
    private static func tropical(_ b: inout Build) {
        let c = [P3(1, 0.50, 0.22), P3(0.98, 0.30, 0.50), P3(0.18, 0.70, 0.74), P3(1, 0.80, 0.26), P3(0.58, 0.36, 0.82), P3(0.42, 0.76, 0.42)]
        for s in [Float(-1), 1] { for k in 0..<8 { let i = k * 2 + (s > 0 ? 3 : 0), z = 7.0 - Float(k) * 3.75; house(&b, x: s * (7.1 + 0.15 * hash(Float(i))), z: z, side: s, h: 4.4 + 1.6 * hash(Float(i) * 1.7 + 2), wall: c[i % 6], shut: c[(i + 2) % 6], Float(i)) } }
        for (i, p) in [(Float(-4.5), Float(-5.2), Float(5.4), Float(0.8)), (4.6, -6.2, 5.9, -0.9), (-4.2, -12, 6.4, 0.6), (4.2, -13.5, 5.9, -0.5), (-4.7, 1.5, 5.6, 0.7), (4.7, 2.5, 5.8, -0.6)].enumerated() { palm(&b, p.0, p.1, p.2, p.3, Float(i) * 1.3 + 0.4) }
        // muro da praia lá no fundo
        paint(&b, P3(0.97, 0.90, 0.82)); b.box(P3(0, 0.32, -21), P3(9, 0.32, 0.25)); for k in -8...8 { b.ball(P3(Float(k) * 1.1, 0.74, -21), P3(0.13, 0.13, 0.13), 8) }
        // fios do varal de luzes
        paint(&b, P3(0.15, 0.10, 0.14)); for r in 0..<4 { for i in 0..<18 { b.pipe(string(r, Float(i) / 18), string(r, Float(i + 1) / 18), 0.010, 0.010, 4, caps: false) } }
    }
    private static func string(_ r: Int, _ u: Float) -> P3 { P3(-5.6 + 11.2 * u, 5.0 - 1.2 * sin(.pi * u), -4.4 - Float(r) * 3.0) }

    // MARK: cidade neon
    private static func neon(_ b: inout Build) {
        let c = [P3(1, 0.20, 0.62), P3(0.15, 0.85, 1), P3(1, 0.72, 0.10), P3(0.55, 0.30, 1), P3(0.20, 1, 0.55)]
        // moldura de néon nas esquinas dos prédios e placas inventadas
        for (i, t) in towers.enumerated() {
            let g = c[i % 5], s: Float = t.p.x < 0 ? -1 : 1, x = t.p.x - s * (t.s.x / 2 + 0.03), z0 = t.p.z - t.s.z / 2, z1 = t.p.z + t.s.z / 2
            paint(&b, P3(0.10, 0.07, 0.20) * (0.8 + 0.5 * hash(Float(i) * 3.3)), 0.5); b.box(P3(t.p.x, t.s.y / 2, t.p.z), t.s * 0.5)
            // janelas: na frente da rua e no lado que se vê
            let rows = Int((t.s.y - 3.4) / 0.95)
            for r in 0..<max(1, rows) { for q in 0..<4 { let h = hash(Float(i * 131 + r * 7 + q)), y = 3.75 + Float(r) * 0.95, w = t.p.z - 1.26 + Float(q) * 0.84
                if h < 0.55 { light(&b, h < 0.16 ? P3(0.40, 0.78, 1) : h < 0.24 ? P3(1, 0.45, 0.75) : P3(1, 0.78, 0.45) * (0.6 + h)) } else { paint(&b, P3(0.05, 0.05, 0.13), 0.9) }
                b.box(P3(x + s * 0.02, y, w), P3(0.02, 0.32, 0.30)); b.box(P3(t.p.x - 1.2 + Float(q) * 0.8, y, z1 + 0.01), P3(0.27, 0.32, 0.02)) } }
            // vitrine
            light(&b, c[(i + 3) % 5] * 0.55 + P3(0.25, 0.22, 0.30)); b.box(P3(x + s * 0.02, 1.45, t.p.z), P3(0.02, 1.05, 1.45)); paint(&b, P3(0.05, 0.04, 0.10), 0.5); for q in 0..<4 { b.box(P3(x, 1.45, t.p.z - 1.45 + Float(q) * 0.966), P3(0.03, 1.08, 0.035)) }; for q in 0..<3 { let u = P3(x - s * 0.01, 1.0, t.p.z - 0.95 + Float(q) * 0.95); b.box(u, P3(0.02, 0.55, 0.12)); b.ball(u + P3(0, 0.72, 0), P3(0.03, 0.13, 0.11), 8) }
            light(&b, g); for z in [z0, z1] { b.box(P3(x, t.s.y / 2, z), P3(0.035, t.s.y / 2, 0.035)) }; b.box(P3(x, t.s.y, t.p.z), P3(0.035, 0.035, t.s.z / 2)); b.box(P3(x, 3.1, t.p.z), P3(0.03, 0.03, t.s.z / 2 - 0.1))
            // placa: retângulo com desenho
            let y: Float = 4.4 + 1.6 * hash(Float(i)), q = P3(x - s * 0.55, y, t.p.z + 0.5); paint(&b, P3(0.06, 0.04, 0.12), 0.6); b.box(q, P3(0.50, 0.95, 0.07)); light(&b, c[(i + 2) % 5])
            for e in [Float(-1), 1] { b.box(q + P3(e * 0.50, 0, 0), P3(0.03, 0.95, 0.09)); b.box(q + P3(0, e * 0.95, 0), P3(0.50, 0.03, 0.09)) }
            light(&b, c[(i + 1) % 5])
            switch i % 3 {
            case 0: for k in 0..<12 { let a = Float(k) / 12 * 2 * .pi, a2 = Float(k + 1) / 12 * 2 * .pi; b.pipe(q + P3(cos(a) * 0.30, sin(a) * 0.30 + 0.35, 0.10), q + P3(cos(a2) * 0.30, sin(a2) * 0.30 + 0.35, 0.10), 0.022, 0.022, 6) }; for k in 0..<3 { b.box(q + P3(0, -0.25 - Float(k) * 0.20, 0.09), P3(0.32 - Float(k) * 0.07, 0.028, 0.02)) }
            case 1: b.pipe(q + P3(-0.10, -0.35, 0.10), q + P3(-0.10, 0.50, 0.10), 0.024, 0.024, 6); b.pipe(q + P3(0.25, -0.20, 0.10), q + P3(0.25, 0.62, 0.10), 0.024, 0.024, 6); b.pipe(q + P3(-0.10, 0.50, 0.10), q + P3(0.25, 0.62, 0.10), 0.04, 0.04, 6); b.ball(q + P3(-0.20, -0.38, 0.10), P3(0.13, 0.10, 0.04), 10); b.ball(q + P3(0.15, -0.23, 0.10), P3(0.13, 0.10, 0.04), 10)
            default: for k in 0..<5 { let a = Float(k) / 5 * 2 * .pi + .pi / 2, a2 = a + 4 * .pi / 5; b.pipe(q + P3(cos(a) * 0.36, sin(a) * 0.36 + 0.2, 0.10), q + P3(cos(a2) * 0.36, sin(a2) * 0.36 + 0.2, 0.10), 0.022, 0.022, 6) }
            }
        }
        // arcos de luz sobre a rua
        for k in 0..<4 { let z = -5.5 - Float(k) * 4.2, r: Float = 4.6; light(&b, c[k % 5]); for i in 0..<20 { let a = Float(i) / 20 * .pi, e = Float(i + 1) / 20 * .pi; b.pipe(P3(cos(a) * r, sin(a) * r * 1.05, z), P3(cos(e) * r, sin(e) * r * 1.05, z), 0.05, 0.05, 6, caps: false) } }
    }
    private static let towers: [(p: P3, s: P3)] = {
        var o: [(p: P3, s: P3)] = []
        for s in [Float(-1), 1] { for k in 0..<7 { let i = Float(k) + (s > 0 ? 20 : 0), w: Float = 3.4; o.append((P3(s * (7.4 + 0.5 * hash(i)), 0, 6 - Float(k) * 4.1), P3(w, 9 + 11 * hash(i * 1.9 + 1), 3.6))) } }
        return o
    }()

    // MARK: sertão
    private static func cactus(_ b: inout Build, _ x: Float, _ z: Float, _ h: Float, _ sd: Float) {
        paint(&b, P3(0.30, 0.48, 0.22), 0.08)
        func arm(_ a: P3, _ c: P3, _ r: Float) { b.pipe(a, c, r, r * 0.92, 9); b.ball(c, P3(r, r, r) * 0.93, 9) }
        arm(P3(x, 0, z), P3(x, h, z), 0.13)
        for k in 0..<4 { let a = Float(k) * 1.7 + sd, y = h * (0.35 + 0.11 * Float(k)), d = P3(cos(a), 0, sin(a)) * (0.42 + 0.1 * hash(sd + Float(k))), e = P3(x, y, z) + d + P3(0, 0.12, 0); arm(P3(x, y, z), e, 0.09); arm(e, e + P3(0, h * (0.30 + 0.25 * hash(Float(k) + sd * 2)), 0), 0.09) }
        paint(&b, P3(1, 0.45, 0.50)); b.ball(P3(x, h + 0.14, z), P3(0.06, 0.05, 0.06), 7)
    }
    private static func sertao(_ b: inout Build) {
        let c = [P3(0.86, 0.62, 0.40), P3(0.55, 0.72, 0.76), P3(0.93, 0.82, 0.60), P3(0.80, 0.42, 0.30), P3(0.70, 0.76, 0.52)], wood = P3(0.42, 0.26, 0.15)
        for s in [Float(-1), 1] { for k in 0..<5 {
            let i = Float(k) + (s > 0 ? 9 : 0), z = 5.5 - Float(k) * 4.6, x = s * 7.4, h: Float = 3.0 + 0.9 * hash(i * 1.3), f = x - s * 1.7, w = c[(k * 2 + (s > 0 ? 1 : 0)) % 5]
            paint(&b, w, 0.03); b.box(P3(x, h / 2, z), P3(1.7, h / 2, 1.95)); b.box(P3(f + s * 0.12, h + 0.35, z), P3(0.12, 0.38, 2.0)); paint(&b, w * 0.75); b.box(P3(f + s * 0.10, h + 0.76, z), P3(0.17, 0.05, 2.08)); b.box(P3(f - s * 0.02, 0.22, z), P3(0.04, 0.22, 1.97))
            // porta e janelas de madeira
            paint(&b, wood); b.box(P3(f - s * 0.02, 1.05, z), P3(0.05, 1.05, 0.48)); paint(&b, P3(0.16, 0.36, 0.46)); for q in [Float(-1), 1] { b.box(P3(f - s * 0.05, 1.03, z + q * 0.215), P3(0.04, 0.98, 0.20)) }
            for q in [Float(-1), 1] { paint(&b, P3(0.95, 0.90, 0.80)); b.box(P3(f - s * 0.02, 1.45, z + q * 1.22), P3(0.04, 0.50, 0.40)); if hash(i * 5 + q) < 0.55 { light(&b, P3(1, 0.72, 0.32)) } else { paint(&b, P3(0.16, 0.36, 0.46)) }; b.box(P3(f - s * 0.04, 1.45, z + q * 1.22), P3(0.04, 0.42, 0.32)); paint(&b, wood); b.box(P3(f - s * 0.09, 1.45, z + q * 1.22), P3(0.012, 0.42, 0.02)); b.box(P3(f - s * 0.09, 1.45, z + q * 1.22), P3(0.012, 0.02, 0.32)) }
            // alpendre
            if k % 2 == 0 { paint(&b, wood * 1.15); b.box(P3(f - s * 0.80, 2.50, z), P3(0.86, 0.05, 1.9)); for q in [Float(-1), 0, 1] { b.pipe(P3(f - s * 1.55, 0, z + q * 1.75), P3(f - s * 1.55, 2.5, z + q * 1.75), 0.06, 0.055, 8) }; paint(&b, P3(0.50, 0.33, 0.20)); b.box(P3(f - s * 0.80, 0.07, z), P3(0.85, 0.07, 1.9)); paint(&b, wood); b.box(P3(f - s * 0.45, 0.48, z + 1.1), P3(0.20, 0.035, 0.55)); for q in [Float(-1), 1] { b.box(P3(f - s * 0.45, 0.28, z + 1.1 + q * 0.45), P3(0.17, 0.20, 0.03)) } }
        } }
        // igrejinha no fim da rua
        paint(&b, P3(0.98, 0.95, 0.88), 0.04); b.box(P3(0, 2.0, -21), P3(2.3, 2.0, 2.2)); b.box(P3(0, 3.9, -19.1), P3(1.05, 3.9, 0.7)); paint(&b, P3(0.22, 0.46, 0.68)); for q in [Float(-1), 1] { b.box(P3(q * 1.06, 3.9, -18.42), P3(0.10, 3.9, 0.06)) }; b.box(P3(0, 7.85, -19.1), P3(1.2, 0.10, 0.85)); paint(&b, P3(0.72, 0.34, 0.22)); b.pipe(P3(0, 7.9, -19.1), P3(0, 9.7, -19.1), 1.15, 0.02, 4)
        paint(&b, P3(0.98, 0.95, 0.88)); b.box(P3(0, 10.2, -19.1), P3(0.05, 0.55, 0.05)); b.box(P3(0, 10.35, -19.1), P3(0.30, 0.05, 0.05)); paint(&b, wood); b.box(P3(0, 1.1, -18.36), P3(0.55, 1.1, 0.05)); light(&b, P3(1, 0.76, 0.36)); b.box(P3(0, 5.9, -18.38), P3(0.36, 0.60, 0.04)); b.ball(P3(0, 6.5, -18.40), P3(0.36, 0.36, 0.04), 14)
        // caixa d'água, mandacarus, cerca e roda de carroça
        paint(&b, wood); for x in [Float(-1), 1] { for z in [Float(-1), 1] { b.pipe(P3(-4.6 + x * 0.75, 0, -14.4 + z * 0.75), P3(-4.6 + x * 0.55, 4.2, -14.4 + z * 0.55), 0.09, 0.08, 7) } }; paint(&b, P3(0.60, 0.40, 0.26)); b.pipe(P3(-4.6, 4.2, -14.4), P3(-4.6, 6.0, -14.4), 1.05, 1.05, 18); paint(&b, P3(0.45, 0.20, 0.14)); b.pipe(P3(-4.6, 6.0, -14.4), P3(-4.6, 6.8, -14.4), 1.2, 0.05, 18)
        for (i, q) in [(Float(-4.9), Float(-6.4), Float(2.2)), (4.7, -8.4, 2.7), (4.9, -2.6, 1.9), (-5.0, 1.8, 2.2), (4.4, -15.6, 3.1), (-4.4, -10.2, 1.7)].enumerated() { cactus(&b, q.0, q.1, q.2, Float(i) * 1.1) }
        paint(&b, P3(0.52, 0.36, 0.23)); for s in [Float(-1), 1] { for k in 0..<5 { let z = -16.2 + Float(k) * 0.02, x = s * (2.9 + Float(k) * 0.95); b.box(P3(x, 0.55, z), P3(0.06, 0.55, 0.06)) }; for y in [Float(0.42), 0.88] { b.box(P3(s * 4.8, y, -16.15), P3(2.0, 0.05, 0.03)) } }
        // fogueirinha de luz: lampiões
        for (x, z) in [(Float(-3.6), Float(-4.6)), (3.6, -4.6), (-3.6, -10), (3.6, -11)] { paint(&b, P3(0.20, 0.13, 0.09)); b.pipe(P3(x, 0, z), P3(x, 2.6, z), 0.05, 0.04, 8); b.box(P3(x, 2.64, z), P3(0.14, 0.03, 0.14)); b.box(P3(x, 3.02, z), P3(0.16, 0.03, 0.16)); light(&b, P3(1, 0.74, 0.30)); b.box(P3(x, 2.83, z), P3(0.10, 0.16, 0.10)) }
    }

    // MARK: nuvens doces
    private static func candy(_ b: inout Build) {
        let c = [P3(1, 0.55, 0.72), P3(0.55, 0.82, 1), P3(1, 0.86, 0.45), P3(0.70, 0.92, 0.68), P3(0.80, 0.66, 1)]
        for k in 0..<26 { let a = Float(k) / 26 * 2 * .pi + 0.1, r: Float = 8.5 + 5 * hash(Float(k) * 2.3), y: Float = -0.2 + 1.2 * hash(Float(k)), q = P3(cos(a) * r, y, sin(a) * r)
            for j in 0..<6 { let u = hash(Float(k * 7 + j)), t = hash(Float(k * 5 + j) + 0.5), z: Float = 0.8 + 0.8 * hash(Float(k + j * 3)); paint(&b, P3(1, 0.96, 0.99) * (0.93 + 0.07 * t), 0.02); b.ball(q + P3((u - 0.5) * 3.2, t * 0.9, (hash(u * 31) - 0.5) * 1.8), P3(z, z * 0.78, z), 13) } }
        // pirulitos
        for (i, p) in [(Float(-4.2), Float(-5.6), Float(3.2)), (4.3, -6.4, 3.8), (-3.4, -10.5, 4.6), (3.6, -11.2, 4.1), (-5.6, -1.4, 3.0), (5.7, -0.6, 3.4), (0.2, -15, 5.6)].enumerated() {
            paint(&b, P3(1, 0.98, 0.98), 0.4); b.pipe(P3(p.0, 0, p.1), P3(p.0, p.2, p.1), 0.07, 0.07, 9); let R: Float = 0.85 + 0.25 * hash(Float(i))
            for k in 0..<6 { let q = 1 - Float(k) / 6; paint(&b, k % 2 == 0 ? c[i % 5] : P3(1, 1, 1), 0.65); b.pipe(P3(p.0, p.2 + R * 0.8, p.1 - 0.12 - 0.004 * Float(k)), P3(p.0, p.2 + R * 0.8, p.1 + 0.12 + 0.012 * Float(k)), R * q, R * q, 34) }
        }
        // bengalas listradas em arco e balões
        for s in [Float(-1), 1] { for z in [Float(-4.6), -8.4] { var last = P3(s * 3.3, 0, z); for k in 1...22 { let t = Float(k) / 22, p = t < 0.72 ? P3(s * 3.3, t / 0.72 * 2.9, z) : P3(s * (3.3 + 0.42 - 0.42 * cos((t - 0.72) / 0.28 * .pi)), 2.9 + 0.42 * sin((t - 0.72) / 0.28 * .pi), z); paint(&b, k % 2 == 0 ? P3(1, 0.32, 0.48) : P3(1, 1, 1), 0.6); b.pipe(last, p, 0.105, 0.105, 11); last = p } } }
        for k in 0..<12 { let a = Float(k) / 12 * 2 * .pi + 0.3, r: Float = 6.4 + 3 * hash(Float(k) + 9), p = P3(cos(a) * r, 3.6 + 2.6 * hash(Float(k) * 4), sin(a) * r); paint(&b, c[k % 5], 0.75); b.ball(p, P3(0.42, 0.52, 0.42), 18); paint(&b, P3(1, 1, 1)); b.pipe(p - P3(0, 0.55, 0), p - P3(0, 1.9, 0), 0.008, 0.008, 4) }
        // arco-íris
        for (i, q) in [P3(1, 0.42, 0.45), P3(1, 0.68, 0.36), P3(1, 0.90, 0.45), P3(0.55, 0.88, 0.55), P3(0.45, 0.75, 1), P3(0.72, 0.58, 1)].enumerated() { paint(&b, q, 0.3); let r: Float = 9.6 - Float(i) * 0.42; for k in 0..<30 { let a = Float(k) / 30 * .pi, e = Float(k + 1) / 30 * .pi; b.pipe(P3(cos(a) * r, sin(a) * r, -17), P3(cos(e) * r, sin(e) * r, -17), 0.22, 0.22, 8, caps: false) } }
    }

    // MARK: palácio
    private static func palace(_ b: inout Build) {
        let wall = P3(0.93, 0.84, 0.70), gold = P3(0.95, 0.70, 0.24), red = P3(0.68, 0.07, 0.12), W: Float = 8.5, H: Float = 8.0
        func pane(_ c: P3, _ along: P3, _ n: P3) { // janela alta em arco com cortina
            let u = P3(0, 1, 0); func bx(_ o: P3, _ h: SIMD3<Float>) { let q = c + along * o.x + u * o.y + n * o.z; let e = P3(abs(along.x) * h.x + abs(n.x) * h.z, h.y, abs(along.z) * h.x + abs(n.z) * h.z); b.box(q, e) }
            paint(&b, gold, 0.6); bx(P3(0, 3.0, 0.03), P3(1.12, 2.5, 0.06)); paint(&b, P3(0.10, 0.16, 0.42), 0.9); bx(P3(0, 3.0, 0.08), P3(0.98, 2.36, 0.04)); light(&b, P3(0.32, 0.44, 0.85)); bx(P3(0, 3.6, 0.10), P3(0.94, 1.6, 0.03)); paint(&b, gold, 0.6); for x in [Float(-0.33), 0.33] { bx(P3(x, 3.0, 0.14), P3(0.025, 2.36, 0.02)) }; for y in [Float(1.6), 2.6, 3.6, 4.6] { bx(P3(0, y, 0.14), P3(0.98, 0.022, 0.02)) }
            for s in [Float(-1), 1] { for k in 0..<7 { let t = Float(k) / 6; paint(&b, red * (k % 2 == 0 ? 1.0 : 0.80), 0.15); let x = s * (0.72 + 0.62 * t); b.pipe(c + along * x + u * 0.05 + n * 0.24, c + along * (s * (0.30 + 1.05 * t)) + u * 5.75 + n * 0.24, 0.085, 0.085, 8) } }
            paint(&b, red); bx(P3(0, 5.75, 0.22), P3(1.5, 0.28, 0.14)); paint(&b, gold, 0.6); bx(P3(0, 5.47, 0.24), P3(1.5, 0.045, 0.15))
        }
        paint(&b, wall, 0.06); b.box(P3(-W - 0.2, H / 2, -6), P3(0.2, H / 2, 15)); b.box(P3(W + 0.2, H / 2, -6), P3(0.2, H / 2, 15)); b.box(P3(0, H / 2, -20.2), P3(W, H / 2, 0.2)); b.box(P3(0, H / 2, 9.2), P3(W, H / 2, 0.2))
        paint(&b, P3(0.98, 0.93, 0.82)); b.box(P3(0, H + 0.15, -6), P3(W + 0.4, 0.15, 15)); paint(&b, gold, 0.6); for s in [Float(-1), 1] { b.box(P3(s * (W - 0.05), H - 0.12, -6), P3(0.08, 0.12, 15)); b.box(P3(s * (W - 0.04), 0.35, -6), P3(0.06, 0.04, 15)) }; b.box(P3(0, H - 0.12, -19.95), P3(W, 0.12, 0.08))
        for k in 0..<7 { let z = 6.5 - Float(k) * 4.2; for s in [Float(-1), 1] { pane(P3(s * W, 0, z), P3(0, 0, 1), P3(-s, 0, 0)) } }
        for x in [Float(-5), 0, 5] { pane(P3(x, 0, -20), P3(1, 0, 0), P3(0, 0, 1)) }
        // colunas
        for k in 0..<7 { let z = 4.4 - Float(k) * 4.2; for s in [Float(-1), 1] { let x = s * 6.4; paint(&b, P3(0.97, 0.94, 0.90), 0.45); b.lathe([SIMD2(0.36, 0.45), SIMD2(0.34, 0.6), SIMD2(0.32, 4), SIMD2(0.28, 7.2)], 20, at: P3(x, 0, z), wob: { a, _ in 1 + 0.025 * sin(a * 12) }); paint(&b, gold, 0.65); b.lathe([SIMD2(0.001, 0.0), SIMD2(0.48, 0.0), SIMD2(0.48, 0.22), SIMD2(0.42, 0.28), SIMD2(0.40, 0.46), SIMD2(0.34, 0.50)], 18, at: P3(x, 0, z)); b.lathe([SIMD2(0.28, 7.15), SIMD2(0.40, 7.35), SIMD2(0.46, 7.7), SIMD2(0.56, 7.8), SIMD2(0.56, 8.0)], 18, at: P3(x, 0, z)) } }
        // lustres
        for z in [Float(-5), -12] { paint(&b, gold, 0.8); b.pipe(P3(0, 8, z), P3(0, 6.2, z), 0.03, 0.03, 6); for (r, y, n) in [(Float(1.25), Float(5.4), 14), (0.8, 5.9, 9)] { for k in 0..<28 { let a = Float(k) / 28 * 2 * .pi, e = Float(k + 1) / 28 * 2 * .pi; paint(&b, gold, 0.8); b.pipe(P3(cos(a) * r, y, z + sin(a) * r), P3(cos(e) * r, y, z + sin(e) * r), 0.035, 0.035, 6, caps: false) }; for k in 0..<n { let a = Float(k) / Float(n) * 2 * .pi, p = P3(cos(a) * r, y, z + sin(a) * r); paint(&b, P3(1, 0.97, 0.90)); b.pipe(p, p + P3(0, 0.18, 0), 0.03, 0.03, 7); light(&b, P3(1, 0.88, 0.58)); b.ball(p + P3(0, 0.25, 0), P3(0.045, 0.075, 0.045), 8); paint(&b, gold, 0.8); b.pipe(p, P3(0, 6.3, z), 0.012, 0.012, 4); paint(&b, P3(0.86, 0.93, 1), 1); b.ball(p - P3(0, 0.12, 0), P3(0.035, 0.07, 0.035), 6) } } }
    }

    /// O que se mexe: luzes que piscam na batida.
    static func items(_ s: Int, floor: Float, time: Float, pulse: Float, beat: Float) -> [Item] {
        var o: [Item] = []; let g = P3(0, -floor, 0), n = Int(beat.rounded(.down)) + 4000
        func glow(_ p: P3, _ r: Float, _ c: P3) { o.append(Item(shape: .glow, p: g + p, s: P3(r, r, r), tint: SIMD4(c, 1), shadow: false)) }
        switch s {
        case 0:
            let c = [P3(1, 0.78, 0.30), P3(1, 0.36, 0.55), P3(0.30, 0.85, 1)]
            for r in 0..<4 { for i in 1..<18 { let on: Float = (i + n + r) % 3 == 0 ? 1 : 0.55; glow(string(r, Float(i) / 18) - P3(0, 0.07, 0), 0.10 + 0.035 * on * pulse, c[(i + r) % 3] * (0.55 + 0.45 * on)) } }
        case 1:
            let c = [P3(1, 0.20, 0.62), P3(0.15, 0.85, 1), P3(1, 0.72, 0.10)]
            for k in 0..<4 { for i in 1..<16 { let a = Float(i) / 16 * .pi, on = (i + n) % 4 == 0; glow(P3(cos(a) * 4.6, sin(a) * 4.83, -5.4 - Float(k) * 4.2), on ? 0.16 + 0.08 * pulse : 0.09, on ? P3(1, 1, 1) : c[(k + i) % 3]) } }
        case 2:
            // bandeirinhas e poeira dourada
            let c = [P3(0.92, 0.22, 0.20), P3(0.98, 0.76, 0.16), P3(0.16, 0.52, 0.78), P3(0.22, 0.62, 0.32), P3(0.95, 0.92, 0.85)]
            for r in 0..<4 { for i in 1..<20 { let u = Float(i) / 20, p = P3(-5.5 + 11 * u, 4.6 - 1.1 * sin(.pi * u), -4.2 - Float(r) * 3.1); o.append(Item(shape: .box, p: g + p - P3(0, 0.30, 0), q: simd_quatf(angle: 0.25 * sin(time * 2 + Float(i + r * 3)), axis: P3(1, 0, 0)), s: P3(0.24, 0.30, 0.012), tint: SIMD4(c[(i + r) % 5] * (1 + 0.25 * pulse), 1), shadow: false)) } }
            for i in 0..<16 { let k = Float(i), y = (time * (0.05 + 0.04 * hash(k)) + hash(k * 3)).truncatingRemainder(dividingBy: 1); glow(P3(9 * (hash(k * 5) - 0.5) + 0.3 * sin(time * 0.5 + k), 0.3 + 3.2 * y, -2.6 - 7 * hash(k * 7)), 0.018, P3(1, 0.82, 0.48)) }
        case 3:
            let c = [P3(1, 0.65, 0.80), P3(0.62, 0.86, 1), P3(1, 0.92, 0.60), P3(0.85, 0.72, 1)]
            for i in 0..<34 { let k = Float(i), y = (time * (0.06 + 0.05 * hash(k)) + hash(k * 3)).truncatingRemainder(dividingBy: 1), r: Float = 0.05 + 0.05 * hash(k * 9); glow(P3(12 * (hash(k * 5) - 0.5) + 0.4 * sin(time * 0.6 + k), 0.2 + 6 * y, -2.8 - 9 * hash(k * 7)), r * (1 + 0.4 * pulse), c[i % 4]) }
        default:
            for i in 0..<18 { let k = Float(i), y = (time * (0.04 + 0.03 * hash(k)) + hash(k * 3)).truncatingRemainder(dividingBy: 1); glow(P3(10 * (hash(k * 5) - 0.5), 5.4 - 5 * y, -3 - 11 * hash(k * 7)), 0.022 + 0.012 * pulse, P3(1, 0.86, 0.50)) }
        }
        return o
    }
}
