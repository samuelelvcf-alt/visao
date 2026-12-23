import QuartzCore
import simd

/// Como um olho enxerga: foco e centro, já em pontos da tela.
struct EyeLens {
    var f: Float
    var cx: Float
    var cy: Float
}

/// Lugar da janela no quarto. x = direita, y = cima, z = lado que olha para a pessoa.
struct Pose {
    var position: SIMD3<Float>
    var right: SIMD3<Float>
    var up: SIMD3<Float>
    var normal: SIMD3<Float>

    /// Deitado, "em pé" não existe: vale o lado de cima da cabeça.
    static var headUp = SIMD3<Float>(0, 1, 0)

    /// Janela em pé, virada para quem olha.
    static func facing(_ eye: SIMD3<Float>, at p: SIMD3<Float>) -> Pose {
        var n = eye - p
        n = simd_length(n) < 1e-4 ? SIMD3(0, 0, 1) : simd_normalize(n)
        var r = simd_cross(abs(n.y) > 0.75 ? headUp : SIMD3<Float>(0, 1, 0), n)
        r = simd_length(r) < 1e-3 ? SIMD3(1, 0, 0) : simd_normalize(r)
        return Pose(position: p, right: r, up: simd_normalize(simd_cross(n, r)), normal: n)
    }

    func distance(to p: SIMD3<Float>) -> Float { simd_dot(p - position, normal) }

    /// Onde o raio bate na janela, em metros a partir do centro (x direita, y cima).
    func hit(origin o: SIMD3<Float>, direction d: SIMD3<Float>) -> SIMD2<Float>? {
        let k = simd_dot(d, normal)
        guard k < -1e-4 else { return nil }
        let t = simd_dot(position - o, normal) / k
        guard t > 0 else { return nil }
        let q = o + d * t - position
        return SIMD2(simd_dot(q, right), simd_dot(q, up))
    }
}

extension simd_float4 { var xyz: SIMD3<Float> { SIMD3(x, y, z) } }

enum Projection {
    /// Matriz que desenha a janela na tela com perspectiva real. nil = atrás da pessoa.
    static func transform(pose: Pose, metersPerPoint s: Float, size: CGSize,
                          camera: simd_float4x4, eyeOffset: Float, lens: EyeLens) -> CATransform3D? {
        let eye = camera.columns.3.xyz + camera.columns.0.xyz * eyeOffset
        let cr = camera.columns.0.xyz, cu = camera.columns.1.xyz, cb = camera.columns.2.xyz
        func toEye(_ v: SIMD3<Float>) -> SIMD3<Float> { SIMD3(simd_dot(v, cr), simd_dot(v, cu), simd_dot(v, cb)) }
        func proj(_ v: SIMD3<Float>) -> SIMD3<Float> {
            SIMD3(lens.f * v.x - lens.cx * v.z, -lens.f * v.y - lens.cy * v.z, -v.z)
        }
        let a = proj(toEye(pose.right * s))
        let b = proj(toEye(pose.up * -s))
        let c = proj(toEye(pose.position - eye))
        let hw = Float(size.width) / 2, hh = Float(size.height) / 2
        for (x, y) in [(-hw, -hh), (hw, -hh), (-hw, hh), (hw, hh)] where a.z * x + b.z * y + c.z < 0.05 { return nil }
        let k = 1 / c.z
        var m = CATransform3DIdentity
        m.m11 = CGFloat(a.x * k); m.m12 = CGFloat(a.y * k); m.m14 = CGFloat(a.z * k)
        m.m21 = CGFloat(b.x * k); m.m22 = CGFloat(b.y * k); m.m24 = CGFloat(b.z * k)
        m.m41 = CGFloat(c.x * k); m.m42 = CGFloat(c.y * k); m.m44 = 1
        return m
    }

    static func apply(_ m: CATransform3D, _ p: CGPoint) -> CGPoint {
        let w = m.m14 * p.x + m.m24 * p.y + m.m44
        return CGPoint(x: (m.m11 * p.x + m.m21 * p.y + m.m41) / w, y: (m.m12 * p.x + m.m22 * p.y + m.m42) / w)
    }
}

