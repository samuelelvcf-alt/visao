import UIKit
import simd

/// Um lugar para dormir. A cama de verdade vai junto.
struct SleepPlace {
    var id: Int
    var name: String
    var symbol: String
    var top: UInt32
    var bottom: UInt32
    static let sea = 11, rain = 12, fly = 14
    static let all = [
        SleepPlace(id: 11, name: "Cama no mar", symbol: "water.waves", top: 0x1C3A5E, bottom: 0x06141F),
        SleepPlace(id: 13, name: "Viagem pelos planetas", symbol: "globe.americas.fill", top: 0x5B2C9D, bottom: 0x0B0D26),
        SleepPlace(id: 14, name: "Cama voadora", symbol: "bed.double.fill", top: 0x8A5A2B, bottom: 0x141A30),
        SleepPlace(id: 15, name: "Nuvens ao luar", symbol: "cloud.moon.fill", top: 0x6B7CA0, bottom: 0x1A2038),
        SleepPlace(id: 16, name: "Lago da aurora", symbol: "mountain.2.fill", top: 0x1FA873, bottom: 0x0A1A2C),
        SleepPlace(id: 17, name: "Águas-vivas", symbol: "drop.fill", top: 0x1F7FA8, bottom: 0x031226),
        SleepPlace(id: 18, name: "Deserto e meteoros", symbol: "moon.stars.fill", top: 0x7A5A4A, bottom: 0x15152A),
        SleepPlace(id: 19, name: "Vaga-lumes", symbol: "tree.fill", top: 0x4F7A2C, bottom: 0x0A1A12)
    ]
}

/// A cama: onde está, o tamanho e a altura do olho até o colchão.
struct Bed {
    private static let d = UserDefaults.standard
    private static func get(_ k: String, _ base: Float) -> Float { d.object(forKey: "cama." + k) as? Float ?? base }
    static let sizes: [(name: String, half: Float)] = [("Solteiro", 0.45), ("Casal", 0.70), ("Queen", 0.80), ("King", 0.97)]

    var frame = LocalFrame()
    var marked = false
    var height: Float = 0.3
    var size = Int(Bed.get("tamanho", 0)) { didSet { Bed.d.set(Float(size), forKey: "cama.tamanho") } }
    var side = Bed.get("lado", 0) { didSet { Bed.d.set(side, forKey: "cama.lado") } }
    /// 0 = sozinho (desenha a cama quando escurece), 1 = sempre a de verdade, 2 = sempre a desenhada
    var look = Int(Bed.get("jeito", 0)) { didSet { Bed.d.set(Float(look), forKey: "cama.jeito") } }
    var half: Float { Bed.sizes[max(0, min(Bed.sizes.count - 1, size))].half }

    /// Para que lado ficam os pés: serve deitado, sentado ou no meio do caminho.
    static func feet(_ camera: simd_float4x4) -> SIMD3<Float> {
        var v = -camera.columns.2.xyz - camera.columns.1.xyz
        v.y = 0
        return simd_length(v) < 0.05 ? SIMD3(0, 0, -1) : simd_normalize(v)
    }
    /// below = distância até a superfície que o ARKit achou embaixo, se achou.
    mutating func mark(_ camera: simd_float4x4, below: Float?) {
        let f = Bed.feet(camera), lying = -camera.columns.2.y > 0.45
        frame = LocalFrame(origin: camera.columns.3.xyz, yaw: atan2(-f.x, -f.z))
        height = lying ? 0.30 : 0.75
        if let b = below, b > 0.12, b < (lying ? 0.55 : 1.05) { height = b }
        marked = true
    }
    /// Distância do olho até a beirada, na horizontal; 0 = em cima da cama.
    func away(_ eye: SIMD3<Float>) -> Float {
        let p = frame.local(eye)
        return simd_length(SIMD2(max(0, abs(p.x - side) - half), max(0, abs(p.z + 0.6) - 1.05)))
    }
}

