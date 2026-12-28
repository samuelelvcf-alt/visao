import UIKit

enum Style {
    static let glass = UIColor(red: 0.105, green: 0.115, blue: 0.13, alpha: 0.94)
    static let chip = UIColor(white: 1, alpha: 0.11)
    static let chipHot = UIColor(white: 1, alpha: 0.26)
    static let accent = UIColor(red: 0.10, green: 0.47, blue: 0.95, alpha: 1)
    static func font(_ s: CGFloat, _ w: UIFont.Weight = .medium) -> UIFont { .systemFont(ofSize: s, weight: w) }
}

/// Botão que funciona com o dedo no ar e com toque na tela.
final class VButton: UIControl {
    let action: () -> Void
    let icon = UIImageView()
    let label = UILabel()
    var base: UIColor { didSet { refresh() } }
    var round = false { didSet { setNeedsLayout() } }
    /// Quadradinho que salta um pouco quando o raio passa.
    var pop = false
    var hot: Bool = false { didSet { if hot != oldValue { refresh() } } }

    init(symbol: String? = nil, text: String? = nil, size: CGFloat = 24, base: UIColor = Style.chip, action: @escaping () -> Void) {
        self.action = action
        self.base = base
        super.init(frame: .zero)
        if let symbol {
            icon.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: .semibold))
        }
        icon.tintColor = .white
        icon.contentMode = .center
        label.text = text
        label.textColor = .white
        label.font = Style.font(size, .semibold)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        [icon, label].forEach { $0.isUserInteractionEnabled = false; addSubview($0) }
        layer.cornerCurve = .continuous
        addTarget(self, action: #selector(fire), for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityLabel = text ?? symbol
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc func fire() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        action()
    }

    private func refresh() {
        backgroundColor = hot ? (base == Style.chip ? Style.chipHot : base) : base
        layer.borderWidth = hot ? 3 : 0
        layer.borderColor = UIColor.white.cgColor
        // os redondos crescem um pouquinho quando você aponta
        if round || pop { transform = hot ? CGAffineTransform(scaleX: 1.09, y: 1.09) : .identity }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = round ? bounds.height / 2 : min(bounds.height / 2, 34)
        if icon.image != nil && label.text != nil {
            icon.frame = CGRect(x: 14, y: 0, width: 34, height: bounds.height)
            label.frame = CGRect(x: 52, y: 0, width: bounds.width - 66, height: bounds.height)
        } else {
            icon.frame = bounds
            label.frame = bounds.insetBy(dx: 10, dy: 0)
        }
    }
}

/// Uma janela que mora no quarto.
class Panel: UIView {
    static let top: CGFloat = 72
    static let grip: CGFloat = 56

    var pose = Pose(position: .zero, right: SIMD3(1, 0, 0), up: SIMD3(0, 1, 0), normal: SIMD3(0, 0, 1))
    var metersPerPoint: Float
    let appID: String
    let glass = UIView()
    let content = UIView()
    private let gripBar = UIView()
    var onClose: (() -> Void)?
    var isChromeless: Bool { false }
    /// Sem moldura, mas aceita pinça no meio (tela inicial, botão de girar).
    var takesDrag: Bool { false }
    let born = CACurrentMediaTime()
    var gripHot = false { didSet { gripBar.backgroundColor = gripHot ? .white : UIColor(white: 1, alpha: 0.55) } }

    init(appID: String, title: String, size: CGSize, width meters: Float, tools: Int = 0) {
        self.appID = appID
        metersPerPoint = meters / Float(size.width)
        super.init(frame: CGRect(origin: .zero, size: size))
        layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer.position = .zero
        layer.allowsEdgeAntialiasing = true
        content.clipsToBounds = true
        content.layer.cornerRadius = 22
        content.layer.cornerCurve = .continuous
        addSubview(glass)
        addSubview(content)
        if isChromeless {
            glass.isHidden = true
            content.frame = bounds
            content.clipsToBounds = false
            return
        }
        glass.frame = CGRect(x: 0, y: 0, width: size.width, height: size.height - Self.grip)
        glass.backgroundColor = Style.glass
        glass.layer.cornerRadius = 30
        glass.layer.cornerCurve = .continuous
        glass.layer.borderWidth = 1
        glass.layer.borderColor = UIColor(white: 1, alpha: 0.10).cgColor
        glass.layer.allowsEdgeAntialiasing = true
        content.frame = CGRect(x: 14, y: Self.top, width: size.width - 28, height: glass.bounds.height - Self.top - 14)

        // barrinha escura embaixo, com o X e a alça de puxar
        let dock = UIView(frame: CGRect(x: size.width / 2 - 200, y: size.height - 52, width: 400, height: 52))
        dock.backgroundColor = Style.glass
        dock.layer.cornerRadius = 26
        addSubview(dock)
        gripBar.frame = CGRect(x: size.width / 2 - 120, y: size.height - 31, width: 290, height: 10)
        gripBar.layer.cornerRadius = 5
        gripBar.backgroundColor = UIColor(white: 1, alpha: 0.55)
        addSubview(gripBar)

        var x = size.width - 16
        let close = VButton(symbol: "xmark", size: 20) { [weak self] in self?.onClose?() }
        let bigger = VButton(symbol: "plus", size: 20) { [weak self] in self?.resize(1.2) }
        let smaller = VButton(symbol: "minus", size: 20) { [weak self] in self?.resize(1 / 1.2) }
        // fechar fica embaixo, do lado da barra
        close.round = true
        close.frame = CGRect(x: size.width / 2 - 196, y: size.height - 48, width: 44, height: 44)
        addSubview(close)
        for b in [bigger, smaller] {
            x -= 60
            b.frame = CGRect(x: x + 4, y: 10, width: 52, height: 52)
            addSubview(b)
        }
        let label = UILabel(frame: CGRect(x: 28, y: 10, width: max(0, x - 40 - CGFloat(tools) * 60), height: 52))
        label.text = title
        label.textColor = .white
        label.font = Style.font(28, .bold)
        addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }

