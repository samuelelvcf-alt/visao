import CoreVideo
import UIKit
import Vision
import simd

/// Mão vista num quadro da câmera. Pontos em pixels da imagem (origem em cima, à esquerda).
struct HandSample {
    typealias Joint = VNHumanHandPoseObservation.JointName
    var time: Double
    var camera: simd_float4x4
    var intrinsics: simd_float3x3
    var points: [Joint: SIMD2<Float>]
    /// Mão direita? nil = não deu para saber.
    var right: Bool?
    /// Medidas do LiDAR, quando o iPhone tem: mão, punho e nós dos dedos.
    var lidar: Float? = nil, wristAt: Float? = nil, knuckleAt: Float? = nil

    static let palmBones: [(Joint, Joint, Float)] = [
        (.wrist, .indexMCP, 0.092), (.wrist, .middleMCP, 0.090),
        (.wrist, .littleMCP, 0.082), (.indexMCP, .littleMCP, 0.062)
    ]
    static let fingers: [[Joint]] = [
        [.wrist, .thumbCMC, .thumbMP, .thumbIP, .thumbTip],
        [.wrist, .indexMCP, .indexPIP, .indexDIP, .indexTip],
        [.wrist, .middleMCP, .middlePIP, .middleDIP, .middleTip],
        [.wrist, .ringMCP, .ringPIP, .ringDIP, .ringTip],
        [.wrist, .littleMCP, .littlePIP, .littleDIP, .littleTip],
        [.indexMCP, .middleMCP, .ringMCP, .littleMCP]
    ]

    /// Pedaços de uma mão lisa, com os dedos afinando: (ponta, ponta) e o raio em cada ponta, em partes da imagem.
    /// O último pedaço é o antebraço.
    func smooth(width w: Float, height h: Float) -> [(SIMD4<Float>, SIMD2<Float>)] {
        guard let ppm = pixelsPerMeter else { return [] }
        var out: [(SIMD4<Float>, SIMD2<Float>)] = []
        func add(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ r: Float, _ s: Float) { out.append((SIMD4(a.x / w, a.y / h, b.x / w, b.y / h), SIMD2(r, s) * (ppm / h))) }
        for (n, f) in Self.fingers.prefix(5).enumerated() {
            let r: [Float] = n == 0 ? [0.0170, 0.0135, 0.0112, 0.0092] : (n == 4 ? [0.0110, 0.0086, 0.0078, 0.0068] : [0.0122, 0.0100, 0.0088, 0.0076])
            var q: [(SIMD2<Float>, Float)] = []
            for (j, k) in zip(f.dropFirst(), r) { if let p = points[j] { q.append((p, k)) } }
            // a câmera marca o fim da unha; o miolo do dedo acaba um pouco antes
            if q.count > 1, let e = q.last { let b = q[q.count - 2].0, v = e.0 - b, l = simd_length(v); if l > 1 { q[q.count - 1].0 = b + v * max(0.3, 1 - e.1 * ppm * 0.7 / l) } }
            for (a, b) in zip(q, q.dropFirst()) { add(a.0, b.0, a.1, b.1) }
        }
        if let wrist = points[.wrist] {
            let k = Self.fingers[5].compactMap { points[$0] }
            for (a, b) in zip(k, k.dropFirst()) { add(a, b, 0.0125, 0.0125) }
            for (j, r) in [(Joint.thumbCMC, Float(0.018)), (.indexMCP, 0.0150), (.middleMCP, 0.0165), (.ringMCP, 0.0165), (.littleMCP, 0.0140)] { if let p = points[j] { add(wrist, p, 0.024, r) } }
            if let m = palm, simd_length(m - wrist) > 1 { add(wrist, wrist - simd_normalize(m - wrist) * ppm * 0.30, 0.026, 0.034) }
        }
        return out
    }

    /// Tira o tremor dos pontos sem atrasar quando a mão anda.
    func steadied(by old: HandSample?) -> HandSample {
        guard let old, let ppm = pixelsPerMeter, time - old.time < 0.25, time > old.time, let a = palm, let b = old.palm else { return self }
        var s = self
        let move = a - b
        for (j, p) in points { if let q = old.points[j] {
            // desconta o andar da mão inteira: sobra o tremor de cada ponto
            let guess = q + move, d = p - guess
            s.points[j] = guess + d * min(1, 0.30 + simd_length(d) / (ppm * 0.020))
        } }
        return s
    }