/// A noite: tempo, decolagem, escurecer sozinho.
struct SleepState {
    static let options = [15, 30, 60, 90]
    var minutes = UserDefaults.standard.object(forKey: "sono.minutos") as? Int ?? 30 { didSet { UserDefaults.standard.set(minutes, forKey: "sono.minutos") } }
    private(set) var time: Float = 0
    private(set) var left: Float = 0
    private(set) var virtual: Float = 0
    private var dark = false
    var touchedAt: Float = -100

    mutating func begin() { time = 0; left = Float(minutes) * 60; touchedAt = -100 }
    mutating func jump(_ t: Float) { time = t }
    mutating func extend() { left = Float(minutes) * 60 }
    mutating func hurry() { left = min(left, 40) }

    /// light = claridade que a câmera mede (1000 = quarto bem iluminado). Devolve true quando acabou a noite.
    mutating func update(dt: Float, light: Float?, look: Int) -> Bool {
        time += dt
        left -= dt
        if let l = light { if l < 45 { dark = true } else if l > 90 { dark = false } }
        let goal: Float = look == 1 ? 0 : (look == 2 || dark ? 1 : 0)
        virtual += max(-dt * 0.4, min(dt * 0.4, goal - virtual))
        return left <= 0
    }
    /// Vai escurecendo bem devagar na segunda metade e apaga no último minuto.
    var brightness: Float {
        let total = max(1, Float(minutes) * 60), k = max(0, min(1, left / (total * 0.5)))
        return (0.35 + 0.65 * k) * max(0, min(1, left / 60))
    }
    /// Altura da cama voadora, em metros.
    static func height(_ t: Float) -> Float {
        let u = max(0, t - 5)
        return 130 * (1 - exp(-(0.022 * u * u + 0.0015 * u * u * u) / 130))
    }
    /// Quanto ela já andou.
    static func distance(_ t: Float) -> Float {
        let x = max(0, t - 18)
        return x < 12 ? x * x * 0.5 : 12 * (x - 6)
    }
    static func ceiling(_ t: Float) -> Float { let k = max(0, min(1, (t - 1) / 5)); return k * k * (3 - 2 * k) }

    func data(_ bed: Bed, env: Int, mix: Float) -> [SIMD4<Float>] {
        let fly = env == SleepPlace.fly
        return [SIMD4(bed.side, bed.height, bed.half, 0),
                SIMD4(1, virtual, brightness, fly ? SleepState.ceiling(time) : mix),
                SIMD4(env == SleepPlace.rain ? 1 : 0, max(0, time - touchedAt), SleepState.height(time), SleepState.distance(time)),
                SIMD4(SleepState.ceiling(time), 0, 0, 0)]
    }
}

/// A aba Sono: lugares, chuva e o ajuste da cama.
final class SleepPanel: Panel {
    struct Actions {
        var go: (Int) -> Void
        var minutes: () -> Int
        var nextMinutes: () -> Void
        var bed: () -> Bed
        var change: ((inout Bed) -> Void) -> Void
        var mark: () -> Void
    }
    private let act: Actions
    private var page = UIView()
    private(set) var pageName = ""

