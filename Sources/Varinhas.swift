import Foundation
import simd

/// O que os controles dizem para o jogo neste quadro. 0 = mão esquerda, 1 = direita.
struct PadState {
    var stick = [SIMD2<Float>(0, 0), SIMD2<Float>(0, 0)], fire = [false, false], grip = [false, false]
    var two = false
    /// Qualquer alavanca.
    var any: SIMD2<Float> { simd_length(stick[0]) > simd_length(stick[1]) ? stick[0] : stick[1] }
}
/// Jogo feito para os controles.
protocol PadArena: AnyObject {
    var pad: PadState { get set }
    /// Anda pela alavanca, sem precisar mostrar a mão.
    var usesStick: Bool { get }
    /// Jogando agora? A janela sobe para não tampar.
    var playing: Bool { get }
    /// Onde uma reta bate na sala de verdade: lugar e para que lado a superfície olha.
    var wallRay: ((P3, P3) -> (p: P3, n: P3)?)? { get set }
    /// Tremidinhas nas mãos: lado e força.
    var buzz: [(Int, Float)] { get set }
    func leave()
}
extension PadArena {
    /// Se há uma parede antes do lugar, traz para a frente dela.
    func inside(_ p: P3, eye: P3, room: Float = 0.35) -> P3 {
        let v = p - eye, l = simd_length(v)
        guard l > 0.6, let h = wallRay?(eye, v / l) else { return p }
        let d = simd_length(h.p - eye)
        return d - room < l ? eye + v / l * max(0.75, d - room) : p
    }
}
extension PadArena { var usesStick: Bool { false }; var playing: Bool { true }; func leave() {} }

/// Giro que leva uma direção até outra.
func turn(_ a: P3, to b: P3) -> simd_quatf {
    let c = simd_dot(a, b); if c > 0.99999 { return simd_quatf(ix: 0, iy: 0, iz: 0, r: 1) }
    let x = simd_cross(a, b), l = simd_length(x)
    let axis: P3 = l > 1e-4 ? x / l : simd_normalize(simd_cross(a, abs(a.y) > 0.9 ? P3(1, 0, 0) : P3(0, 1, 0)))
    return simd_quatf(angle: acos(max(-1, min(1, c))), axis: axis)
}
func unit(_ v: P3, _ other: P3 = P3(0, 0, -1)) -> P3 { let l = simd_length(v); return l > 1e-5 ? v / l : other }

/// O que a mão segura: uma lâmina que sai do punho.
struct Wand {
    var on = false, base = P3(0, 0, 0), dir = P3(0, 0.3, -0.95), fire = false, began = false, ended = false
    var oldBase = P3(0, 0, 0), oldDir = P3(0, 0.3, -0.95), fresh = false, step: Float = 0.03
    var tail: [P3] = []
    fileprivate var time = -9.0, lost: Float = 0
}
struct WandPair {
    var w = [Wand(), Wand()]
    var length: Float = 0.46
    mutating func update(_ g: [GameHand], pad: PadState, eye: P3, dt: Float) {
        var mine: [GameHand?] = [nil, nil]
        for h in g.prefix(2) { let s = mine[h.side] == nil ? h.side : 1 - h.side; mine[s] = h }
        for i in 0..<2 {
            w[i].fresh = false
            let was = w[i].fire, now = pad.fire[i] || mine[i]?.pinch != nil
            w[i].fire = now; w[i].began = now && !was; w[i].ended = was && !now
            guard let h = mine[i] else {
                w[i].lost += dt
                if w[i].lost > 0.25 { w[i].on = false; w[i].tail = [] }
                continue
            }
            w[i].lost = 0
            guard h.time != w[i].time else { continue }
            let out = unit(h.position - eye), aim = unit(out * 0.62 + h.lean * 0.80 + P3(0, 0.12, 0)), gap = Float(h.time - w[i].time)
            let jump = !w[i].on || gap > 0.25 || simd_length(h.position - w[i].base) > 0.6
            w[i].oldBase = jump ? h.position : w[i].base; w[i].oldDir = jump ? aim : w[i].dir
            w[i].base = jump ? h.position : w[i].base + (h.position - w[i].base) * 0.85
            w[i].dir = jump ? aim : unit(w[i].dir + (aim - w[i].dir) * 0.7)
            w[i].on = true; w[i].time = h.time; w[i].fresh = !jump; w[i].step = max(0.008, min(0.2, gap))
            if jump { w[i].tail = [] }
            w[i].tail.append(w[i].base + w[i].dir * length); if w[i].tail.count > 7 { w[i].tail.removeFirst() }
        }
    }
    /// Lugar visto do olho, como numa janela.
    static func flat(_ p: P3, _ eye: P3) -> SIMD2<Float> { let v = p - eye, z = max(0.12, -v.z); return SIMD2(v.x / z, v.y / z) }
    /// A lâmina passou por cima do alvo neste quadro? Devolve para que lado ela ia e a velocidade.
    /// Compara no plano da vista: a câmera sabe bem o lado e mal a distância.
    func cuts(_ i: Int, _ target: P3, radius r: Float, eye: P3) -> (dir: SIMD2<Float>, speed: Float)? {
        let a = w[i]
        guard a.on, a.fresh else { return nil }
        let q = Self.flat(target, eye), b0 = Self.flat(a.oldBase, eye), b1 = Self.flat(a.base, eye)
        let t0 = Self.flat(a.oldBase + a.oldDir * length, eye), t1 = Self.flat(a.base + a.dir * length, eye)
        var best: (d: Float, u: Float) = (99, 0)
        for k in 0...8 {
            let f = Float(k) / 8, b = b0 + (b1 - b0) * f, t = t0 + (t1 - t0) * f, s = t - b
            let u = max(0, min(1, simd_dot(q - b, s) / max(simd_dot(s, s), 1e-6))), d = simd_length(b + s * u - q)
            if d < best.d { best = (d, u) }
        }
        guard best.d < r else { return nil }
        let go = (b1 - b0) * (1 - best.u) + (t1 - t0) * best.u, v = simd_length(go) / a.step
        return v > 0.55 ? (go / max(1e-5, simd_length(go)), v) : nil
    }
    /// Folha de luz no cabo de bambu, com o rastro na ponta.
    func items(_ i: Int, tint c: P3) -> [Item] {
        let a = w[i]
        guard a.on else { return [] }
        let q = turn(P3(0, 1, 0), to: a.dir)
        var o = [Item(shape: .tube, p: a.base - a.dir * 0.05, q: q, s: P3(0.020, 0.22, 0.020), tint: SIMD4(0.62, 0.46, 0.22, 1)),
                 Item(shape: .leaf, p: a.base + a.dir * 0.13, q: q, s: P3(0.050, length - 0.13, 0.050), tint: SIMD4(c, 1), ext: SIMD4(0, 0, 0.30, 0))]
        for (k, p) in a.tail.dropLast().enumerated() { let r = 0.005 + 0.0022 * Float(k); o.append(Item(shape: .glow, p: p, s: P3(r, r, r), tint: SIMD4(c, 1), shadow: false)) }
        return o
    }
}
