import ARKit
import CoreML
import Vision
import simd

/// Lê a sala com a câmera: a rede neural diz o que está perto ou longe e o ARKit dá a medida certa.
final class DepthScanner {
    private var model: VNCoreMLModel?, loading = false, busy = false, last = 0.0
    private let queue = DispatchQueue(label: "leitura", qos: .userInitiated)
    private(set) var good = 0, tried = 0
    /// Sem a rede neural sobra a leitura do ARKit, mais pobre.
    var hasModel: Bool { model != nil }

    func prepare() {
        guard model == nil, !loading else { return }
        loading = true
        queue.async { [weak self] in
            let m = Self.load()
            DispatchQueue.main.async { self?.model = m; self?.loading = false }
        }
    }
    static func load() -> VNCoreMLModel? {
        guard let u = Bundle(for: DepthScanner.self).urls(forResourcesWithExtension: "mlmodelc", subdirectory: nil)?.first(where: { $0.lastPathComponent.contains("Depth") }) else { return nil }
        let c = MLModelConfiguration(); c.computeUnits = .all
        return (try? MLModel(contentsOf: u, configuration: c)).flatMap { try? VNCoreMLModel(for: $0) }
    }
    /// Um quadro. local = do mundo para o lugar do jogo; o resultado volta na fila principal.
    /// Com LiDAR não precisa adivinhar: lê a sala direto do sensor.
    private func measure(_ f: ARFrame, _ d: ARDepthData, local: (SIMD3<Float>) -> SIMD3<Float>, done: ([(p: SIMD3<Float>, color: SIMD3<Float>, w: Float)]) -> Void) {
        guard f.timestamp - last > 0.12, case .normal = f.camera.trackingState, let m = DepthMap(d.depthMap, sure: d.confidenceMap) else { return }
        last = f.timestamp; good += 1
        let size = f.camera.imageResolution, t = f.camera.transform
        done(m.points(f.camera.intrinsics, width: Float(size.width), height: Float(size.height)).filter { simd_length($0) > 0.75 }.map { (local((t * SIMD4($0, 1)).xyz), SIMD3(0.55, 0.62, 0.66), 1.2) })
    }
    func read(_ f: ARFrame, floor: Float?, local: @escaping (SIMD3<Float>) -> SIMD3<Float>, done: @escaping ([(p: SIMD3<Float>, color: SIMD3<Float>, w: Float)]) -> Void) {
        if let d = f.sceneDepth { measure(f, d, local: local, done: done); return }
        guard !busy, f.timestamp - last > 0.22, case .normal = f.camera.trackingState else { return }
        last = f.timestamp
        let cam = f.camera.transform, K = f.camera.intrinsics, image = f.capturedImage, cloud = f.rawFeaturePoints?.points ?? []
        let W = Float(CVPixelBufferGetWidth(image)), H = Float(CVPixelBufferGetHeight(image)), inv = cam.inverse
        // pontos que o ARKit já mediu, na imagem: x, y (0 a 1) e distância
        var known: [(SIMD2<Float>, Float)] = []
        for p in cloud { let q = inv * SIMD4(p, 1), z = -q.z; guard z > 0.3, z < 6 else { continue }; let px: Float = K[0][0] * q.x / z + K[2][0], py: Float = K[2][1] - K[1][1] * q.y / z, u = SIMD2<Float>(px / W, py / H); if u.x > 0.02, u.x < 0.98, u.y > 0.02, u.y < 0.98 { known.append((u, z)) } }
        guard let model, good > 0 || tried < 14 else { // sem a rede, ou ela não ajuda neste aparelho
            done(cloud.filter { simd_length($0 - cam.columns.3.xyz) < 4 }.map { (local($0), SIMD3(0.5, 0.7, 0.8), 2.5) }); return
        }
        guard known.count >= 8 else { return }
        busy = true; tried += 1
        queue.async { [weak self] in
            let out = Self.points(model, image, known, cam, K, W, H, floor)
            DispatchQueue.main.async { self?.busy = false; if let out { self?.good += 1; done(out.map { (local($0.0), $0.1, 1) }) } }
        }
    }
    static func infer(_ model: VNCoreMLModel, _ image: CVPixelBuffer) -> (map: [Float], w: Int, h: Int)? {
        let r = VNCoreMLRequest(model: model); r.imageCropAndScaleOption = .scaleFill
        try? VNImageRequestHandler(cvPixelBuffer: image).perform([r])
        if let b = (r.results?.first as? VNPixelBufferObservation)?.pixelBuffer { return floats(b) }
        if let m = (r.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue, m.shape.count >= 2 { let h = m.shape[m.shape.count - 2].intValue, w = m.shape[m.shape.count - 1].intValue; return ((0..<(w * h)).map { m[$0].floatValue }, w, h) }
        return nil
    }
    private static func floats(_ b: CVPixelBuffer) -> (map: [Float], w: Int, h: Int)? {
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard let a = CVPixelBufferGetBaseAddress(b) else { return nil }
        let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), row = CVPixelBufferGetBytesPerRow(b), t = CVPixelBufferGetPixelFormatType(b)
        var o = [Float](repeating: 0, count: w * h)
        for y in 0..<h { let l = a + y * row; for x in 0..<w {
            switch t {
            case kCVPixelFormatType_OneComponent16Half: o[y * w + x] = half(l.load(fromByteOffset: x * 2, as: UInt16.self))
            case kCVPixelFormatType_OneComponent32Float: o[y * w + x] = l.load(fromByteOffset: x * 4, as: Float.self)
            default: o[y * w + x] = Float(l.load(fromByteOffset: x, as: UInt8.self)) / 255
            } } }
        return (o, w, h)
    }
    /// Número de 16 bits para Float (o simulador em Intel não tem Float16).
    static func half(_ h: UInt16) -> Float {
        let s: Float = h & 0x8000 != 0 ? -1 : 1, e = Int(h >> 10 & 31), m = Float(h & 1023) / 1024
        return e == 0 ? s * m * 6.1035e-5 : (e == 31 ? 0 : s * (1 + m) * Float(sign: .plus, exponent: e - 15, significand: 1))
    }
    private static func points(_ model: VNCoreMLModel, _ image: CVPixelBuffer, _ known: [(SIMD2<Float>, Float)], _ cam: simd_float4x4, _ K: simd_float3x3, _ W: Float, _ H: Float, _ floor: Float?) -> [(SIMD3<Float>, SIMD3<Float>)]? {
        guard let d = infer(model, image) else { return nil }
        func at(_ u: SIMD2<Float>) -> Float { d.map[min(d.h - 1, Int(u.y * Float(d.h))) * d.w + min(d.w - 1, Int(u.x * Float(d.w)))] }
        guard let fit = DepthFit.solve(known.map { (at($0.0), 1 / $0.1) }) else { return nil }
        CVPixelBufferLockBaseAddress(image, .readOnly); defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        let eye = cam.columns.3.xyz
        var o: [(SIMD3<Float>, SIMD3<Float>)] = []
        let nx = 76, ny = 57
        for j in 1..<ny { for i in 1..<nx {
            let u = SIMD2(Float(i) / Float(nx), Float(j) / Float(ny)), v = at(u), q = fit.a * v + fit.b
            guard q > 0.22, q < 3.3 else { continue }
            // beirada de objeto engana: pula
            let sx: Float = abs(at(u + SIMD2<Float>(0.012, 0)) - v), sy: Float = abs(at(u + SIMD2<Float>(0, 0.016)) - v), e: Float = max(sx, sy) * fit.a; if e > q * 0.10 { continue }
            var z = 1 / q
            let rx: Float = (u.x * W - K[2][0]) / K[0][0], ry: Float = (K[2][1] - u.y * H) / K[1][1], r = SIMD3<Float>(rx, ry, -1), dir = (cam * SIMD4(r, 0)).xyz
            // se bate quase no chão, é chão
            if let f = floor, dir.y < -0.05 { let t = (f - eye.y) / dir.y; if abs(z - t) < t * 0.09 { z = t } }
            o.append((eye + dir * z, color(image, u)))
        } }
        return o
    }
    private static func color(_ b: CVPixelBuffer, _ u: SIMD2<Float>) -> SIMD3<Float> {
        guard CVPixelBufferGetPlaneCount(b) > 1, let y = CVPixelBufferGetBaseAddressOfPlane(b, 0), let c = CVPixelBufferGetBaseAddressOfPlane(b, 1) else { return SIMD3(0.6, 0.6, 0.6) }
        let x = min(CVPixelBufferGetWidth(b) - 2, Int(u.x * Float(CVPixelBufferGetWidth(b)))), k = min(CVPixelBufferGetHeight(b) - 2, Int(u.y * Float(CVPixelBufferGetHeight(b))))
        let Y = Float(y.load(fromByteOffset: k * CVPixelBufferGetBytesPerRowOfPlane(b, 0) + x, as: UInt8.self)) / 255, o = k / 2 * CVPixelBufferGetBytesPerRowOfPlane(b, 1) + x / 2 * 2
        let B = Float(c.load(fromByteOffset: o, as: UInt8.self)) / 255 - 0.5, R = Float(c.load(fromByteOffset: o + 1, as: UInt8.self)) / 255 - 0.5
        let red: Float = Y + 1.402 * R, green: Float = Y - 0.344 * B - 0.714 * R, blue: Float = Y + 1.772 * B
        return simd_clamp(SIMD3<Float>(red, green, blue), SIMD3(repeating: 0), SIMD3(repeating: 1))
    }
}
