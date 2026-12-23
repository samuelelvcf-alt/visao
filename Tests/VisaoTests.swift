import XCTest
import simd
@testable import Visao

final class VisaoTests: XCTestCase {
    let lens = EyeLens(f: 500, cx: 200, cy: 150)

    func testJanelaNoCentroETamanhoCerto() {
        let pose = Pose.facing(.zero, at: SIMD3(0, 0, -1))
        let m = Projection.transform(pose: pose, metersPerPoint: 0.001, size: CGSize(width: 400, height: 200), camera: matrix_identity_float4x4, eyeOffset: 0, lens: lens)!
        let c = Projection.apply(m, .zero), r = Projection.apply(m, CGPoint(x: 200, y: -100))
        XCTAssertEqual(c.x, 200, accuracy: 0.01); XCTAssertEqual(c.y, 150, accuracy: 0.01)
        XCTAssertEqual(r.x, 300, accuracy: 0.01); XCTAssertEqual(r.y, 100, accuracy: 0.01)
    }
    func testJanelaFicaParadaQuandoACabecaVira() {
        let pose = Pose.facing(.zero, at: SIMD3(0, 0, -1))
        let cam = simd_float4x4(simd_quatf(angle: 0.2, axis: SIMD3(0, 1, 0))) // vira para a esquerda
        let m = Projection.transform(pose: pose, metersPerPoint: 0.001, size: CGSize(width: 400, height: 200), camera: cam, eyeOffset: 0, lens: lens)!
        XCTAssertEqual(Projection.apply(m, .zero).x, 200 + 500 * tan(0.2), accuracy: 0.1)
    }
    func testAtrasDaPessoaSome() {
        let pose = Pose.facing(.zero, at: SIMD3(0, 0, 1))
        XCTAssertNil(Projection.transform(pose: pose, metersPerPoint: 0.001, size: CGSize(width: 400, height: 200), camera: matrix_identity_float4x4, eyeOffset: 0, lens: lens))
    }
    func testMiraAcertaOPonto() {
        let pose = Pose.facing(.zero, at: SIMD3(0.1, 0, -1))
        let h = pose.hit(origin: .zero, direction: simd_normalize(pose.position + pose.right * 0.1 + pose.up * 0.05))!
        XCTAssertEqual(h.x, 0.1, accuracy: 1e-4); XCTAssertEqual(h.y, 0.05, accuracy: 1e-4)
    }

    private func run(_ d: (Double) -> Float, side: (Double) -> Float = { _ in 0 }, pointing: (Double) -> Bool = { _ in true }) -> Int {
        var p = PushDetector(), n = 0
        for i in 0..<60 {
            let t = Double(i) / 30
            let jitter = Float(sin(Double(i) * 2.3)) * 0.003
            if p.update(t: t, pointing: pointing(t), distance: d(t) + jitter, at: .zero, side: SIMD3(side(t), 0, 0)).clickAt != nil { n += 1 }
        }
        return n
    }
    func testAfundarClicaUmaVez() { XCTAssertEqual(run { t in t < 1 ? 0.2 : (t < 1.2 ? 0.2 - Float(t - 1) * 0.25 : (t < 1.5 ? 0.15 : 0.2)) }, 1) }
    func testDoisCliques() { XCTAssertEqual(run { t in (t > 0.5 && t < 0.8) || (t > 1.3 && t < 1.6) ? 0.15 : 0.2 }, 2) }
    func testParadoNaoClica() { XCTAssertEqual(run { _ in 0.2 }, 0) }
    func testDeslizarNaoClica() { XCTAssertEqual(run({ t in 0.2 - Float(t) * 0.05 }, side: { Float($0) * 0.4 }), 0) }
    func testSemApontarNaoClica() { XCTAssertEqual(run({ t in t > 1 ? 0.12 : 0.2 }, pointing: { _ in false }), 0) }
}
