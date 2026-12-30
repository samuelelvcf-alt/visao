import Foundation
import simd

// Corpos e danças gravadas de pessoas: Microsoft Rocketbox (licença MIT, em Gente/LICENCA-Rocketbox.txt).

/// Um instante de dança: giro de cada osso e lugar do quadril.
struct Body {
    var q: [simd_quatf], p: P3
    static func mix(_ a: Body, _ b: Body, _ t: Float) -> Body {
        if t <= 0 { return a }; if t >= 1 { return b }
        var o = a; o.p = a.p + (b.p - a.p) * t
        for i in o.q.indices { let x = a.q[i].vector, y = b.q[i].vector, v = x * (1 - t) + (simd_dot(x, y) < 0 ? -y : y) * t; o.q[i] = simd_quatf(vector: v / max(1e-6, simd_dot(v, v).squareRoot())) }
        return o
    }
}
/// O que se compara com quem dança. Mãos a partir do meio dos ombros, vistas como num espelho: x = sua direita, z = para a frente.
struct DancePose { var hand = [P3(-0.24, -0.42, 0.10), P3(0.24, -0.42, 0.10)], head = P3(0, 0, 0) }

/// Uma pessoa pronta para desenhar.
struct Person { var avatar: Int, bones: [SIMD4<Float>], ghost = SIMD4<Float>(0, 0, 0, 0) }

/// Todo o elenco: malhas, esqueletos e danças.
final class Cast {
    struct Vertex { var p: (Float, Float, Float), n: (Float, Float, Float), u: (Float, Float), layer: Float, glove: Float, b: (UInt8, UInt8, UInt8, UInt8), w: (UInt8, UInt8, UInt8, UInt8) }
    struct Avatar { var name: String, rest: [simd_float3x3], at: [P3], step: [P3], vertices: Data, count: Int, index: Data, triangles: Int; var hip: Float { at[0].y } }
    struct Clip { var frames: Int, beats: [Float], power: [Float], place: [P3], turns: [Int16] }
    let avatars: [Avatar], clips: [Clip], parent: [Int], bones: Int
    private let swap: [Int], fix: [simd_quatf]
    static let names = ["Luna", "Téo", "Bia", "Dudu", "Lola"]
    /// Danças de verdade; as três últimas são comemorações.
    static let dances = 0..<10, cheers = 10..<13
    // lugar dos ossos que interessam
    static let head = 5, armL = 7, handL = 9, armR = 26, handR = 28, footL = 46, toeL = 47, footR = 50, toeR = 51
    private final class Marker {}
    static let shared: Cast? = Bundle(for: Marker.self).url(forResource: "Gente", withExtension: "bin").flatMap { try? Data(contentsOf: $0) }.flatMap(Cast.init)

