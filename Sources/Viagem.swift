import CoreLocation
import Foundation
import simd

/// Trava para carro em movimento: usa só o giro do iPhone (o carro andando não conta).
/// Quem diz que o carro fez uma curva é o GPS; virar a cabeça nunca mexe nas janelas.
struct CarLock {
    /// Quanto o carro já girou, em radianos.
    private(set) var turned: Float = 0
    private var goal: Float = 0, hold: Float = 0, rate: Float = 0
    private var last: Float?, lastTime = 0.0, slow = true

    mutating func reset() { self = CarLock() }
    static func wrap(_ a: Float) -> Float { a - 2 * .pi * (a / (2 * .pi)).rounded() }

    /// Direção do carro pelo GPS, em graus no sentido do relógio. nil = parado ou sem sinal.
    mutating func gps(_ course: Double?, at t: Double) {
        guard let course else { slow = true; rate = 0; return }
        let c = Self.wrap(Float(-course * .pi / 180))
        defer { last = c; lastTime = t; slow = false }
        guard let l = last, t > lastTime else { rate = 0; return }
        let d = Self.wrap(c - l), v = d / Float(t - lastTime)
        // esquina feita bem devagar: o GPS só conta quando o carro volta a andar
        if slow || t - lastTime > 4 { rate = 0; if t - lastTime < 40, abs(d) < 2.3 { goal += d }; return }
        // carro nenhum gira tão rápido: é erro do GPS ou marcha a ré
        guard abs(v) < 0.8 else { rate = 0; return }
        goal += d
        rate += (v - rate) * 0.6
    }
    /// A cada quadro: o giro a descontar da câmera.
    mutating func update(at t: Double, dt: Float) -> Float {
        // o GPS conta com atraso: adianta um pouco no meio da curva
        let ahead = slow ? 0 : rate * Float(min(1.8, max(0, t - lastTime) + 0.9)), want = goal + ahead
        // o tremor do GPS na reta não mexe em nada
        let off = want - hold
        if abs(off) > 0.05 { hold = want - (off < 0 ? -0.05 : 0.05) }
        turned += (hold - turned) * min(1, max(0, dt) / 0.45)
        return turned
    }

    /// Câmera sem andar e sem as curvas do carro.
    static func fix(_ c: simd_float4x4, turned a: Float) -> simd_float4x4 {
        var m = simd_float4x4(simd_quatf(angle: -a, axis: SIMD3(0, 1, 0))) * c
        m.columns.3 = SIMD4(0, 0, 0, 1)
        return m
    }
}

/// GPS do carro. Só fica ligado no modo viagem.
final class CarCompass: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    var onCourse: ((Double?) -> Void)?
    override init() { super.init(); manager.delegate = self; manager.activityType = .automotiveNavigation; manager.desiredAccuracy = kCLLocationAccuracyBest }
    func start() {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        manager.startUpdatingLocation()
    }
    func stop() { manager.stopUpdatingLocation() }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {}
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let p = l.last else { return }
        // abaixo de uns 11 km/h a direção do GPS não vale nada
        onCourse?(p.speed > 3 && p.course >= 0 && p.courseAccuracy >= 0 && p.courseAccuracy < 30 ? p.course : nil)
    }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { onCourse?(nil) }
}

/// Mira da mão: sai do olho e passa logo acima de onde o polegar e o indicador se encontram.
/// Assim a pinça clica no que está na frente dos dedos.
struct HandRay {
    private var filter: OneEuro
    init(minCutoff: Float = 1.3, beta: Float = 9) { filter = OneEuro(minCutoff: minCutoff, beta: beta) }
    private var past: [(t: Double, d: SIMD3<Float>)] = []
    private var fix = SIMD3<Float>(repeating: 0)
    private(set) var origin = SIMD3<Float>(repeating: 0), direction = SIMD3<Float>(0, 0, -1)
    var isReady: Bool { !past.isEmpty }
    /// Quanto acima dos dedos, em metros.
    static let lift: Float = 0.022

    mutating func reset() { filter.reset(); past = []; fix = .zero }

    mutating func update(fingers k: SIMD3<Float>, eye: SIMD3<Float>, up: SIMD3<Float>, lift: Float = HandRay.lift, at t: Double) {
        let v = k + up * lift - eye
        guard simd_length(v) > 0.05 else { return }
        let d = simd_normalize(filter.filter(simd_normalize(v), at: t))
        past.append((t, d)); past.removeAll { t - $0.t > 0.2 }
        origin = eye; direction = simd_normalize(d + fix)
    }
    /// Fechar os dedos mexe um pouco a mão: vale para onde ela apontava um instante antes.
    mutating func pinched(at t: Double) {
        guard let now = past.last?.d, let old = past.first(where: { t - $0.t <= 0.12 })?.d else { return }
        fix = old - now
        // mexeu muito: a pessoa estava mirando, não foi o fechar dos dedos
        if simd_length(fix) > 0.06 { fix = .zero }
        direction = simd_normalize(now + fix)
    }
    mutating func released() { fix = .zero }
}
