import AVFoundation
import UIKit
import simd

/// Um canto do quarto com direção própria (onde a pessoa estava e para onde olhava).
struct LocalFrame {
    var origin = SIMD3<Float>(repeating: 0)
    var yaw: Float = 0

    private static func turn(_ v: SIMD3<Float>, _ a: Float) -> SIMD3<Float> {
        SIMD3(cos(a) * v.x - sin(a) * v.z, v.y, sin(a) * v.x + cos(a) * v.z)
    }
    func local(_ p: SIMD3<Float>) -> SIMD3<Float> { Self.turn(p - origin, yaw) }
    func localDir(_ d: SIMD3<Float>) -> SIMD3<Float> { Self.turn(d, yaw) }
    func world(_ p: SIMD3<Float>) -> SIMD3<Float> { Self.turn(p, -yaw) + origin }
    var data: SIMD4<Float> { SIMD4(origin, yaw) }
}

struct Place {
    var id: Int
    var name: String
    var symbol: String
    var top: UInt32
    var bottom: UInt32
    static let all = [
        Place(id: 1, name: "Espaço sideral", symbol: "sparkles", top: 0x5B2C9D, bottom: 0x0B0D26),
        Place(id: 2, name: "Praia", symbol: "beach.umbrella.fill", top: 0xF2A65A, bottom: 0x1F8A8C),
        Place(id: 3, name: "Floresta", symbol: "tree.fill", top: 0x7FB04A, bottom: 0x1F4A22),
        Place(id: 4, name: "Neve e aurora", symbol: "snowflake", top: 0x1FA873, bottom: 0x1B2F5C),
        Place(id: 5, name: "Lua", symbol: "moon.stars.fill", top: 0x8B8B90, bottom: 0x1A1A1F),
        Place(id: 6, name: "Fundo do mar", symbol: "fish.fill", top: 0x1FA3B8, bottom: 0x0A3A5C),
        Place(id: 7, name: "Acima das nuvens", symbol: "cloud.sun.fill", top: 0xF08A5D, bottom: 0x6A4C93),
        Place(id: 8, name: "Cidade do futuro", symbol: "building.2.fill", top: 0xE0359A, bottom: 0x1B1340)
    ]
}

/// O mundo em volta: ambiente, transição e buraco negro.
struct WorldState {
    enum Phase: Equatable { case still, waitingHand, growing, cracking, dissolving, leaving }
    private(set) var env = 0
    private(set) var phase = Phase.still
    private(set) var mix: Float = 0
    private(set) var crack: Float = 0
    var frame = LocalFrame()
    private(set) var hole = SIMD4<Float>(repeating: 0)
    private var grow: Float = 0

    var isActive: Bool { env != 0 || hole.w > 0 }
    /// O quarto não aparece mais atrás das janelas.
    var isImmersed: Bool { env != 0 && (mix > 0.5 || crack > 0.55) }
    var isSleep: Bool { env > 10 && env < 30 }
    var isCinema: Bool { env == CineState.env }
    var wantsHand: Bool { phase == .waitingHand || phase == .growing }

    mutating func go(to e: Int, frame f: LocalFrame) {
        env = e; frame = f; mix = 0; crack = 0; hole = .zero; grow = 0
        phase = e == 1 ? .waitingHand : .dissolving
        // a cama voadora começa dentro do quarto e decola dele
        if e == SleepPlace.fly { mix = 1; phase = .still }
        if e == 1 { env = 1 }
    }
    /// Atravessou um portal: já está lá.
    mutating func arrive(_ e: Int, frame f: LocalFrame) { env = e; frame = f; mix = e == 0 ? 0 : 1; crack = 0; hole = .zero; grow = 0; phase = .still }
    mutating func leave() { if env != 0 { phase = .leaving; if mix < 1 && crack > 0 { mix = 1 }; crack = 0; hole = .zero } }
    /// Pula a animação (usado nas fotos de teste).
    mutating func jump(crack c: Float?, hole h: SIMD4<Float> = .zero) { if let c { crack = c; hole = h; phase = .still } else { mix = 1; phase = .still } }