    /// Pedaços da mão para recortar da câmera: (ponta, ponta) e raio, em partes da imagem.
    /// O último pedaço é o antebraço.
    func pieces(width w: Float, height h: Float) -> [(SIMD4<Float>, Float)] {
        guard let ppm = pixelsPerMeter else { return [] }
        var out: [(SIMD4<Float>, Float)] = []
        func add(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ r: Float) { out.append((SIMD4(a.x / w, a.y / h, b.x / w, b.y / h), r * ppm / h)) }
        for (n, f) in Self.fingers.prefix(5).enumerated() {
            let q = f.dropFirst().compactMap { points[$0] }
            for (a, b) in zip(q, q.dropFirst()) { add(a, b, n == 0 ? 0.0145 : 0.0125) }
        }
        if let wrist = points[.wrist] {
            for j in [Joint.thumbCMC, .indexMCP, .middleMCP, .ringMCP, .littleMCP] { if let p = points[j] { add(wrist, p, 0.021) } }
            if let m = palm, simd_length(m - wrist) > 1 { add(wrist, wrist - simd_normalize(m - wrist) * ppm * 0.32, 0.036) }
        }
        return out
    }

    private func dist(_ a: Joint, _ b: Joint) -> Float? {
        guard let p = points[a], let q = points[b] else { return nil }
        return simd_length(p - q)
    }

    /// Pixels por metro na altura da mão. Usa o osso menos inclinado.
    var pixelsPerMeter: Float? {
        let v = Self.palmBones.compactMap { b in dist(b.0, b.1).map { $0 / b.2 } }
        // média dos dois ossos menos inclinados: trocar de um para outro não dá mais salto
        let top = v.sorted(by: >).prefix(2)
        guard top.count == 2, let m = top.first, let n = top.last, n > 1 else { return nil }
        return n < m * 0.7 ? m : (m + n) / 2
    }

    /// Distância da mão até a câmera, em metros.
    func depth(handScale: Float) -> Float? { lidar ?? bones.map { $0 * handScale } }
    /// Distância calculada pelo tamanho da mão.
    var bones: Float? { pixelsPerMeter.map { intrinsics[0][0] / $0 } }

    func world(_ px: SIMD2<Float>, depth z: Float) -> SIMD3<Float> {
        let k = intrinsics
        let c = SIMD4<Float>((px.x - k[2][0]) / k[0][0] * z, -(px.y - k[2][1]) / k[1][1] * z, -z, 1)
        return (camera * c).xyz
    }

    private func curled(_ tip: Joint, _ pip: Joint) -> Bool? {
        guard let a = dist(tip, .wrist), let b = dist(pip, .wrist) else { return nil }
        return a < b * 1.08
    }

    /// Só o indicador para fora, os outros dobrados.
    var isPointing: Bool {
        guard let i = dist(.indexTip, .wrist) else { return false }
        let others: [(Joint, Joint)] = [(.middleTip, .middlePIP), (.ringTip, .ringPIP), (.littleTip, .littlePIP)]
        let folded = others.filter { curled($0.0, $0.1) == true }.count
        let longest = others.compactMap { dist($0.0, .wrist) }.max() ?? 0
        return folded >= 2 && i > longest * 1.15
    }

    var isOpen: Bool {
        guard let ppm = pixelsPerMeter, let spread = dist(.indexTip, .littleTip), let thumb = dist(.thumbTip, .indexMCP) else { return false }
        for (t, p) in [(Joint.indexTip, Joint.indexPIP), (.middleTip, .middlePIP), (.ringTip, .ringPIP), (.littleTip, .littlePIP)] {
            guard let a = dist(t, .wrist), let b = dist(p, .wrist), a > b * 1.15 else { return false }
        }
        return spread / ppm > 0.07 && thumb / ppm > 0.045
    }

    /// Distância entre polegar e indicador, em metros.
    var pinchGap: Float? {
        guard let g = dist(.thumbTip, .indexTip), let ppm = pixelsPerMeter else { return nil }
        return g / ppm
    }

    var pinchPoint: SIMD2<Float>? {
        guard let a = points[.thumbTip], let b = points[.indexTip] else { return nil }
        return (a + b) / 2
    }

    /// 1 = dedos para cima na imagem, -1 = mão pendurada.
    var up: Float {
        guard let a = points[.wrist], let b = points[.middleMCP] ?? points[.indexMCP], simd_length(a - b) > 1 else { return 0 }
        return (a.y - b.y) / simd_length(a - b)
    }

