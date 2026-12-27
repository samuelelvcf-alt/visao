import UIKit
import simd

/// Recado com barrinha: "apoie as mãos na mesa".
final class TableSetupPanel: Panel {
    override var isChromeless: Bool { true }
    private let bar = UIView(), label = UILabel()
    var progress: CGFloat = 0 { didSet { bar.frame = CGRect(x: 90, y: 214, width: 520 * max(0.02, progress), height: 14) } }
    var text: String? { get { label.text } set { if label.text != newValue { label.text = newValue } } }
    init(cancel: @escaping () -> Void) {
        super.init(appID: "mesa", title: "", size: CGSize(width: 700, height: 360), width: 0.40)
        let back = UIView(frame: bounds)
        back.backgroundColor = Style.glass
        back.layer.cornerRadius = 48; back.layer.cornerCurve = .continuous
        content.addSubview(back)
        for (i, flip) in [true, false].enumerated() {
            let h = UIImageView(image: UIImage(systemName: "hand.raised.fingers.spread.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 66, weight: .regular)))
            h.tintColor = .white; h.contentMode = .center
            h.frame = CGRect(x: 220 + CGFloat(i) * 140, y: 20, width: 120, height: 96)
            if flip { h.transform = CGAffineTransform(scaleX: -1, y: 1) }
            back.addSubview(h)
        }
        label.frame = CGRect(x: 30, y: 122, width: 640, height: 80)
        label.numberOfLines = 2; label.textAlignment = .center; label.textColor = .white; label.font = Style.font(30, .semibold)
        label.adjustsFontSizeToFitWidth = true
        back.addSubview(label)
        let track = UIView(frame: CGRect(x: 90, y: 214, width: 520, height: 14))
        track.backgroundColor = UIColor(white: 1, alpha: 0.2); track.layer.cornerRadius = 7
        back.addSubview(track)
        bar.backgroundColor = AppInfo.c(0x54D3E6); bar.layer.cornerRadius = 7
        back.addSubview(bar)
        let b = VButton(text: "Cancelar", size: 26, action: cancel)
        b.frame = CGRect(x: 230, y: 258, width: 240, height: 74)
        back.addSubview(b)
        progress = 0
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Teclado e mouse deitados na mesa de verdade.
final class TablePanel: Panel {
    override var isChromeless: Bool { true }
    weak var target: WebPanel? { didSet { if oldValue !== target { arrow.removeFromSuperview(); placeArrow(first: true) } } }
    private var keys: [String: VButton] = [:]
    private let preview = UILabel(), padView = UIView(), arrow = UIImageView(image: UIImage(systemName: "cursorarrow", withConfiguration: UIImage.SymbolConfiguration(pointSize: 34, weight: .bold)))
    private var typed = "" { didSet { preview.text = typed.isEmpty ? "Digite com a ponta dos dedos" : String(typed.suffix(44)) + "|" } }
    private var upper = false { didSet { for (k, b) in keys where k.count == 1 && k.first!.isLetter { b.label.text = upper ? k.uppercased() : k } } }
    private var mark: String?
    private var pointer = CGPoint(x: 0.5, y: 0.5), padLast: (SIMD2<Float>, Double)?
    var typing = TypingHands()
    var onClosed: (() -> Void)?

    init(pose p: Pose) {
        super.init(appID: "tecladomesa", title: "", size: CGSize(width: CGFloat(TableKeys.size.x), height: CGFloat(TableKeys.size.y)), width: TableKeys.size.x * TableKeys.meters)
        pose = p
        let line = UIColor(white: 1, alpha: 0.88)
        for r in [CGRect(x: 0, y: 58, width: 1100, height: 512), CGRect(x: CGFloat(TableKeys.pad.x), y: 58, width: CGFloat(TableKeys.pad.w), height: 512)] {
            let v = UIView(frame: r)
            v.backgroundColor = UIColor(white: 0.03, alpha: 0.42)
            v.layer.borderColor = line.cgColor; v.layer.borderWidth = 4; v.layer.cornerRadius = 26
            v.layer.allowsEdgeAntialiasing = true
            content.addSubview(v)
        }
        padView.frame = CGRect(x: CGFloat(TableKeys.pad.x) + 10, y: 68, width: CGFloat(TableKeys.pad.w) - 20, height: 492)
        padView.layer.cornerRadius = 18
        content.addSubview(padView)
        preview.frame = CGRect(x: 0, y: 0, width: 1100, height: 52)
        preview.textColor = .white; preview.font = Style.font(30, .semibold); preview.textAlignment = .center
        preview.backgroundColor = UIColor(white: 0, alpha: 0.45); preview.layer.cornerRadius = 20; preview.clipsToBounds = true
        content.addSubview(preview)
        let symbols = ["apagar": "delete.left", "maiuscula": "shift", "fechar": "keyboard.chevron.compact.down", "enter": "return"]
        for k in TableKeys.all {
            let b = VButton(symbol: symbols[k.id], text: k.id == "espaco" ? "" : (symbols[k.id] == nil ? k.id : nil), size: 40, base: UIColor(white: 0, alpha: 0.28)) { [weak self] in self?.press(k.id) }
            b.frame = CGRect(x: CGFloat(k.x), y: CGFloat(k.y), width: CGFloat(k.w), height: CGFloat(k.h))
            b.layer.borderColor = line.cgColor; b.layer.borderWidth = 3
            b.accessibilityLabel = k.id
            content.addSubview(b); keys[k.id] = b
        }
        arrow.tintColor = .white
        arrow.layer.shadowOpacity = 0.9; arrow.layer.shadowRadius = 3; arrow.layer.shadowOffset = .zero
        arrow.isUserInteractionEnabled = false
        typed = ""
    }
    required init?(coder: NSCoder) { fatalError() }

    func start(for w: WebPanel) { target = w; typed = ""; mark = nil; placeArrow(first: arrow.superview == nil) }
    override func willClose() { arrow.removeFromSuperview(); onClosed?() }

    /// Um dedo bateu aqui. Devolve o nome da tecla.
    @discardableResult func tapped(_ p: SIMD2<Float>) -> String? {
        guard let k = TableKeys.key(at: p) else { return nil }
        if k.id == "mouse" {
            guard let t = target else { return nil }
            flash(padView.layer)
            t.click(at: t.content.convert(CGPoint(x: pointer.x * t.content.bounds.width, y: pointer.y * t.content.bounds.height), to: t))
            return k.id
        }
        if let b = keys[k.id] { flash(b.layer) }
        press(k.id)
        return k.id
    }
    private func flash(_ l: CALayer) {
        let a = CABasicAnimation(keyPath: "backgroundColor")
        a.fromValue = UIColor(white: 1, alpha: 0.85).cgColor; a.toValue = l.backgroundColor ?? UIColor.clear.cgColor; a.duration = 0.28
        l.add(a, forKey: "bate")
    }
    private func press(_ id: String) {
        switch id {
        case "apagar": mark = nil; if !typed.isEmpty { typed.removeLast() }; target?.backspace()
        case "maiuscula": upper.toggle()
        case "fechar": DispatchQueue.main.async { [weak self] in self?.onClose?() }
        case "enter": flush(); target?.enter(); typed = ""
        case "espaco": if mark != nil { flush() } else { put(" ") }
        case "´": flush(); mark = upper ? "`" : "´"
        case "~": flush(); mark = upper ? "^" : "~"
        default:
            let c = mark.map { TableKeys.join($0, id) } ?? id
            mark = nil
            put(upper ? c.uppercased() : c)
            upper = false
        }
    }
    private func flush() { if let m = mark { mark = nil; put(m) } }
    private func put(_ s: String) { typed += s; target?.type(s) }

    /// O indicador passeando no quadrado da direita leva a setinha.
    func pad(_ p: SIMD2<Float>?, at t: Double) {
        let k = TableKeys.pad
        guard let p, let w = target, p.x > k.x, p.x < k.x + k.w, p.y > k.y, p.y < k.y + k.h else { padLast = nil; return }
        if let (l, t0) = padLast, t - t0 < 0.15 {
            let d = p - l, fast = min(2.6, 1 + simd_length(d) / 22)
            // tremor parado não mexe
            if simd_length(d) > 1.6 {
                pointer.x = max(0, min(1, pointer.x + CGFloat(d.x * 1.5 * fast) / w.content.bounds.width))
                pointer.y = max(0, min(1, pointer.y + CGFloat(d.y * 1.5 * fast) / w.content.bounds.height))
                placeArrow(first: false)
            }
        }
        padLast = (p, t)
    }
    private func placeArrow(first: Bool) {
        guard let w = target else { return }
        if first { pointer = CGPoint(x: 0.5, y: 0.5); w.content.addSubview(arrow) }
        arrow.frame = CGRect(x: pointer.x * w.content.bounds.width - 6, y: pointer.y * w.content.bounds.height - 4, width: 40, height: 46)
    }
    /// Onde a reta do olho até o dedo bate no teclado, em pontos.
    func spot(eye: SIMD3<Float>, tip: SIMD3<Float>) -> SIMD2<Float>? {
        let v = tip - eye
        guard let m = pose.hit(origin: eye, direction: simd_normalize(v)) else { return nil }
        let p = point(at: m)
        return SIMD2(Float(p.x), Float(p.y))
    }
}

/// Bloco de notas, para escrever à vontade. Fica guardado no próprio iPhone.
enum Notes {
    static let page = """
    <!DOCTYPE html><html lang="pt-BR"><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1"><style>
    html,body{margin:0;height:100%;background:#14161c}textarea{box-sizing:border-box;width:100%;height:100%;border:0;outline:0;resize:none;background:transparent;color:#f2f4f7;caret-color:#54d3e6;font:27px/1.5 -apple-system,sans-serif;padding:26px 32px}
    textarea::placeholder{color:#8b93a1}</style><textarea id="t" placeholder="Toque aqui e escreva" autocapitalize="off" autocorrect="off" spellcheck="false"></textarea>
    <script>const t=document.getElementById('t');try{t.value=localStorage.getItem('notas')||''}catch(e){}t.oninput=()=>{try{localStorage.setItem('notas',t.value)}catch(e){}};</script></html>
    """
    static let base = URL(string: "https://notas.visao.app/")!
}