    /// palm = lugar da mão aberta no quarto, se estiver aberta.
    mutating func update(dt: Float, palm: SIMD3<Float>?) {
        switch phase {
        case .still: break
        case .dissolving:
            mix = min(1, mix + dt / (isSleep ? 6 : 2.6))
            if mix >= 1 { phase = .still }
        case .leaving:
            mix = max(0, mix - dt / 1.6)
            if mix <= 0 { env = 0; phase = .still }
        case .waitingHand, .growing:
            if let p = palm {
                let target = p + SIMD3(0, 0.13, 0)
                let at = grow == 0 ? target : hole.xyz + (target - hole.xyz) * min(1, dt * 9)
                grow = min(1, grow + dt / 3)
                phase = .growing
                hole = SIMD4(at, 0.006 + 0.036 * grow * grow)
                if grow >= 1 { phase = .cracking }
            } else if grow > 0 {
                // mão sumiu: o buraco negro encolhe até ela voltar
                grow = max(0, grow - dt / 2)
                hole.w = 0.006 + 0.036 * grow * grow
                if grow == 0 { hole = .zero; phase = .waitingHand }
            }
        case .cracking:
            crack += dt / 6.5
            hole.y += dt * 0.04
            if crack > 0.78 { hole.w = max(0, hole.w - dt * 0.05) }
            if crack >= 1 { crack = 0; mix = 1; hole = .zero; phase = .still }
        }
    }
}

/// Sons feitos por conta, sem arquivos.
final class Sound {
    static let shared = Sound()
    private var players: [String: AVAudioPlayer] = [:]
    private var ambient: AVAudioPlayer?
    private var ambientID = 0
    private let queue = DispatchQueue(label: "sons")
    private static let rate = 22050