    /// true = palma virada para o rosto; false = costas da mão.
    var palmFacing: Bool? {
        guard let r = right, let w = points[.wrist], let i = points[.indexMCP], let l = points[.littleMCP], let ppm = pixelsPerMeter else { return nil }
        let a = i - w, b = l - w, area = (a.x * b.y - a.y * b.x) / (ppm * ppm)
        // de lado não dá para saber
        guard abs(area) > 0.0012 else { return nil }
        return (area < 0) == r
    }

    /// Meio do punho: média de todos os nós que dá para ver. Treme bem menos que um ponto só.
    var fist: SIMD2<Float>? {
        guard let w = points[.wrist], let k = knuckleRow else { return nil }
        return w * 0.2 + k * 0.8
    }
    var knuckleRow: SIMD2<Float>? {
        let q = [Joint.indexMCP, .middleMCP, .ringMCP, .littleMCP].compactMap { points[$0] }
        return q.count >= 2 ? q.reduce(.zero, +) / Float(q.count) : nil
    }
    var palm: SIMD2<Float>? {
        guard let a = points[.wrist], let b = points[.middleMCP] else { return nil }
        return a * 0.35 + b * 0.65
    }
}

/// Escolhe quais mãos são da pessoa que está usando o app e ignora as de quem passa.
struct HandOwner {
    struct Candidate {
        var position: SIMD3<Float>
        /// Distância da câmera, em metros.
        var depth: Float
        /// 1 = dedos para cima, -1 = mão pendurada.
        var up: Float
    }
    private struct Track { var position: SIMD3<Float>; var time: Double; var count: Int }
    private var mine: [Track] = []
    private var waiting: [Track] = []

    mutating func reset() { mine = []; waiting = [] }

    private static func near(_ t: Track, _ c: Candidate, _ now: Double) -> Float? {
        let d = simd_length(t.position - c.position)
        return d < 0.10 + 2.5 * Float(min(0.2, now - t.time)) ? d : nil
    }

    /// Índices das mãos da pessoa. A mão que já estava em uso tem prioridade sobre qualquer outra.
    mutating func pick(_ all: [Candidate], time now: Double, reach: Float, limit: Int) -> [Int] {
        mine.removeAll { now - $0.time > 0.4 }
        waiting.removeAll { now - $0.time > 0.25 }
        var used = Set<Int>(), out: [Int] = []
        for i in mine.indices {
            let best = all.indices.filter { !used.contains($0) && all[$0].depth < reach * 1.2 }
                .compactMap { k in Self.near(mine[i], all[k], now).map { (k, $0) } }.min { $0.1 < $1.1 }
            guard let (k, _) = best else { continue }
            used.insert(k); out.append(k)
            mine[i] = Track(position: all[k].position, time: now, count: 0)
        }
        // mão nova: precisa estar ao alcance, levantada, e aparecer três vezes seguidas
        var next: [Track] = []
        for k in all.indices.sorted(by: { all[$0].depth < all[$1].depth }) where !used.contains(k) {
            let c = all[k]
            guard c.depth < reach, c.up > -0.45 else { continue }
            let n = (waiting.filter { Self.near($0, c, now) != nil }.map(\.count).max() ?? 0) + 1
            if n >= 3, mine.count < limit {
                mine.append(Track(position: c.position, time: now, count: 0))
                out.append(k)
            } else { next.append(Track(position: c.position, time: now, count: n)) }
        }
        waiting = next
        if mine.count > limit { mine = Array(mine.prefix(limit)) }
        return Array(out.prefix(limit))
    }
}

/// Distância da mão sem tremer. O tamanho absoluto da mão oscila muito de um quadro para o outro;
/// a proporção entre dois quadros seguidos, não. Usa a proporção e corrige devagar pelo tamanho.
struct SteadyDepth {
    private static let joints: [HandSample.Joint] = [.wrist, .thumbCMC, .indexMCP, .middleMCP, .ringMCP, .littleMCP]
    private var points: [HandSample.Joint: SIMD2<Float>] = [:]
    private var depth: Float?
    private var time = 0.0

