import Foundation
import simd

/// Mapa da sala lido pela câmera: onde é chão livre, onde tem móvel ou parede, e o modelo em cubinhos.
final class RoomMap {
    static let cell: Float = 0.08, n = 140, layers = 30
    /// Altura do chão no lugar do jogo.
    var floorY: Float = -1.3
    private var low = [Float](repeating: 0, count: n * n), high = [Float](repeating: 0, count: n * n)
    private var walked = [Bool](repeating: false, count: n * n), danger = [Bool](repeating: false, count: n * n)
    private(set) var free = [Bool](repeating: false, count: n * n)
    /// Distância até a beira do chão livre.
    private(set) var clear = [Float](repeating: 0, count: n * n)
    private struct Vox { var hits: Float = 0, color = P3(0, 0, 0) }
    private var vox: [Int: Vox] = [:]
    /// Chão que a pessoa mostrou olhando para ele, e quando cada pedaço apareceu.
    private var painted = [Bool](repeating: false, count: n * n), born = [Float](repeating: -9, count: n * n)
    var time: Float = 0
    /// Olhou para o chão: esse pedaço conta, menos onde já se viu um móvel.
    func brush(_ a: SIMD2<Float>, _ b: SIMD2<Float>, r: Float) {
        let h = Self.n / 2, lo = simd_min(a, b) - SIMD2(repeating: r), hi = simd_max(a, b) + SIMD2(repeating: r), d = b - a, l = max(1e-6, simd_length_squared(d))
        let i0 = max(1, Int(lo.x / Self.cell) + h - 1), i1 = min(Self.n - 2, Int(hi.x / Self.cell) + h + 1), j0 = max(1, Int(lo.y / Self.cell) + h - 1), j1 = min(Self.n - 2, Int(hi.y / Self.cell) + h + 1)
        guard i0 <= i1, j0 <= j1 else { return }
        for j in j0...j1 { for i in i0...i1 { let k = j * Self.n + i, c = Self.center(k), t = max(0, min(1, simd_dot(c - a, d) / l)); if simd_length(c - a - d * t) < r { painted[k] = true } } }
    }
    /// Aqui tem alguma coisa acima do chão.
    func raise(_ p: P3, _ w: Float) { if let k = Self.index(p.x, p.z) { high[k] = min(60, high[k] + w) } }
    /// Tapete de luz: o chão lido, liso e de beira redonda. Nada de quadradinhos.
    func carpet() -> [SceneVertex] {
        let n = Self.n, h = Self.cell / 2; var o: [SceneVertex] = []
        // média larga, para a beira ficar redonda
        func at(_ i: Int, _ j: Int) -> SIMD4<Float> {
            var s: Float = 0, t: Float = 0, m: Float = 0
            for y in (j - 2)...(j + 1) { for x in (i - 2)...(i + 1) where x >= 0 && y >= 0 && x < n && y < n { let k = y * n + x; if free[k] { s += 1; t += born[k]; m += 1 } } }
            return SIMD4(s / 16, 0, m > 0 ? t / m : time, 0)
        }
        for j in 2..<(n - 2) { for i in 2..<(n - 2) {
            let k = j * n + i; guard free[k] || free[k - 1] || free[k + 1] || free[k - n] || free[k + n] || free[k - n - 1] || free[k - n + 1] || free[k + n - 1] || free[k + n + 1] else { continue }
            let m = Self.center(k), q = [P3(m.x - h, 0.006, m.y + h), P3(m.x + h, 0.006, m.y + h), P3(m.x + h, 0.006, m.y - h), P3(m.x - h, 0.006, m.y - h)], c = [at(i, j + 1), at(i + 1, j + 1), at(i + 1, j), at(i, j)]
            for a in [0, 1, 2, 0, 2, 3] { o.append(SceneVertex(p: SIMD4(q[a], 1), n: SIMD4(0, 1, 0, 0), c: c[a], u: SIMD4(0, 0, 26, 1))) }
        } }
        return o.isEmpty ? [SceneVertex](repeating: SceneVertex(p: SIMD4(0, -99, 0, 1), n: SIMD4(0, 1, 0, 0), c: SIMD4(0, 0, 0, 0), u: SIMD4(0, 0, 26, 1)), count: 3) : o
    }
    private(set) var version = 0
    private(set) var area: Float = 0
    private var seen = [Float](repeating: 0, count: 12)
    /// Quantos dos 12 lados da sala a pessoa já mostrou.
    var sides: Int { seen.filter { $0 > 12 }.count }
    var voxels: Int { vox.count }

