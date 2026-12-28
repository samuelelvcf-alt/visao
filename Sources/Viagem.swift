import Foundation
import simd

/// Trava para carro em movimento: usa só o giro do iPhone (o carro andando não conta)
/// e, quando o carro faz uma curva, gira as janelas junto com ele.
struct CarLock {
    /// Quanto o carro já girou, em radianos.
    private(set) var turned: Float = 0
    private var last: Float?, rate: Float = 0, steady: Float = 0, sign: Float = 0

    mutating func reset() { self = CarLock() }
    static func wrap(_ a: Float) -> Float { a - 2 * .pi * (a / (2 * .pi)).rounded() }

    /// head = para onde a cabeça aponta (radianos). Devolve o giro a descontar.
    mutating func update(head: Float, dt: Float) -> Float {
        guard let l = last else { last = head; turned = head; return turned }
        guard dt > 0, dt < 0.5 else { last = head; return turned }
        let now = Self.wrap(head - l) / dt
        last = head
        rate += (now - rate) * min(1, dt / 0.35)
        // curva: giro lento, sempre para o mesmo lado. Olhar para o lado é rápido e acaba logo
        let curve = abs(rate) > 0.035 && abs(rate) < 0.62
        if curve, rate * sign > 0 { steady += dt } else { steady = 0; sign = rate }
        if steady > 0.7 { turned += rate * dt }
        let off = Self.wrap(head - turned), far = abs(off) - 0.42
        // passou de 24 graus: puxa de volta; dentro disso, centraliza bem devagar
        if far > 0 { turned += (off < 0 ? -1 : 1) * min(1.4, far * 1.3) * dt }
        turned += off * dt / 9
        turned = Self.wrap(turned)
        return turned
    }
    /// Centraliza agora.
    mutating func center() { if let l = last { turned = l; steady = 0 } }

    /// Câmera sem andar e sem as curvas do carro.
    static func fix(_ c: simd_float4x4, turned a: Float) -> simd_float4x4 {
        var m = simd_float4x4(simd_quatf(angle: -a, axis: SIMD3(0, 1, 0))) * c
        m.columns.3 = SIMD4(0, 0, 0, 1)
        return m
    }
    static func heading(_ c: simd_float4x4) -> Float {
        let f = SIMD3(-c.columns.2.x, -c.columns.2.y, -c.columns.2.z)
        // olhando muito para cima ou para baixo, vale o topo da cabeça
        if abs(f.y) > 0.9 { let u = c.columns.1; return f.y > 0 ? atan2(u.x, u.z) : atan2(-u.x, -u.z) }
        return atan2(-f.x, -f.z)
    }
}

/// Raio que sai da mão: a reta do ombro até os nós dos dedos, como nos óculos de verdade.
struct HandRay {
    private var filter = OneEuro(minCutoff: 1.1, beta: 5)
    private var past: [(t: Double, d: SIMD3<Float>)] = []
    private var fix = SIMD3<Float>(repeating: 0)
    private(set) var origin = SIMD3<Float>(repeating: 0), direction = SIMD3<Float>(0, 0, -1)

    mutating func reset() { filter.reset(); past = []; fix = .zero }

    static func shoulder(eye: SIMD3<Float>, forward f: SIMD3<Float>, right: Bool) -> SIMD3<Float> {
        var g = SIMD3(f.x, 0, f.z)
        g = simd_length(g) < 0.05 ? SIMD3(0, 0, -1) : simd_normalize(g)
        let r = SIMD3(-g.z, 0, g.x)
        return eye + r * (right ? 0.16 : -0.16) - SIMD3(0, 0.19, 0) - g * 0.06
    }
    mutating func update(knuckle k: SIMD3<Float>, eye: SIMD3<Float>, forward: SIMD3<Float>, right: Bool, at t: Double) {
        let s = Self.shoulder(eye: eye, forward: forward, right: right), v = k - s
        guard simd_length(v) > 0.08 else { return }
        let d = simd_normalize(filter.filter(simd_normalize(v), at: t))
        past.append((t, d)); past.removeAll { t - $0.t > 0.2 }
        origin = k; direction = simd_normalize(d + fix)
    }
    /// Fechar os dedos mexe um pouco a mão: vale para onde ela apontava um instante antes.
    mutating func pinched(at t: Double) {
        guard let now = past.last?.d, let old = past.first(where: { t - $0.t <= 0.12 })?.d else { return }
        fix = old - now
        direction = simd_normalize(now + fix)
    }
    mutating func released() { fix = .zero }
}