    static func wav(_ s: [Float]) -> Data {
        var d = Data()
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + s.count * 2); d.append(contentsOf: Array("WAVEfmt ".utf8))
        u32(16); u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(s.count * 2)
        for v in s { withUnsafeBytes(of: Int16(max(-1, min(1, v)) * 32000).littleEndian) { d.append(contentsOf: $0) } }
        return d
    }
    private static func make(_ sec: Double, _ f: (Double) -> Double) -> [Float] {
        (0..<Int(sec * Double(rate))).map { Float(f(Double($0) / Double(rate))) }
    }
    private static func wave(_ hz: Double, _ t: Double) -> Double { sin(t * 2 * Double.pi * hz) }
    private static func noise(_ a: Double) -> Double { Double.random(in: -a...a) }

    private static func effect(_ n: String) -> [Float] {
        switch n {
        case "bola": return make(0.07) { t in wave(1150, t) * exp(-t * 70) * 0.8 }
        case "clique": return make(0.035) { t in wave(1800, t) * exp(-t * 160) * 0.35 }
        case "mesa": return make(0.08) { t in wave(620, t) * exp(-t * 60) * 0.7 }
        case "soco":
            return make(0.2) { t in
                let low: Double = wave(150 - 400 * t, t)
                let hit: Double = noise(0.5) * exp(-t * 60)
                return (low + hit) * exp(-t * 20)
            }
        case "dor":
            return make(0.35) { t in
                let low: Double = wave(70, t) + noise(0.4)
                return low * exp(-t * 11)
            }
        case "sino":
            return make(1.2) { t in
                var v: Double = wave(880, t)
                v += 0.6 * wave(1320, t)
                v += 0.4 * wave(2093, t)
                return v * exp(-t * 4) * 0.4
            }
        case "toque": return make(0.12) { t in (wave(420, t) + 0.5 * wave(910, t)) * exp(-t * 38) * 0.4 }
        case "trilho": return make(0.07) { t in (noise(0.5) + 0.6 * wave(210, t)) * exp(-t * 60) * 0.30 }
        case "tiro": return make(0.22) { t in wave(700 - 2200 * t, t) * exp(-t * 14) * 0.30 }
        case "laser": return make(0.16) { t in (wave(1900 - 8200 * t, t) + 0.15 * noise(1)) * exp(-t * 20) * 0.32 }
        case "sopro":
            var l = 0.0
            return make(0.45) { t in l += (noise(1) - l) * 0.18; return l * sin(min(1, t / 0.45) * Double.pi) * 1.1 }
        case "corte":
            var l = 0.0
            return make(0.22) { t in
                l += (noise(1) - l) * 0.5
                let a: Double = l * exp(-t * 22) * 0.9
                let b: Double = noise(0.6) * exp(-abs(t - 0.05) * 60) * 0.5
                return a + b
            }
        case "fogo":
            var l = 0.0
            return make(0.9) { t in l += (noise(1) - l) * 0.07; return l * 3.2 * min(1, t * 12) * exp(-t * 2.6) }
        case "splash":
            var l = 0.0
            return make(1.0) { t in l += (noise(1) - l) * 0.28; return l * exp(-t * 4) * (0.8 + 0.3 * wave(9, t)) }
        case "explode":
            var l = 0.0
            return make(1.1) { t in
                l += (noise(1) - l) * 0.05
                let a: Double = l * 5.5 * exp(-t * 4)
                let b: Double = wave(62 - 24 * t, t) * exp(-t * 5) * 0.7
                return a + b
            }
        case "portal": return make(1.2) { t in
                let up: Double = wave(180 + 420 * t, t) * 0.28
                let sh: Double = wave(1210, t) * wave(7, t) * 0.10
                return (up + sh + noise(0.05)) * sin(min(1, t / 1.2) * Double.pi) }
        case "rugido":
            var l = 0.0
            return make(1.6) { t in
                l += (noise(1) - l) * 0.10
                let g: Double = wave(58 + 10 * sin(t * 9), t) + 0.6 * wave(87, t)
                return (g * 0.45 + l * 1.8) * sin(min(1, t / 1.6) * Double.pi) * (0.75 + 0.25 * wave(23, t))
            }
        case "filhote": return make(0.42) { t in wave(620 + 520 * sin(t * 15), t) * sin(min(1, t / 0.42) * Double.pi) * 0.28 }
        case "nhac": return make(0.30) { t in
                let q: Double = t.truncatingRemainder(dividingBy: 0.15)
                return noise(0.8) * exp(-q * 45) * 0.8 }
        case "madeira": return make(0.09) { t in (wave(540, t) + 0.6 * wave(1130, t)) * exp(-t * 75) * 0.35 }
        case "quebra":
            var l = 0.0
            return make(0.55) { t in
                l += (noise(1) - l) * 0.22
                let crack: Bool = Double.random(in: 0...1) < 0.012 * exp(-t * 5)
                return l * 1.6 * exp(-t * 8) + (crack ? noise(0.9) : 0) }
        case "desaba":
            var l = 0.0
            return make(2.2) { t in
                l += (noise(1) - l) * 0.045
                let bump: Double = 0.6 + 0.4 * wave(11, t) * wave(3.7, t)
                let hit: Double = wave(46, t) * exp(-t * 3) * 0.4
                return l * 4.6 * bump * min(1, t * 9) * exp(-t * 1.6) + hit }
        case "trovao":
            var l = 0.0
            return make(2.8) { t in
                l += (noise(1) - l) * 0.035
                let snap: Double = noise(1) * exp(-t * 26) * 0.8
                return snap + l * 6.0 * exp(-t * 1.5) * (0.7 + 0.3 * wave(5, t)) }
        case "fantasma": return make(1.8) { t in
                let f: Double = 360 + 130 * sin(t * 3.2) + 14 * wave(6, t)
                let a: Double = sin(min(1, t / 1.8) * Double.pi)
                return (sin(t * 2 * Double.pi * f) + 0.4 * sin(t * 2 * Double.pi * f * 1.5)) * a * a * 0.22 }
        case "sussurro":
            var l = 0.0, p = 0.0
            return make(1.1) { t in
                let x = noise(1); l += (x - l) * 0.35; let h = l - p; p += (l - p) * 0.12
                let syl: Double = max(0, wave(3.6, t)) * sin(min(1, t / 1.1) * Double.pi)
                return h * syl * 0.75 }
        case "susto":
            var l = 0.0
            return make(1.0) { t in
                l += (noise(1) - l) * 0.3
                let s: Double = wave(820 + 300 * wave(17, t), t) + wave(1170, t) * 0.7
                return (s * 0.35 + l * 0.7) * exp(-t * 3.2) }
        case "coracao": return make(0.42) { t in
                let u: Double = t < 0.17 ? t : t - 0.17
                return wave(52, u) * exp(-u * 24) * (t < 0.17 ? 0.9 : 0.65) }
        case "sugou": return make(0.8) { t in (wave(260 + 1500 * t * t, t) * 0.25 + noise(0.18)) * sin(min(1, t / 0.8) * Double.pi) }
        case "ponto": return make(0.3) { t in wave(t < 0.12 ? 660 : 990, t) * exp(-t * 8) * 0.5 }
        default: // rachando
            var l = 0.0
            return make(6.5) { t in
                l += (noise(1) - l) * 0.03
                let snap: Bool = Double.random(in: 0...1) < 0.0012 * t
                var v: Double = l * 5 * min(1, t / 3)
                v += wave(38 + 5 * t, t) * 0.35 * min(1, t / 2)
                if snap { v += noise(1) }
                if t > 5.8 { v *= (6.5 - t) / 0.7 }
                return v * 0.7
            }
        }
    }

    private static func scenery(_ e: Int) -> [Float] {
        let len = e > 10 ? 36.0 : 16.0
        var l = 0.0, m = 0.0, deep = 0.0, drop = 0.0
        /// grilos: três toques curtos e uma pausa
        func cricket(_ t: Double, _ hz: Double, _ every: Double) -> Double {
            let q: Double = t.truncatingRemainder(dividingBy: every)
            guard q < 0.36 else { return 0 }
            let r: Double = q.truncatingRemainder(dividingBy: 0.12)
            return r < 0.07 ? wave(hz, t) * sin(r / 0.07 * Double.pi) : 0
        }
        // sobe e desce devagar, de 0 a 1, e volta certinho no fim
        func swell(_ n: Double, _ t: Double) -> Double { 0.5 + 0.5 * wave(n / len, t) }
        let birds: [(Double, Double)] = [(1.0, 2900), (1.3, 3300), (5.2, 2500), (5.4, 2500), (5.6, 2700), (9.7, 3600), (12.4, 3000), (12.65, 3400)]
        var s = make(len) { t -> Double in
            let w: Double = noise(1)
            l += (w - l) * 0.02
            m += (w - m) * 0.25
            var v = 0.0
            switch e {
            case 2: // ondas quebrando
                let a: Double = pow(swell(2, t), 2.5)
                let b: Double = pow(swell(3, t + 3), 3)
                v = l * 2.6 * (0.25 + a)
                v += m * 0.30 * (0.06 + a * 0.8 + b * 0.4)
            case 3: // mata com passarinhos
                v = m * 0.05 * (0.2 + 0.8 * swell(2, t)) + l * 0.7
                for (at, f) in birds {
                    let q: Double = t - at
                    if q > 0 && q < 0.14 {
                        let hz: Double = f + 900 * sin(q * 60)
                        v += wave(hz, q) * sin(q / 0.14 * Double.pi) * 0.10
                    }
                }
            case 4: v = l * 2.2 * (0.15 + 0.7 * swell(1, t) + 0.15 * swell(3, t))
            case 6: v = l * 2.4 + wave(55, t) * 0.12 * swell(2, t)
            case 7: v = l * 1.7 * (0.4 + 0.6 * swell(2, t))
            case 9: // vento forte, chuva e mar bravo
                let gust: Double = 0.45 + 0.55 * swell(2, t) * swell(3, t + 1)
                let sea: Double = pow(swell(3, t), 2)
                deep += (w - deep) * 0.05
                v = l * 3.2 * (0.35 + 0.9 * sea)
                v += m * 0.16 + w * 0.035
                v += deep * 1.1 * gust
            case 10: // ondas grandes e calmas
                let a: Double = pow(swell(2, t), 2.2)
                let b: Double = pow(swell(3, t + 5), 3)
                v = l * 2.8 * (0.22 + a)
                v += m * 0.24 * (0.05 + a * 0.8 + b * 0.35)
            case 11, 16: // água calminha e noite
                let a: Double = pow(swell(5, t), 3)
                let b: Double = pow(swell(8, t + 2), 4)
                v = l * (0.55 + 0.9 * a)
                v += m * (0.012 + 0.05 * a + 0.045 * b)
                v += cricket(t, 3900, 2.4) * 0.007
            case 12: // chuva na água, com um trovão bem longe
                deep += (w - deep) * 0.006
                if Double.random(in: 0...1) < 0.006 { drop = Double.random(in: 0.2...0.7) }
                drop *= 0.985
                v = m * 0.30 + w * 0.045 + l * 1.1
                v += drop * w * 0.35
                let q: Double = t - 19
                if q > 0 && q < 9 { v += deep * 9 * sin(q / 9 * Double.pi) * (0.6 + 0.4 * wave(0.7, q)) }
            case 14, 15: v = l * (1.0 + 0.7 * swell(2, t) + 0.4 * swell(5, t))
            case 17: v = l * 1.9 + wave(48, t) * 0.10 * swell(2, t) + wave(72, t) * 0.05 * swell(3, t)
            case 18: v = l * (0.5 + 0.8 * swell(2, t)) + cricket(t, 3600, 4.0) * 0.006
            case 19:
                v = l * 0.6 + m * 0.02 * swell(2, t)
                v += cricket(t, 4200, 1.5) * 0.012
                v += cricket(t + 0.8, 3700, 2.25) * 0.010
            case 30: // lava
                if Double.random(in: 0...1) < 0.0012 { drop = Double.random(in: 0.3...0.9) }
                drop *= 0.996
                v = l * 2.3 + drop * m * 0.5 + wave(41, t) * 0.10 * swell(3, t)
            case 31: v = l * 1.6 * (0.6 + 0.4 * swell(4, t)) + m * 0.05 * pow(swell(7, t), 3) + wave(52, t) * 0.08 * swell(2, t)
            case 36: v = l * 1.1 + wave(49, t) * 0.12 * (0.5 + 0.5 * swell(9, t)) + wave(98, t) * 0.03
            case 39: v = l * 2.0 * (0.6 + 0.4 * swell(3, t)) + m * 0.09 * (0.4 + 0.6 * swell(5, t))
            case 8: v = l * 1.9 + wave(60, t) * 0.05
            default: // espaço
                v = wave(55, t)
                v += 0.7 * wave(82.5, t) * swell(1, t)
                v += 0.4 * wave(110, t) * swell(3, t)
                v = v * 0.13 + l * 0.4
            }
            return v
        }
        // emenda suave entre o fim e o começo
        let f = Int(0.5 * Double(rate)), n = s.count - f
        for i in 0..<f {
            let k = Float(i) / Float(f)
            s[i] = s[i] * k + s[n + i] * (1 - k)
        }
        return Array(s[0..<n])
    }

    func play(_ n: String) {
        queue.async {
            let p = self.players[n] ?? (n == "abertura" ? Bundle(for: Sound.self).url(forResource: n, withExtension: "m4a").flatMap { try? AVAudioPlayer(contentsOf: $0) } : try? AVAudioPlayer(data: Self.wav(Self.effect(n))))
            self.players[n] = p
            p?.currentTime = 0
            p?.play()
        }
    }
    /// Depois de uma ligação o iPhone deixa o som parado: liga de novo.
    func resume() { queue.async { try? AVAudioSession.sharedInstance().setActive(true); self.ambient?.play() } }
    /// Abaixa o som aos poucos, junto com a imagem.
    func fade(_ v: Float, over s: Double) { queue.async { self.ambient?.setVolume(v, fadeDuration: s) } }
    /// Volume do ambiente, escolhido na barra (0 a 1).
    private var level: Float = 1, base: Float = 0.8
    func loud(_ v: Float) { queue.async { self.level = v; self.ambient?.setVolume(self.base * v, fadeDuration: 0.1) } }
    func ambience(_ e: Int) {
        queue.async {
            guard e != self.ambientID else { return }
            self.ambientID = e
            self.ambient?.setVolume(0, fadeDuration: 0.8)
            guard e != 0, let p = try? AVAudioPlayer(data: Self.wav(Self.scenery(e))) else { self.ambient = nil; return }
            p.numberOfLoops = -1
            p.volume = 0
            p.play()
            self.base = e > 10 ? 0.6 : 0.8
            p.setVolume(self.base * self.level, fadeDuration: 3)
            self.ambient = p
        }
    }
}