    static func index(_ x: Float, _ z: Float) -> Int? {
        let i = Int((x / cell).rounded(.down)) + n / 2, j = Int((z / cell).rounded(.down)) + n / 2
        return i >= 0 && j >= 0 && i < n && j < n ? j * n + i : nil
    }
    static func center(_ k: Int) -> SIMD2<Float> { SIMD2((Float(k % n - n / 2) + 0.5) * cell, (Float(k / n - n / 2) + 0.5) * cell) }

    /// Um ponto que a câmera viu. far = distância até a câmera (quanto mais longe, mais erro).
    func add(_ p: P3, eye: P3, color: P3, weight: Float = 1) {
        let d = P3(p.x - eye.x, 0, p.z - eye.z), far = simd_length(p - eye), h = p.y - floorY, flat = simd_length(d)
        // o próprio corpo não é móvel
        guard far < 4.5, let k = Self.index(p.x, p.z), !(flat < 0.42 && h > 0.04) else { return }
        seen[min(11, max(0, Int((atan2(d.x, -d.z) + .pi) / (2 * .pi) * 12)))] += weight
        let tol: Float = 0.05 + 0.028 * far, w: Float = weight * 1.6 / (0.6 + far * far * 0.35)
        if abs(h) < tol { low[k] = min(60, low[k] + w) } else if h > tol + 0.03, h < 1.95 { high[k] = min(60, high[k] + w) }
        guard h > -tol, h < Float(Self.layers) * Self.cell else { return }
        let y = abs(h) < tol ? 0 : max(0, min(Self.layers - 1, Int(h / Self.cell)))
        vox[y * Self.n * Self.n + k, default: Vox()].hits += w
        vox[y * Self.n * Self.n + k]!.color += color * w
    }
    func clearAll() { let z = [Float](repeating: 0, count: Self.n * Self.n); low = z; high = z; vox = [:]; walked = walked.map { _ in false }; painted = painted.map { _ in false }; seen = seen.map { _ in 0 }; refresh() }
    /// Por onde a pessoa passou é livre com certeza.
    func walk(_ eye: P3) {
        for a in 0..<9 { let r: Float = a == 0 ? 0 : 0.14, t = Float(a) * .pi / 4; if let k = Self.index(eye.x + cos(t) * r, eye.z + sin(t) * r) { walked[k] = true } }
    }
    /// A pessoa marcou: aqui não.
    func mark(_ p: P3, radius: Float = 0.32) {
        for k in 0..<(Self.n * Self.n) where simd_length(Self.center(k) - SIMD2(p.x, p.z)) < radius { danger[k] = true; walked[k] = false }
        refresh()
    }
    func refresh() {
        let n = Self.n
        var f = [Bool](repeating: false, count: n * n)
        for k in f.indices { f[k] = !danger[k] && (walked[k] || (painted[k] && high[k] < 2) || (low[k] >= 1.2 && high[k] < max(1.0, low[k] * 0.35))) }
        // buraquinho cercado de chão, sem nada em cima, também é chão
        for _ in 0..<2 { let c = f; for j in 1..<(n - 1) { for i in 1..<(n - 1) { let k = j * n + i; if !c[k], !danger[k], high[k] < 0.7 { var s = 0; for q in [k - 1, k + 1, k - n, k + n, k - n - 1, k - n + 1, k + n - 1, k + n + 1] where c[q] { s += 1 }; if s >= 6 { f[k] = true } } } } }
        // pontinho solto não conta
        let c = f; for j in 1..<(n - 1) { for i in 1..<(n - 1) { let k = j * n + i; if c[k], !walked[k] { var s = 0; for q in [k - 1, k + 1, k - n, k + n] where c[q] { s += 1 }; if s < 2 { f[k] = false } } } }
        var d = [Float](repeating: 0, count: n * n)
        for k in d.indices where f[k] { d[k] = 9 }
        let a = Self.cell, b = Self.cell * 1.414
        for j in 1..<(n - 1) { for i in 1..<(n - 1) { let k = j * n + i; if f[k] { d[k] = min(d[k], min(min(d[k - 1], d[k - n]) + a, min(d[k - n - 1], d[k - n + 1]) + b)) } } }
        for j in (1..<(n - 1)).reversed() { for i in (1..<(n - 1)).reversed() { let k = j * n + i; if f[k] { d[k] = min(d[k], min(min(d[k + 1], d[k + n]) + a, min(d[k + n + 1], d[k + n - 1]) + b)) } } }
        for i in 0..<n { for k in [i, (n - 1) * n + i, i * n, i * n + n - 1] { f[k] = false; d[k] = 0 } }
        for k in f.indices where f[k] && !free[k] { born[k] = time }
        free = f; clear = d; area = Float(f.filter { $0 }.count) * a * a; version += 1
    }
    func room(_ x: Float, _ z: Float) -> Float { Self.index(x, z).map { clear[$0] } ?? 0 }
    /// Ponto livre mais perto, com folga.
    func nearest(_ p: P3, gap: Float, reach: Float = 0.7) -> P3? {
        var best: (Int, Float)?
        for k in clear.indices where clear[k] >= gap { let d = simd_length(Self.center(k) - SIMD2(p.x, p.z)); if d < best?.1 ?? reach { best = (k, d) } }
        return best.map { let c = Self.center($0.0); return P3(c.x, floorY, c.y) }
    }
    /// Caminho pelo chão livre, preferindo o meio.
    func path(_ a: P3, _ b: P3, gap: Float) -> [P3] {
        let n = Self.n
        guard let s = Self.index(a.x, a.z), let e = Self.index(b.x, b.z), clear[s] > 0, clear[e] > 0 else { return [] }
        var cost = [Float](repeating: .infinity, count: n * n), from = [Int](repeating: -1, count: n * n), heap: [(Float, Int)] = [(0, s)]
        cost[s] = 0
        func push(_ x: (Float, Int)) { heap.append(x); var i = heap.count - 1; while i > 0, heap[(i - 1) / 2].0 > heap[i].0 { heap.swapAt(i, (i - 1) / 2); i = (i - 1) / 2 } }
        func pop() -> (Float, Int) { let t = heap[0], l = heap.removeLast(); if !heap.isEmpty { heap[0] = l; var i = 0; while true { var m = i; for c in [2 * i + 1, 2 * i + 2] where c < heap.count && heap[c].0 < heap[m].0 { m = c }; if m == i { break }; heap.swapAt(i, m); i = m } }; return t }
        while !heap.isEmpty {
            let (c, k) = pop(); if c > cost[k] { continue }; if k == e { break }
            for (o, l) in [(-1, Float(1)), (1, 1), (-n, 1), (n, 1), (-n - 1, 1.414), (-n + 1, 1.414), (n - 1, 1.414), (n + 1, 1.414)] {
                let q = k + o; guard q >= 0, q < n * n, clear[q] >= gap || q == e || (clear[q] > 0 && simd_length(Self.center(q) - Self.center(s)) < gap) else { continue }
                let w = c + l * Self.cell * (1 + 0.25 / max(0.1, clear[q])); if w < cost[q] { cost[q] = w; from[q] = k; push((w, q)) }
            }
        }
        guard cost[e].isFinite else { return [] }
        var o: [P3] = [], k = e; while k >= 0 { let c = Self.center(k); o.append(P3(c.x, floorY, c.y)); k = from[k] }
        o.reverse()
        for _ in 0..<6 where o.count > 2 { let c = o; for i in 1..<(o.count - 1) { let ends: P3 = c[i - 1] + c[i + 1], m: P3 = ends * 0.25 + c[i] * 0.5; if room(m.x, m.z) >= gap * 0.9 { o[i] = m } } }
        return o
    }
    /// Os cubinhos do modelo, só com as faces de fora.
    func mesh(minimum: Float = 1.4, floor: Bool = true) -> [SceneVertex] {
        let n = Self.n, c = Self.cell, N = n * n
        var o: [SceneVertex] = []
        func on(_ k: Int) -> Bool { (vox[k]?.hits ?? 0) >= minimum }
        // paredes: o lado de fora não aparece na maquete, para dar para ver dentro
        var tall = Set<Int>(), mid = SIMD2<Float>(0, 0), many: Float = 0
        for (k, v) in vox where v.hits >= minimum && Float(k / N) * c > 1.35 { tall.insert(k % N) }
        for k in free.indices where free[k] { mid += Self.center(k); many += 1 }
        mid /= max(1, many)
        for (k, v) in vox where v.hits >= minimum {
            let y = k / N, g = k % N; if y == 0 && !floor { continue }
            // em cima do chão livre não tem móvel: era erro de leitura, e escondia o chão
            if !floor, free[g] { continue }
            let i = g % n, j = g / n, px: Float = (Float(i - n / 2) + 0.5) * c, pz: Float = (Float(j - n / 2) + 0.5) * c, py: Float = y == 0 ? 0 : (Float(y) + 0.5) * c, p = P3(px, py, pz), col: P3 = v.color / v.hits
            let wall = y > 0 && tall.contains(g), away = SIMD2<Float>(px, pz) - mid
            func face(_ m: P3, _ u: P3, _ w: P3) { let hide: Bool = wall && m.x * away.x + m.z * away.y > 0, gl: Float = hide ? 1 : 0.05, h: Float = c / 2, up: Float = y == 0 ? 0.002 : h, a: P3 = p + m * up, uh: P3 = u * h, wh: P3 = w * h, d1: P3 = uh + wh, d2: P3 = uh - wh, q: [P3] = [a - d1, a + d2, a + d1, a - d2]; for x in [0, 1, 2, 0, 2, 3] { o.append(SceneVertex(p: SIMD4(q[x], 1), n: SIMD4(m, 0), c: SIMD4(col, gl), u: SIMD4(x == 1 || x == 2 ? 1 : 0, x > 1 ? 1 : 0, 18, 1))) } }
            if y == 0 { face(P3(0, 1, 0), P3(1, 0, 0), P3(0, 0, -1)); continue }
            if y == Self.layers - 1 || !on(k + N) { face(P3(0, 1, 0), P3(1, 0, 0), P3(0, 0, -1)) }
            if i == n - 1 || !on(k + 1) { face(P3(1, 0, 0), P3(0, 0, -1), P3(0, 1, 0)) }
            if i == 0 || !on(k - 1) { face(P3(-1, 0, 0), P3(0, 0, 1), P3(0, 1, 0)) }
            if j == n - 1 || !on(k + n) { face(P3(0, 0, 1), P3(1, 0, 0), P3(0, 1, 0)) }
            if j == 0 || !on(k - n) { face(P3(0, 0, -1), P3(-1, 0, 0), P3(0, 1, 0)) }
            if o.count > 170_000 { break }
        }
        return o
    }
}

