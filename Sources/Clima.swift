import UIKit
import simd

/// Um clima para a casa inteira.
struct Climate {
    var env: Int, name: String, symbol: String, color: UInt32
    static let all = [
        Climate(env: 9, name: "Tempestade\nda meia-noite", symbol: "cloud.bolt.rain.fill", color: 0x7CC4F5),
        Climate(env: 10, name: "Mar dourado", symbol: "sunset.fill", color: 0xFFB45E),
        Climate(env: 7, name: "Acima das\nnuvens", symbol: "cloud.sun.fill", color: 0xF6C3A8),
        Climate(env: 4, name: "Noite de\naurora", symbol: "snowflake", color: 0x5FE3A8),
        Climate(env: 3, name: "Floresta", symbol: "tree.fill", color: 0xA6D66B),
        Climate(env: 0, name: "Minha casa", symbol: "house.fill", color: 0xFFFFFF)
    ]
}

/// Bola que flutua na sala. Pôr a mão dentro muda o clima da casa.
final class OrbPanel: Panel {
    override var isChromeless: Bool { true }
    let climate: Climate
    var home = SIMD3<Float>(repeating: 0)
    /// Quanto a mão já ficou dentro (0 a 1).
    var fill: Float = 0
    static let radius: Float = 0.105
    private let picture = UIImageView(), ring = CAShapeLayer(), glow = CAGradientLayer(), base: Float
    private let ball = CGRect(x: 60, y: 190, width: 300, height: 300)
    /// O meio da bola fica um pouco abaixo do meio da janela.
    var drop: Float { Float(ball.midY - bounds.midY) * metersPerPoint }

