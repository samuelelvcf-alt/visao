import ARKit
import simd

/// O sensor de distância dos iPhones Pro.
enum Lidar {
    static let here: Bool = ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)
}

/// Uma foto de distâncias: cada ponto diz a quantos metros está.
struct DepthMap {
    var w: Int, h: Int, far: [Float], sure: [UInt8]

    init(w: Int, h: Int, far: [Float], sure: [UInt8]) { self.w = w; self.h = h; self.far = far; self.sure = sure }
    init?(_ d: CVPixelBuffer, sure s: CVPixelBuffer?) {
        guard CVPixelBufferGetPixelFormatType(d) == kCVPixelFormatType_DepthFloat32 else { return nil }
        w = CVPixelBufferGetWidth(d); h = CVPixelBufferGetHeight(d)
        far = [Float](repeating: 0, count: w * h); sure = [UInt8](repeating: 2, count: w * h)
        CVPixelBufferLockBaseAddress(d, .readOnly); defer { CVPixelBufferUnlockBaseAddress(d, .readOnly) }
        guard let a = CVPixelBufferGetBaseAddress(d) else { return nil }
        let row = CVPixelBufferGetBytesPerRow(d)
        far.withUnsafeMutableBytes { o in for y in 0..<h { memcpy(o.baseAddress! + y * w * 4, a + y * row, w * 4) } }
        if let s, CVPixelBufferGetWidth(s) == w, CVPixelBufferGetHeight(s) == h {
            CVPixelBufferLockBaseAddress(s, .readOnly); defer { CVPixelBufferUnlockBaseAddress(s, .readOnly) }
            if let b = CVPixelBufferGetBaseAddress(s) { let r = CVPixelBufferGetBytesPerRow(s); sure.withUnsafeMutableBytes { o in for y in 0..<h { memcpy(o.baseAddress! + y * w, b + y * r, w) } } }
        }
    }
    /// Distância em volta de um lugar da imagem (0 a 1): o valor do meio, sem os pontos duvidosos.
    func at(_ u: SIMD2<Float>, radius r: Int = 2) -> Float? {
        let x = Int(u.x * Float(w)), y = Int(u.y * Float(h)); var v: [Float] = []
        guard x >= 0, y >= 0, x < w, y < h else { return nil }
        for j in max(0, y - r)...min(h - 1, y + r) { for i in max(0, x - r)...min(w - 1, x + r) { let k = j * w + i; if sure[k] > 0, far[k] > 0.12, far[k] < 6 { v.append(far[k]) } } }
        guard v.count >= max(3, (2 * r + 1) * (2 * r + 1) / 3) else { return nil }
        v.sort()
        // na beira da mão metade dos pontos é a parede de trás: vale o lado de cá
        return v[v.count / 3]
    }
    /// Pontos da sala no lugar da câmera.
    func points(_ K: simd_float3x3, width W: Float, height H: Float, step: Int = 4) -> [SIMD3<Float>] {
        var o: [SIMD3<Float>] = []; o.reserveCapacity(w * h / step / step)
        for j in stride(from: step / 2, to: h, by: step) { for i in stride(from: step / 2, to: w, by: step) {
            let k = j * w + i, d = far[k]; guard sure[k] > 1, d > 0.3, d < 4.5 else { continue }
            let x: Float = (Float(i) + 0.5) / Float(w) * W, y: Float = (Float(j) + 0.5) / Float(h) * H
            o.append(SIMD3((x - K[2][0]) / K[0][0] * d, -(y - K[2][1]) / K[1][1] * d, -d))
        } }
        return o
    }
}

extension HandSample {
    /// Mede a mão com o LiDAR: a distância dela e a do punho e dos nós separadas, que dão a inclinação.
    mutating func measure(_ m: DepthMap, width W: Float, height H: Float) {
        func look(_ p: SIMD2<Float>?) -> Float? { p.flatMap { m.at($0 / SIMD2(W, H)) } }
        let k = [Joint.indexMCP, .middleMCP, .ringMCP, .littleMCP].compactMap { look(points[$0]) }.sorted()
        guard k.count >= 2 else { return }
        // o sensor vê a pele; a junta fica um pouco para dentro
        let near = k[(k.count - 1) / 2] + 0.012
        if let b = bones, near < b * 0.5 || near > b * 1.8 { return } // leu a parede, não a mão
        lidar = near; knuckleAt = near
        if let q = look(points[.wrist]).map({ $0 + 0.012 }), abs(q - near) < 0.11 { wristAt = q }
    }
}

/// Quais sensores pesados ligar agora.
struct Senses: Equatable {
    /// Recorte de pessoas da Apple e distância do LiDAR.
    var people = false, laser = false
    struct Why { var room: Bool, hand: Bool, skeleton: Bool, saver: Int, warm: Bool, lidar: Bool, game: Int?, reads: Bool }
    static func now(_ w: Why) -> Senses {
        guard w.room else { return Senses() }
        return Senses(people: w.skeleton && w.hand && !w.warm && (w.saver < 2 || w.game == nil),
                      laser: w.lidar && w.saver < 2 && (w.reads || (!w.warm && w.game.map { SceneRenderer.hidden.contains($0) } ?? false)))
    }
}