/// Filtro que segura o tremor parado e solta quando o movimento é rápido (One Euro).
struct OneEuro {
    var minCutoff: Float = 1.4
    var beta: Float = 6
    private var x: SIMD3<Float>?
    private var dx = SIMD3<Float>(repeating: 0)
    private var last: Double = 0

    init(minCutoff: Float = 1.4, beta: Float = 6) { self.minCutoff = minCutoff; self.beta = beta }

    mutating func reset() { x = nil; dx = .zero }

    mutating func filter(_ v: SIMD3<Float>, at t: Double) -> SIMD3<Float> {
        guard let p = x, t > last, t - last < 0.4 else { x = v; dx = .zero; last = t; return v }
        let dt = Float(t - last); last = t
        func alpha(_ c: Float) -> Float { let r = 2 * Float.pi * c * dt; return r / (r + 1) }
        dx += ((v - p) / dt - dx) * alpha(1)
        let out = p + (v - p) * alpha(minCutoff + beta * simd_length(dx))
        x = out
        return out
    }
}

/// Decide quando o dedo "afundou". Só clica com a mão no formato de apontar.
struct PushDetector {
    struct Output { var progress: Float = 0; var clickAt: SIMD2<Float>? }
    private struct Sample { var t: Double; var d: Float; var at: SIMD2<Float>; var side: SIMD3<Float> }

    /// Quanto o dedo precisa afundar, em metros.
    var depth: Float = 0.028
    /// Quanto o dedo pode escorregar de lado durante o clique, em metros.
    var maxSlide: Float = 0.03

    private var history: [Sample] = []
    private var pointingSince: Double?
    private var pressedMin: Float?
    private var pressedAt = 0.0
    private var steadyAt: Double?
    private var rest: Sample?

    var isPressed: Bool { pressedMin != nil }

    mutating func reset() { history = []; pointingSince = nil; pressedMin = nil; steadyAt = nil; rest = nil }

    /// d = distância da ponta do dedo até a janela; at = ponto da janela na mira; side = posição lateral no quarto.
    mutating func update(t: Double, pointing: Bool, distance d: Float, at: SIMD2<Float>, side: SIMD3<Float>) -> Output {
        guard pointing else { reset(); return Output() }
        if pointingSince == nil { pointingSince = t }
        if let low = pressedMin {
            pressedMin = min(low, d)
            // solta quando o dedo volta metade do caminho
            if (d - min(low, d) > depth * 0.45 && t - pressedAt > 0.10) || t - pressedAt > 1.2 {
                pressedMin = nil; history = []; steadyAt = nil
            }
            return Output(progress: 1)
        }
        history.append(Sample(t: t, d: d, at: at, side: side))
        history.removeAll { t - $0.t > 0.6 }
        // só vale empurrão que começa com o dedo parado: levantar a mão até a janela não clica
        let recent = history.filter { t - $0.t <= 0.13 }
        if recent.count >= 3, let a = recent.first, t - a.t > 0.07 {
            let lo = recent.map(\.d).min() ?? d, hi = recent.map(\.d).max() ?? d
            let drift = recent.map { simd_length($0.side - side) }.max() ?? 0
            if hi - lo < 0.013, drift < 0.03 { steadyAt = t; rest = recent.max { $0.d < $1.d } }
        }
        // o ponto de partida é onde o dedo estava parado, nunca o caminho até ali
        guard let s0 = steadyAt, t - s0 < 0.55, let rest else { steadyAt = nil; return Output() }
        let push = rest.d - d
        let slide = simd_length(side - rest.side)
        if push >= depth, slide <= max(maxSlide, push * 1.1), let s = pointingSince, t - s > 0.15 {
            pressedMin = d; pressedAt = t
            return Output(progress: 1, clickAt: rest.at)
        }
        return Output(progress: slide > maxSlide * 2.2 ? 0 : max(0, min(1, push / depth)))
    }
}