/// Transforma o "perto/longe" da rede neural em metros, usando pontos que o ARKit já mediu.
enum DepthFit {
    /// pares (valor da rede, 1/metros) → 1/metros = a·valor + b
    static func solve(_ s: [(d: Float, inv: Float)]) -> (a: Float, b: Float, good: Int)? {
        guard s.count >= 8 else { return nil }
        var best: (Float, Float, Int) = (0, 0, 0), r = UInt64(7919)
        func next(_ n: Int) -> Int { r = r &* 6364136223846793005 &+ 1442695040888963407; return Int((r >> 33) % UInt64(n)) }
        func ok(_ x: (d: Float, inv: Float), _ a: Float, _ b: Float) -> Bool { let p = a * x.d + b; return p > 0.02 && abs(p - x.inv) < 0.10 * x.inv }
        for _ in 0..<160 {
            let p = s[next(s.count)], q = s[next(s.count)]; guard abs(p.d - q.d) > 1e-4 else { continue }
            let a = (p.inv - q.inv) / (p.d - q.d), b = p.inv - a * p.d; guard a > 0 else { continue }
            let g = s.reduce(0) { $0 + (ok($1, a, b) ? 1 : 0) }; if g > best.2 { best = (a, b, g) }
        }
        guard best.2 >= max(6, s.count * 2 / 5) else { return nil }
        // reta final só com os pontos bons
        var n: Float = 0, x: Float = 0, y: Float = 0, xx: Float = 0, xy: Float = 0
        for q in s where ok(q, best.0, best.1) { n += 1; x += q.d; y += q.inv; xx += q.d * q.d; xy += q.d * q.inv }
        let k = n * xx - x * x; guard abs(k) > 1e-9 else { return (best.0, best.1, best.2) }
        let a = (n * xy - x * y) / k; return a > 0 ? (a, (y - a * x) / n, best.2) : (best.0, best.1, best.2)
    }
}