    func resize(_ k: Float) {
        let w = metersPerPoint * k * Float(bounds.width)
        if w > 0.15 && w < 3 { metersPerPoint *= k }
    }

    /// Ponto da janela (em pontos) a partir de metros medidos do centro.
    func point(at m: SIMD2<Float>) -> CGPoint {
        CGPoint(x: bounds.midX + CGFloat(m.x / metersPerPoint), y: bounds.midY - CGFloat(m.y / metersPerPoint))
    }

    func button(at p: CGPoint) -> VButton? {
        func find(_ v: UIView) -> VButton? {
            for s in v.subviews.reversed() where !s.isHidden && s.alpha > 0.01 {
                if s.clipsToBounds && !s.bounds.contains(s.convert(p, from: self)) { continue }
                if let b = s as? VButton, b.isEnabled, b.bounds.insetBy(dx: -4, dy: -4).contains(b.convert(p, from: self)) { return b }
                if let b = find(s) { return b }
            }
            return nil
        }
        return find(self)
    }

    /// Botão na mira, com um ímã: segura o que já estava aceso e aceita errar por pouco.
    func aimedButton(at p: CGPoint, holding old: VButton?) -> VButton? {
        if let o = old, o.isDescendant(of: self), !o.isHidden, o.bounds.insetBy(dx: -9, dy: -9).contains(o.convert(p, from: self)) { return o }
        if let b = button(at: p) { return b }
        if self is WebPanel, content.frame.contains(p) { return nil }
        for r in stride(from: CGFloat(10), through: 26, by: 8) {
            for a in stride(from: CGFloat(0), to: 2 * .pi, by: .pi / 4) {
                if let b = button(at: CGPoint(x: p.x + cos(a) * r, y: p.y + sin(a) * r)) { return b }
            }
        }
        return nil
    }

    /// Só o conteúdo, sem moldura nem botões (tela do cinema).
    private(set) var bare = false
    private var wasHidden: [ObjectIdentifier: Bool] = [:]
    func setBare(_ on: Bool) {
        guard on != bare else { return }
        bare = on
        for v in subviews where v !== content {
            if on { wasHidden[ObjectIdentifier(v)] = v.isHidden; v.isHidden = true } else { v.isHidden = wasHidden[ObjectIdentifier(v)] ?? false }
        }
        content.layer.cornerRadius = on ? 0 : 22
    }

    func isGrip(_ p: CGPoint) -> Bool {
        !bare && !isChromeless && (p.y > bounds.height - Self.grip - 6 || p.y < Self.top)
    }

    /// Clique num lugar que não é botão.
    /// Próximo botão na ordem de leitura, para quem não tem como mirar.
    func neighbor(of p: CGPoint, _ step: Int) -> CGPoint? {
        var all: [CGPoint] = []
        func find(_ v: UIView) {
            for s in v.subviews where !s.isHidden && s.alpha > 0.05 {
                if s is VButton { let c = convert(CGPoint(x: s.bounds.midX, y: s.bounds.midY), from: s); if button(at: c) === s { all.append(c) } } else { find(s) }
            }
        }
        find(self)
        // mesma linha = quase a mesma altura
        var rows: [[CGPoint]] = []
        for c in all.sorted(by: { $0.y < $1.y }) { if let f = rows.last?.first, c.y - f.y < 26 { rows[rows.count - 1].append(c) } else { rows.append([c]) } }
        let q = rows.flatMap { $0.sorted { $0.x < $1.x } }
        guard let i = q.indices.min(by: { hypot(q[$0].x - p.x, q[$0].y - p.y) < hypot(q[$1].x - p.x, q[$1].y - p.y) }) else { return nil }
        // ainda não está em nenhum botão: começa pelo mais perto
        if hypot(q[i].x - p.x, q[i].y - p.y) > 24 { return q[i] }
        return q[(i + step + q.count) % q.count]
    }
    func click(at p: CGPoint) {}
    func scroll(by dy: CGFloat, at p: CGPoint) {}
    func dragged(from a: CGPoint, to b: CGPoint, start: CGPoint) { scroll(by: b.y - a.y, at: start) }
    func swipe(_ dx: CGFloat) {}
    func willClose() {}
}

/// Espelho ao vivo da janela para o segundo olho.
enum Mirror {
    static func make(of source: UIView) -> UIView? {
        guard let cls = NSClassFromString("_UIPortalView") as? UIView.Type else { return nil }
        let v = cls.init(frame: source.bounds)
        func set(_ key: String, _ value: Any) {
            let sel = NSSelectorFromString("set" + key.prefix(1).uppercased() + key.dropFirst() + ":")
            if v.responds(to: sel) { v.setValue(value, forKey: key) }
        }
        set("sourceView", source)
        set("matchesPosition", false)
        set("matchesTransform", false)
        set("matchesAlpha", false)
        set("hidesSourceView", false)
        set("allowsBackdropGroups", true)
        v.layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        v.layer.position = .zero
        v.isUserInteractionEnabled = false
        return v
    }
}
