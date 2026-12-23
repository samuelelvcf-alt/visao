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
    func depth(handScale: Float) -> Float? { pixelsPerMeter.map { intrinsics[0][0] / $0 * handScale } }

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

    var palm: SIMD2<Float>? {
        guard let a = points[.wrist], let b = points[.middleMCP] else { return nil }
        return a * 0.35 + b * 0.65
    }
}

/// Procura a mão numa fila separada, para a tela não travar.
final class HandTracker {
    private let queue = DispatchQueue(label: "maos", qos: .userInteractive)
    private let request: VNDetectHumanHandPoseRequest = {
        let r = VNDetectHumanHandPoseRequest()
        r.maximumHandCount = 2
        return r
    }()
    private var busy = false
    var onResult: (([HandSample]) -> Void)?

    /// Chamar na thread principal.
    func process(_ buffer: CVPixelBuffer, time: Double, camera: simd_float4x4, intrinsics: simd_float3x3) {
        guard !busy else { return }
        busy = true
        queue.async { [weak self] in
            guard let self else { return }
            var samples: [HandSample] = []
            let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up)
            let found = (try? handler.perform([self.request])) != nil ? self.request.results ?? [] : []
            for hand in found {
                guard let all = try? hand.recognizedPoints(.all) else { continue }
                let w = Float(CVPixelBufferGetWidth(buffer)), h = Float(CVPixelBufferGetHeight(buffer))
                var pts: [HandSample.Joint: SIMD2<Float>] = [:]
                for (name, p) in all where p.confidence > 0.3 {
                    pts[name] = SIMD2(Float(p.location.x) * w, (1 - Float(p.location.y)) * h)
                }
                if pts.count >= 12 { samples.append(HandSample(time: time, camera: camera, intrinsics: intrinsics, points: pts)) }
            }
            DispatchQueue.main.async {
                self.busy = false
                self.onResult?(samples)
            }
        }
    }
}