final class PlacesPanel: Panel {
    /// Número combinado para abrir a aba Sono.
    static let sleep = 100
    init(go: @escaping (Int) -> Void) {
        super.init(appID: "multiverso", title: "Multiverso", size: CGSize(width: 1040, height: 700), width: 0.62)
        let w = (content.bounds.width - 60) / 4, h: CGFloat = 214
        for (i, p) in Place.all.enumerated() {
            let b = VButton(symbol: p.symbol, size: 62) { go(p.id) }
            b.accessibilityLabel = p.name
            b.frame = CGRect(x: 12 + CGFloat(i % 4) * (w + 12), y: 6 + CGFloat(i / 4) * (h + 12), width: w, height: h)
            b.clipsToBounds = true
            let g = CAGradientLayer()
            g.colors = [AppInfo.c(p.top).cgColor, AppInfo.c(p.bottom).cgColor]
            g.frame = b.bounds
            b.layer.insertSublayer(g, at: 0)
            let l = UILabel(frame: CGRect(x: 6, y: h - 54, width: w - 12, height: 40))
            l.text = p.name; l.textColor = .white; l.textAlignment = .center; l.font = Style.font(24, .semibold)
            l.adjustsFontSizeToFitWidth = true
            b.addSubview(l)
            content.addSubview(b)
        }
        let half = (content.bounds.width - 36) / 2
        let sleep = VButton(symbol: "bed.double.fill", text: "Sono", size: 25, base: AppInfo.c(0x3B4A8C)) { go(PlacesPanel.sleep) }
        sleep.frame = CGRect(x: 12, y: 2 * (h + 12) + 8, width: half, height: 70)
        content.addSubview(sleep)
        let back = VButton(symbol: "house.fill", text: "Voltar para o meu quarto", size: 25) { go(0) }
        back.frame = CGRect(x: 24 + half, y: 2 * (h + 12) + 8, width: half, height: 70)
        content.addSubview(back)
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Recado que flutua na frente e some sozinho.
final class HintPanel: Panel {
    override var isChromeless: Bool { true }
    init(_ s: String) {
        super.init(appID: "recado", title: "", size: CGSize(width: 900, height: 150), width: 0.5)
        let l = UILabel(frame: bounds)
        l.text = s; l.numberOfLines = 0; l.textAlignment = .center; l.textColor = .white
        l.font = Style.font(32, .semibold)
        l.backgroundColor = Style.glass
        l.layer.cornerRadius = 40
        l.clipsToBounds = true
        content.addSubview(l)
    }
    required init?(coder: NSCoder) { fatalError() }
}
