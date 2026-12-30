import Foundation

/// Escuta a música e acha a batida: quantas por minuto e em que instante.
struct BeatEar {
    static let hop = 0.01
    private(set) var beats: [Float] = []      // força dos ataques, 100 por segundo
    private(set) var from = 0.0               // instante do primeiro
    private var low: Float = 0, mid: Float = 0, sum = SIMD3<Float>(0, 0, 0), n = 0, old: [SIMD3<Float>] = [], carry = 0.0, begun = false
    private let keep: Int
    init(seconds: Double = 16) { keep = Int(seconds / Self.hop) }

    /// Som cru; at = instante da primeira amostra.
    mutating func push(_ s: UnsafeBufferPointer<Float>, rate: Double, at t: Double) {
        if !begun || abs(from + Double(beats.count) * Self.hop + Double(n) / rate - t) > 0.08 { beats = []; old = []; sum = .zero; n = 0; carry = 0; from = t; begun = true }
        let a = Float(1 - exp(-2 * Double.pi * 180 / rate)), c = Float(1 - exp(-2 * Double.pi * 2500 / rate)), size = rate * Self.hop
        for x in s {
            low += (x - low) * a; mid += (x - mid) * c
            let hi = x - mid, me = mid - low
            sum += SIMD3(low * low, me * me, hi * hi); n += 1
            if Double(n) + carry >= size {
                carry += Double(n) - size
                let e = SIMD3(log(1e-7 + sum.x / Float(n)), log(1e-7 + sum.y / Float(n)), log(1e-7 + sum.z / Float(n)))
                var f: Float = 0
                if old.count == 3 { let d = e - old[0]; f = max(0, d.x) * 1.0 + max(0, d.y) * 0.8 + max(0, d.z) * 0.6; old.removeFirst() }
                old.append(e); beats.append(min(6, f)); sum = .zero; n = 0
            }
        }
        if beats.count > keep { let k = beats.count - keep; beats.removeFirst(k); from += Double(k) * Self.hop }
    }
    /// bpm conhecido procura em volta dele; nil procura tudo. Devolve um instante de batida e o quanto dá para confiar.
    func solve(near: Double?, spread: Double = 0.035) -> (bpm: Double, at: Double, sure: Float)? {
        let N = beats.count; guard N > 500 else { return nil }
        // tira o volume geral e alisa um pouco
        var o = [Float](repeating: 0, count: N), pre = [Float](repeating: 0, count: N + 1)
        for i in 0..<N { pre[i + 1] = pre[i] + beats[i] }
        for i in 0..<N { let a = max(0, i - 40), b = min(N, i + 41), m = (pre[b] - pre[a]) / Float(b - a); o[i] = beats[i] - m }
        var q = o; for i in 1..<(N - 1) { q[i] = o[i] * 0.5 + (o[i - 1] + o[i + 1]) * 0.25 }
        let power = (q.reduce(0) { $0 + $1 * $1 } / Float(N)).squareRoot(); guard power > 0.02 else { return nil }
        func comb(_ p: Double, _ f: Double) -> Float { var s: Float = 0, k = 0, x = f; while x < Double(N - 1) { let i = Int(x), u = Float(x - Double(i)); s += q[i] * (1 - u) + q[i + 1] * u; k += 1; x += p }; return s / Float(max(1, k)) }
        func scan(_ bpm: Double, _ step: Double) -> (Float, Double) { let p = 60 / bpm / Self.hop; var b: (Float, Double) = (-9, 0), f = 0.0; while f < p { let v = comb(p, f); if v > b.0 { b = (v, f) }; f += step }; return b }
        var best: (v: Float, bpm: Double, f: Double) = (-9, 0, 0)
        if let c = near { var b = c * (1 - spread); while b <= c * (1 + spread) { let r = scan(b, 1), v = r.0 * Float(1 - 1.2 * abs(b / c - 1)); if v > best.v { best = (v, b, r.1) }; b += 0.2 } } else {
            var b = 72.0; while b < 176 { let r = scan(b, 2), w = Float(exp(-0.5 * pow(log2(b / 118) / 0.75, 2))); if r.0 * w > best.v { best = (r.0 * w, b, r.1) }; b += 0.4 }
            let c = best.bpm; best.v = -9; var x = c - 1; while x <= c + 1 { let r = scan(x, 1); if r.0 > best.v { best = (r.0, x, r.1) }; x += 0.1 }
        }
        let p = 60 / best.bpm / Self.hop, all = stride(from: 0.0, to: p, by: 2).map { comb(p, $0) }, mean = all.reduce(0, +) / Float(all.count), dev = (all.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Float(all.count)).squareRoot()
        // perto do fim: é o instante que interessa
        let k = ((Double(N) - best.f) / p).rounded(.down)
        // cada ataque é sentido um tiquinho depois de começar
        return (best.bpm, from + (best.f + k * p) * Self.hop - 0.012, min(1, max(0, (comb(p, best.f) - mean) / max(0.001, dev) / 5)) * min(1, comb(p, best.f) / power / 1.1))
    }
}