    init(_ a: Actions) {
        act = a
        super.init(appID: "sono", title: "Sono", size: CGSize(width: 1040, height: 700), width: 0.62)
        main()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func fresh(_ n: String) {
        page.removeFromSuperview()
        page = UIView(frame: content.bounds)
        pageName = n
        content.addSubview(page)
    }
    private func tile(_ name: String, _ symbol: String, _ top: UInt32, _ bottom: UInt32, _ f: CGRect, _ a: @escaping () -> Void) {
        let b = VButton(symbol: symbol, size: 62, action: a)
        b.accessibilityLabel = name
        b.frame = f
        b.clipsToBounds = true
        let g = CAGradientLayer()
        g.colors = [AppInfo.c(top).cgColor, AppInfo.c(bottom).cgColor]
        g.frame = b.bounds
        b.layer.insertSublayer(g, at: 0)
        let l = UILabel(frame: CGRect(x: 8, y: f.height - 54, width: f.width - 16, height: 40))
        l.text = name; l.textColor = .white; l.textAlignment = .center; l.font = Style.font(24, .semibold)
        l.adjustsFontSizeToFitWidth = true
        b.addSubview(l)
        page.addSubview(b)
    }
    private func row(_ items: [(String, String, () -> Void)], y: CGFloat, h: CGFloat = 70) {
        let w = (page.bounds.width - 24 - CGFloat(items.count - 1) * 12) / CGFloat(items.count)
        for (i, it) in items.enumerated() {
            let b = VButton(symbol: it.0, text: it.1, size: 24, action: it.2)
            b.frame = CGRect(x: 12 + CGFloat(i) * (w + 12), y: y, width: w, height: h)
            page.addSubview(b)
        }
    }
    /// Troca de página depois que o botão terminou de responder.
    private func later(_ f: @escaping (SleepPanel) -> Void) { DispatchQueue.main.async { [weak self] in if let self { f(self) } } }

    func main() {
        fresh("lugares")
        let w = (page.bounds.width - 60) / 4, h: CGFloat = 214
        for (i, p) in SleepPlace.all.enumerated() {
            tile(p.name, p.symbol, p.top, p.bottom, CGRect(x: 12 + CGFloat(i % 4) * (w + 12), y: 6 + CGFloat(i / 4) * (h + 12), width: w, height: h)) { [weak self] in
                if p.id == SleepPlace.sea { self?.later { $0.rainChoice() } } else { self?.act.go(p.id) }
            }
        }
        row([("bed.double.fill", "Minha cama", { [weak self] in self?.later { $0.bedPage() } }),
             ("timer", "Apaga em \(act.minutes()) min", { [weak self] in self?.act.nextMinutes(); self?.later { $0.main() } }),
             ("house.fill", "Voltar ao quarto", { [weak self] in self?.act.go(0) })], y: 2 * (h + 12) + 8)
    }
    func rainChoice() {
        fresh("chuva")
        let w = (page.bounds.width - 36) / 2
        tile("Sem chuva: noite estrelada", "moon.stars.fill", 0x2A4B78, 0x06141F, CGRect(x: 12, y: 6, width: w, height: 440)) { [weak self] in self?.act.go(SleepPlace.sea) }
        tile("Com chuva: noite fechada", "cloud.rain.fill", 0x3B434F, 0x0B0E14, CGRect(x: 24 + w, y: 6, width: w, height: 440)) { [weak self] in self?.act.go(SleepPlace.rain) }
        row([("chevron.left", "Voltar", { [weak self] in self?.later { $0.main() } })], y: 460)
    }
    func bedPage() {
        fresh("cama")
        let b = act.bed()
        func change(_ f: @escaping (inout Bed) -> Void) -> () -> Void { { [weak self] in self?.act.change(f); self?.later { $0.bedPage() } } }
        let looks = ["Cama: automática", "Cama: a de verdade", "Cama: desenhada"]
        row([("arrow.left.and.right", "Tamanho: \(Bed.sizes[max(0, min(3, b.size))].name)", change { $0.size = ($0.size + 1) % Bed.sizes.count }),
             ("eye.fill", looks[max(0, min(2, b.look))], change { $0.look = ($0.look + 1) % 3 })], y: 6, h: 84)
        row([("arrow.left", "Para a esquerda", change { $0.side = max(-0.8, $0.side - 0.05) }),
             ("arrow.right", "Para a direita", change { $0.side = min(0.8, $0.side + 0.05) })], y: 102, h: 84)
        row([("arrow.down", "Mais baixa", change { $0.height = min(1.2, $0.height + 0.04) }),
             ("arrow.up", "Mais alta", change { $0.height = max(0.1, $0.height - 0.04) })], y: 198, h: 84)
        row([("arrow.counterclockwise", "Girar", change { $0.frame.yaw += 0.07 }),
             ("arrow.clockwise", "Girar", change { $0.frame.yaw -= 0.07 })], y: 294, h: 84)
        row([("chevron.left", "Voltar", { [weak self] in self?.later { $0.main() } }),
             ("scope", b.marked ? "Marcar de novo" : "Marcar minha cama", { [weak self] in self?.act.mark() })], y: 460)
    }
}