    mutating func reset() { depth = nil; points = [:] }
    mutating func update(_ h: HandSample, raw: Float) -> Float {
        defer { points = h.points; time = h.time }
        // medida de verdade: só alisa de leve
        if h.lidar != nil { if h.time == time, let d = depth { return d }; let d = depth.map { abs($0 - raw) < 0.25 ? $0 + (raw - $0) * 0.45 : raw } ?? raw; depth = d; return d }
        guard let d = depth, h.time > time, h.time - time < 0.25 else {
            if h.time == time, let d = depth { return d }
            depth = raw
            return raw
        }
        var r: [Float] = []
        for (i, a) in Self.joints.enumerated() {
            for b in Self.joints[(i + 1)...] {
                guard let p = h.points[a], let q = h.points[b], let p0 = points[a], let q0 = points[b] else { continue }
                let l = simd_length(p - q), l0 = simd_length(p0 - q0)
                if l > 12, l0 > 12 { r.append(l / l0) }
            }
        }
        guard r.count >= 5 else { depth = raw; return raw }
        r.sort()
        // média do miolo: ignora os pares que pularam
        let mid = r[(r.count / 4)..<(r.count - r.count / 4)], k = max(0.7, min(1.4, mid.reduce(0, +) / Float(mid.count)))
        let guess = d / k, off = abs(raw - guess) / max(guess, 0.05)
        let out = guess + (raw - guess) * (off > 0.35 ? 0.4 : 0.05)
        depth = out
        return out
    }
}

/// Procura a mão numa fila separada, para a tela não travar.
final class HandTracker {
    private let queue = DispatchQueue(label: "maos", qos: .userInteractive)
    private let request: VNDetectHumanHandPoseRequest = {
        let r = VNDetectHumanHandPoseRequest()
        r.maximumHandCount = 4
        return r
    }()
    /// Menos mãos procuradas = menos conta.
    /// Segurando um Joy-Con os dedos somem atrás dele: bastam o punho e os nós dos dedos.
    var gripping = false { didSet { if gripping != oldValue { let g = gripping; queue.async { self.grip = g } } } }
    private var grip = false
    /// Lê a mão em todos os quadros.
    var fast = false
    static let knuckles: Set<HandSample.Joint> = [.wrist, .thumbCMC, .indexMCP, .middleMCP, .ringMCP, .littleMCP]
    static func enough(_ p: [HandSample.Joint: SIMD2<Float>], grip: Bool) -> Bool {
        p.count >= 12 || (grip && p[.wrist] != nil && p[.middleMCP] != nil && p.keys.filter { knuckles.contains($0) }.count >= 4)
    }
    var few = false { didSet { if few != oldValue { let n = few ? 2 : 4; queue.async { self.request.maximumHandCount = n } } } }
    private var busy = false
    private var lastRun = -1.0, lastFound = -10.0

    /// Economia: sem mão na frente, procura 7 vezes por segundo; com mão, 30.
    static func due(_ now: Double, lastRun: Double, lastFound: Double, economy: Bool) -> Bool {
        guard economy else { return true }
        return now - lastRun >= (now - lastFound < 1 ? 0.030 : 0.14)
    }
    var onResult: (([HandSample]) -> Void)?

    /// Chamar na thread principal.
    func process(_ buffer: CVPixelBuffer, time: Double, camera: simd_float4x4, intrinsics: simd_float3x3, depth: CVPixelBuffer? = nil, sure: CVPixelBuffer? = nil) {
        guard !busy, HandTracker.due(time, lastRun: lastRun, lastFound: gripping ? time : lastFound, economy: !fast) else { return }
        lastRun = time
        busy = true
        queue.async { [weak self] in
            guard let self else { return }
            var samples: [HandSample] = []
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up)
            let found = (try? handler.perform([self.request])) != nil ? self.request.results ?? [] : []
            let map = found.isEmpty ? nil : depth.flatMap { DepthMap($0, sure: sure) }
            for hand in found {
                guard let all = try? hand.recognizedPoints(.all) else { continue }
                let w = Float(CVPixelBufferGetWidth(buffer)), h = Float(CVPixelBufferGetHeight(buffer))
                var pts: [HandSample.Joint: SIMD2<Float>] = [:]
                for (name, p) in all where p.confidence > (self.grip && Self.knuckles.contains(name) ? 0.12 : 0.3) {
                    pts[name] = SIMD2(Float(p.location.x) * w, (1 - Float(p.location.y)) * h)
                }
                if Self.enough(pts, grip: self.grip) {
                    var s = HandSample(time: time, camera: camera, intrinsics: intrinsics, points: pts, right: hand.chirality == .unknown ? nil : hand.chirality == .right)
                    if let map { s.measure(map, width: w, height: h) }
                    samples.append(s)
                }
            }
            DispatchQueue.main.async {
                self.busy = false
                if !samples.isEmpty { self.lastFound = time }
                self.onResult?(samples)
            }
        }
    }
}