/// O relógio da dança: uma batida "um" e quantas por minuto.
struct BeatClock {
    private(set) var bpm: Double, one = 0.0, locked = false
    private var first: (bpm: Double, at: Double)?, manual = false, bad = 0, other: (bpm: Double, at: Double)?
    let hint: Double?
    init(bpm b: Double) { bpm = b > 0 ? b : 118; hint = b > 0 ? b : nil }
    /// Quanto falta para t cair em cima de uma batida (negativo = já passou).
    func offBeat(_ t: Double, period p: Double, near n: Double? = nil) -> Double { let c = n.map { one + (($0 - one) / p).rounded() * p } ?? one; let k = (t - c) / p; return (k.rounded() - k) * p }
    mutating func set(bpm b: Double, one o: Double) { bpm = b; one = o; locked = true }
    mutating func hear(bpm b: Double, at t: Double, sure: Float) {
        guard sure > 0.34 else { first = nil; return }
        if !locked {
            // só vale quando duas escutas seguidas concordam
            if let f = first, abs(f.bpm / b - 1) < 0.015 { let p = 60 / b, k = (t - f.at) / p; if abs(k - k.rounded()) * p < 0.055 { bpm = b; one = t; locked = true } }
            first = (b, t); return
        }
        let p = 60 / bpm; let k = (t - one) / p, e = (k - k.rounded()) * p
        guard abs(b / bpm - 1) < 0.03 else {
            // outra velocidade: só troca quando três escutas seguidas dizem a mesma coisa
            if let o = other, abs(o.bpm / b - 1) < 0.02 { bad += 1 } else { bad = 1 }
            other = (b, t); if bad >= 3 { bpm = b; one = t; bad = 0; other = nil; manual = false }
            return
        }
        other = nil
        if abs(e) < 0.09 { bad = 0; one += k.rounded() * p + e * 0.35; bpm += max(-0.15, min(0.15, (b - bpm) * 0.08)) } else if !manual {
            // a música mudou de lugar: espera três escutas iguais antes de pular
            bad += 1; if bad >= 3 { bad = 0; one = t; bpm = b }
        }
    }
    /// Batidas dadas pela pessoa. true = acertou, false = tremido, nil = ainda não.
    mutating func tapped(_ taps: [Double]) -> Bool? {
        let g = zip(taps, taps.dropFirst()).map { $1 - $0 }, m = g.reduce(0, +) / Double(g.count)
        guard g.allSatisfy({ abs($0 - m) < m * 0.22 }), m > 0.2 else { return false }
        var p = m
        if let h = hint { let q = 60 / (locked ? bpm : h); p = [q, q * 2, q / 2].min { abs($0 / m - 1) < abs($1 / m - 1) }!; if abs(p / m - 1) > 0.12 { p = m } else { p = q } }
        var b = 60 / p; while b > 176 { b /= 2 }; while b < 62 { b *= 2 }
        // o "um" é a primeira que a pessoa bateu; a média tira o tremido
        let step = 60 / b, off = taps.map { t -> Double in let k = (t - taps[0]) / step; return (k - k.rounded()) * step }.reduce(0, +) / Double(taps.count)
        bpm = b; one = taps[0] + off - 0.02; locked = true; manual = true; return true
    }
}

/// Ouvido que não se perde: procura perto do que já sabe e, se falhar, procura tudo de novo.
struct BeatHunt {
    private var miss = 0
    mutating func solve(_ e: BeatEar, near: Double?) -> (bpm: Double, at: Double, sure: Float)? {
        guard let n = near else { return e.solve(near: nil) }
        let r = e.solve(near: n)
        if let r, r.sure > 0.5 { miss = 0; return r }
        miss += 1
        guard miss >= 2, let f = e.solve(near: nil), f.sure > max(0.45, (r?.sure ?? 0) + 0.12) else { return r }
        // metade ou dobro é a mesma música
        let k = f.bpm / n; return abs(k - 2) < 0.06 || abs(k - 0.5) < 0.015 || abs(k - 1) < 0.03 ? r : f
    }
}