    init(_ c: Climate, go: @escaping () -> Void) {
        climate = c
        base = Self.radius * 2 / 300
        super.init(appID: "bola", title: "", size: CGSize(width: 420, height: 520), width: Self.radius * 2 / 300 * 420)
        let tint = AppInfo.c(c.color)
        glow.type = .radial
        glow.frame = ball.insetBy(dx: -58, dy: -58)
        glow.colors = [tint.withAlphaComponent(0.55).cgColor, tint.withAlphaComponent(0.30).cgColor, tint.withAlphaComponent(0).cgColor]
        glow.locations = [0.55, 0.74, 1]
        glow.startPoint = CGPoint(x: 0.5, y: 0.5); glow.endPoint = CGPoint(x: 1, y: 1)
        content.layer.addSublayer(glow)
        let b = VButton(base: .clear, action: go)
        b.round = true
        b.frame = ball
        b.clipsToBounds = true
        b.accessibilityLabel = c.name.replacingOccurrences(of: "\n", with: " ")
        // a foto é maior que a bola: mexe com o seu olhar, como uma janela
        picture.frame = b.bounds.insetBy(dx: -46, dy: -46)
        picture.contentMode = c.env == 0 ? .center : .scaleAspectFill
        picture.isUserInteractionEnabled = false
        if c.env == 0 {
            picture.image = UIImage(systemName: c.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 110, weight: .semibold))
            picture.tintColor = .white
            b.base = Style.glass
        } else if let u = Bundle(for: OrbPanel.self).url(forResource: "Clima\(c.env)", withExtension: "jpg") { picture.image = UIImage(contentsOfFile: u.path) }
        b.insertSubview(picture, at: 0)
        // vidro: borda mais clara e brilho em cima
        let edge = CAGradientLayer()
        edge.type = .radial
        edge.frame = b.bounds
        edge.colors = [tint.withAlphaComponent(0).cgColor, tint.withAlphaComponent(0).cgColor, tint.withAlphaComponent(0.75).cgColor]
        edge.locations = [0, 0.68, 1]
        edge.startPoint = CGPoint(x: 0.5, y: 0.5); edge.endPoint = CGPoint(x: 1, y: 1)
        b.layer.insertSublayer(edge, above: picture.layer)
        let shine = CAGradientLayer()
        shine.frame = CGRect(x: 74, y: 14, width: 152, height: 66)
        shine.cornerRadius = 33
        shine.colors = [UIColor(white: 1, alpha: 0.42).cgColor, UIColor(white: 1, alpha: 0).cgColor]
        b.layer.insertSublayer(shine, above: edge)
        content.addSubview(b)
        ring.path = CGPath(ellipseIn: ball.insetBy(dx: -14, dy: -14), transform: nil)
        ring.fillColor = nil; ring.strokeColor = UIColor.white.cgColor; ring.lineWidth = 9; ring.lineCap = .round; ring.strokeEnd = 0
        ring.actions = ["strokeEnd": NSNull()]
        content.layer.addSublayer(ring)
        let l = UILabel(frame: CGRect(x: 0, y: 0, width: 420, height: 118))
        l.text = c.name; l.numberOfLines = 2; l.textAlignment = .center
        l.textColor = tint
        l.font = .systemFont(ofSize: 46, weight: .heavy).rounded
        l.layer.shadowOpacity = 0.8; l.layer.shadowRadius = 8; l.layer.shadowOffset = .zero
        content.addSubview(l)
        if c.env != 0 {
            let i = UIImageView(image: UIImage(systemName: c.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 74, weight: .bold).applying(UIImage.SymbolConfiguration.preferringMulticolor())))
            i.contentMode = .center
            i.tintColor = tint
            i.frame = CGRect(x: 130, y: 120, width: 160, height: 100)
            i.layer.shadowOpacity = 0.6; i.layer.shadowRadius = 10; i.layer.shadowOffset = CGSize(width: 0, height: 6)
            content.addSubview(i)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Flutua, vira para a pessoa e cresce enquanto a mão está dentro.
    func float(eye: SIMD3<Float>, time: Float, seed: Float) {
        metersPerPoint = base * (1 + 1.5 * fill * fill)
        let c = home + SIMD3(0, 0.012 * sin(time * 1.1 + seed), 0)
        pose = .facing(eye, at: c)
        // o meio da bola fica no lugar certo, mesmo crescendo
        pose.position += pose.up * drop
        ring.strokeEnd = CGFloat(fill)
        let v = simd_normalize(home - eye), side = simd_dot(v, SIMD3(1, 0, 0)) + simd_dot(v, SIMD3(0, 0, 1))
        if climate.env != 0 { picture.transform = CGAffineTransform(translationX: CGFloat(max(-40, min(40, side * 60 - 20 * sin(time * 0.35 + seed)))), y: CGFloat(max(-40, min(40, v.y * 60)))) }
    }
    /// A mão aberta está dentro da bola?
    func holds(_ palm: SIMD3<Float>, eye: SIMD3<Float>) -> Bool {
        let l = max(0.01, simd_length(palm - eye)), d = (palm - eye) / l, v = home - eye, k = simd_dot(v, d)
        return simd_length(v - d * k) < Self.radius * (fill > 0 ? 1.5 : 1.05) && abs(k - l) < 0.32
    }
}
extension UIFont { var rounded: UIFont { fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: pointSize) } ?? self } }

/// Barra em pé, como as do menu da mão.
final class VSlider: UIView {
    let change: (Float) -> Void
    private let fillView = UIView(), icon: UIImageView
    private(set) var value: Float
    init(symbol: String, value: Float, change: @escaping (Float) -> Void) {
        self.change = change; self.value = value
        icon = UIImageView(image: UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 26, weight: .semibold)))
        super.init(frame: .zero)
        backgroundColor = UIColor(white: 1, alpha: 0.16)
        clipsToBounds = true
        fillView.backgroundColor = UIColor(white: 0.94, alpha: 1)
        icon.contentMode = .center
        addSubview(fillView); addSubview(icon)
        accessibilityLabel = symbol
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.width / 2
        let h = bounds.width * 0.5 + (bounds.height - bounds.width * 0.5) * CGFloat(value)
        fillView.frame = CGRect(x: 0, y: bounds.height - h, width: bounds.width, height: h)
        icon.frame = CGRect(x: 0, y: bounds.height - bounds.width, width: bounds.width, height: bounds.width)
        icon.tintColor = value > 0.12 ? UIColor(white: 0.12, alpha: 1) : .white
    }
    func set(atY y: CGFloat) {
        let low = bounds.width * 0.5
        let v = Float(max(0, min(1, (bounds.height - y - low) / (bounds.height - low))))
        value = v < 0.03 ? 0 : (v > 0.97 ? 1 : v)
        setNeedsLayout()
        change(value)
    }
}