    init?(_ d: Data) {
        guard d.count > 16, d.prefix(4) == Data("GNT1".utf8) else { return nil }
        var at = 4
        func take<T>(_ n: Int, _ t: T.Type) -> [T] { let size = n * MemoryLayout<T>.stride; defer { at += size }; return [T](unsafeUninitializedCapacity: n) { b, c in _ = d.withUnsafeBytes { s in memcpy(b.baseAddress!, s.baseAddress! + at, size) }; c = n } }
        func int() -> Int { Int(take(1, UInt32.self)[0]) }
        let A = int(), C = int(), B = int(); bones = B
        let par = take(B, Int32.self).map { Int($0) }; parent = par
        var av: [Avatar] = []
        for k in 0..<A {
            let n = int(), m = int(), r = take(B * 12, Float.self)
            // no arquivo as contas estão por linha
            let rest = (0..<B).map { i -> simd_float3x3 in let o = i * 12; return simd_float3x3(P3(r[o], r[o + 3], r[o + 6]), P3(r[o + 1], r[o + 4], r[o + 7]), P3(r[o + 2], r[o + 5], r[o + 8])) }
            let p = (0..<B).map { P3(r[$0 * 12 + 9], r[$0 * 12 + 10], r[$0 * 12 + 11]) }
            let step = (0..<B).map { i in par[i] < 0 ? p[i] : rest[par[i]].transpose * (p[i] - p[par[i]]) }
            let v = d.subdata(in: at..<(at + n * 48)); at += n * 48; let x = d.subdata(in: at..<(at + m * 2)); at += m * 2
            av.append(Avatar(name: Self.names[k % 5], rest: rest, at: p, step: step, vertices: v, count: n, index: x, triangles: m / 3))
        }
        swap = take(B, Int32.self).map { Int($0) }; let f = take(B * 4, Float.self); fix = (0..<B).map { simd_quatf(ix: f[$0 * 4], iy: f[$0 * 4 + 1], iz: f[$0 * 4 + 2], r: f[$0 * 4 + 3]) }
        var cl: [Clip] = []
        for _ in 0..<C {
            let n = int(), b = int(), t = take(b, Float.self), e = take(b, Float.self), p = take(n * 3, Float.self), q = take(n * B * 4, Int16.self)
            cl.append(Clip(frames: n, beats: t, power: e, place: (0..<n).map { P3(p[$0 * 3], p[$0 * 3 + 1], p[$0 * 3 + 2]) }, turns: q))
        }
        guard at == d.count else { return nil }
        avatars = av; clips = cl
    }
    /// O corpo num quadro da gravação (com quebrados). flip = para o outro lado.
    func body(_ clip: Int, _ frame: Float, flip: Bool) -> Body {
        let c = clips[clip], f = max(0, min(Float(c.frames) - 1.001, frame)), i = Int(f), t = f - Float(i)
        var o = [simd_quatf](); o.reserveCapacity(bones)
        c.turns.withUnsafeBufferPointer { s in
            for k in 0..<bones {
                let n = flip ? swap[k] : k, a = (i * bones + n) * 4, b = a + bones * 4
                let x = SIMD4<Float>(Float(s[a]), Float(s[a + 1]), Float(s[a + 2]), Float(s[a + 3])), y = SIMD4<Float>(Float(s[b]), Float(s[b + 1]), Float(s[b + 2]), Float(s[b + 3]))
                var v = x + (y - x) * t; v /= max(1, simd_dot(v, v).squareRoot())
                o.append(flip ? simd_quatf(ix: v.x, iy: -v.y, iz: -v.z, r: v.w) * fix[k] : simd_quatf(vector: v))
            }
        }
        var p = c.place[i] + (c.place[min(i + 1, c.frames - 1)] - c.place[i]) * t; if flip { p.x = -p.x }
        return Body(q: o, p: p)
    }
    /// Quadro da gravação numa batida dela.
    func frame(_ clip: Int, beat: Float) -> Float { let b = clips[clip].beats, x = max(0, min(Float(b.count) - 1.001, beat)), i = Int(x); return b[i] + (b[i + 1] - b[i]) * (x - Float(i)) }

    /// Lugar de cada junta, com os pés no chão (y = 0).
    func joints(_ b: Body, _ who: Int) -> [P3] {
        let a = avatars[who]; var o = [P3](repeating: P3(0, 0, 0), count: bones)
        o[0] = P3(b.p.x, b.p.y * a.hip, b.p.z)
        for i in 1..<bones { let p = parent[i]; o[i] = o[p] + b.q[p].act(a.step[i]) }
        // o pé mais baixo encosta no chão; num pulo de verdade, não
        let low = min(min(o[Self.toeL].y - a.at[Self.toeL].y, o[Self.toeR].y - a.at[Self.toeR].y), min(o[Self.footL].y - a.at[Self.footL].y, o[Self.footR].y - a.at[Self.footR].y)), fix = P3(0, -max(-0.15, min(0.05, low)), 0)
        for i in 0..<bones { o[i] += fix }
        return o
    }
    /// Matrizes para a placa de vídeo: três linhas por osso, já no lugar da cena.
    func person(_ b: Body, _ who: Int, at place: P3, face: Float = 0, scale k: Float = 1, ghost: SIMD4<Float> = SIMD4(0, 0, 0, 0)) -> Person {
        let a = avatars[who], j = joints(b, who), root = simd_float3x3(simd_quatf(angle: face, axis: P3(0, 1, 0)))
        var o = [SIMD4<Float>](); o.reserveCapacity(bones * 3)
        for i in 0..<bones {
            let r = root * simd_float3x3(b.q[i]) * a.rest[i].transpose, t = place + (root * j[i]) * k - (r * a.at[i]) * k, m = r.transpose
            o.append(SIMD4(m[0] * k, t.x)); o.append(SIMD4(m[1] * k, t.y)); o.append(SIMD4(m[2] * k, t.z))
        }
        return Person(avatar: who, bones: o, ghost: ghost)
    }
    /// O que a pessoa tem que imitar.
    func pose(_ b: Body, _ who: Int = 0) -> DancePose {
        let j = joints(b, who), mid = (j[Self.armL] + j[Self.armR]) * 0.5, a = avatars[who]
        // a direita do dançarino fica na sua esquerda, como num espelho
        return DancePose(hand: [j[Self.handR] - mid, j[Self.handL] - mid], head: j[Self.head] - a.at[Self.head])
    }
}