/// Menu que nasce na sua mão: aplicativos, barras e a casa.
final class HandMenu: Panel {
    override var isChromeless: Bool { true }
    override var takesDrag: Bool { true }
    struct Bar { var symbol: String, name: String, value: Float, change: (Float) -> Void }
    private(set) var sliders: [VSlider] = []
    private var active: VSlider?

    init(bars: [Bar], apps: [AppInfo], open: @escaping (AppInfo) -> Void, all: @escaping () -> Void, climate: @escaping () -> Void, home: (() -> Void)?, close: @escaping () -> Void) {
        let w = 150 + CGFloat(bars.count) * 104 + 20
        super.init(appID: "menumao", title: "", size: CGSize(width: max(570, w), height: 560), width: Float(max(570, w)) * 0.00046)
        let back = UIView(frame: bounds)
        back.backgroundColor = Style.glass
        back.layer.cornerRadius = 48; back.layer.cornerCurve = .continuous
        back.layer.borderWidth = 1.5; back.layer.borderColor = UIColor(white: 1, alpha: 0.28).cgColor
        content.addSubview(back)
        for (i, a) in apps.prefix(4).enumerated() {
            let b = VButton(symbol: a.symbol, size: 34, base: a.color) { open(a) }
            b.accessibilityLabel = a.name
            b.frame = CGRect(x: 26, y: 24 + CGFloat(i) * 98, width: 88, height: 88)
            back.addSubview(b)
        }
        let left = 146 + (bounds.width - 166 - CGFloat(bars.count) * 104) / 2
        for (i, k) in bars.enumerated() {
            let s = VSlider(symbol: k.symbol, value: k.value, change: k.change)
            s.frame = CGRect(x: left + CGFloat(i) * 104 + 13, y: 24, width: 78, height: 340)
            s.accessibilityLabel = k.name
            back.addSubview(s); sliders.append(s)
            let l = UILabel(frame: CGRect(x: s.frame.minX - 13, y: 370, width: 104, height: 34))
            l.text = k.name; l.textAlignment = .center; l.textColor = .white; l.font = Style.font(23, .semibold)
            back.addSubview(l)
        }
        var tools: [(String, String?, UIColor, () -> Void)] = [("square.grid.2x2.fill", "Apps", Style.chip, all), ("cloud.sun.rain.fill", "Clima", AppInfo.c(0x2B6CB0), climate)]
        if let home { tools.append(("house.fill", "Casa", Style.chip, home)) }
        let each = (bounds.width - 52 - 92 - CGFloat(tools.count) * 12) / CGFloat(tools.count)
        for (i, t) in tools.enumerated() {
            let b = VButton(symbol: t.0, text: t.1, size: 27, base: t.2, action: t.3)
            b.frame = CGRect(x: 26 + CGFloat(i) * (each + 12), y: 444, width: each, height: 88)
            back.addSubview(b)
        }
        let x = VButton(symbol: "xmark", size: 28, base: AppInfo.c(0xB3363B), action: close)
        x.frame = CGRect(x: bounds.width - 26 - 92, y: 444, width: 92, height: 88)
        back.addSubview(x)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func slider(at p: CGPoint) -> VSlider? { sliders.first { $0.bounds.insetBy(dx: -12, dy: -14).contains($0.convert(p, from: self)) } }
    override func click(at p: CGPoint) { if let s = slider(at: p) { s.set(atY: s.convert(p, from: self).y) } }
    override func dragged(from a: CGPoint, to b: CGPoint, start: CGPoint) { if let s = slider(at: start) { s.set(atY: s.convert(b, from: self).y) } }
}
