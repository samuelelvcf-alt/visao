import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Vision

/// Folha de papel deitada: acha o lugar dela a partir dos quatro cantos na imagem.
enum Sheet {
    struct Spot { var center: SIMD3<Float>; var up: SIMD3<Float>; var size: SIMD2<Float>; var error: Float
        /// Deitada na mesa, com o alto da folha para longe da pessoa.
        var pose: Pose { let n = SIMD3<Float>(0, 1, 0), r = simd_normalize(simd_cross(up, n)); return Pose(position: center, right: r, up: up, normal: n) } }

    /// rays: direção de cada canto, em volta da folha. O tamanho de verdade da folha diz a altura da mesa.
    static func solve(_ rays: [SIMD3<Float>], eye: SIMD3<Float>, away: SIMD3<Float>, short: Float, long: Float) -> Spot? {
        guard rays.count == 4, rays.allSatisfy({ $0.y < -0.12 }) else { return nil }
        let p = rays.map { $0 / -$0.y }, a = (simd_length(p[1] - p[0]) + simd_length(p[2] - p[3])) / 2, b = (simd_length(p[2] - p[1]) + simd_length(p[3] - p[0])) / 2
        guard a > 0.01, b > 0.01 else { return nil }
        let wide = a > b, h1 = (wide ? long : short) / a, h2 = (wide ? short : long) / b, h = (h1 + h2) / 2
        // lados opostos iguais e canto reto: senão não é uma folha
        let u = simd_normalize(p[1] - p[0] + p[2] - p[3]), v = simd_normalize(p[3] - p[0] + p[2] - p[1]), skew = abs(simd_dot(u, v))
        let odd = abs(simd_length(p[1] - p[0]) / simd_length(p[2] - p[3]) - 1) + abs(simd_length(p[2] - p[1]) / simd_length(p[3] - p[0]) - 1)
        guard h > 0.12, h < 1.6 else { return nil }
        let first = abs(simd_dot(u, away)) > abs(simd_dot(v, away)); var up = first ? u : v; if simd_dot(up, away) < 0 { up = -up }
        let l = (first == wide) ? long : short
        return Spot(center: eye + (p[0] + p[1] + p[2] + p[3]) / 4 * h, up: simd_normalize(SIMD3(up.x, 0, up.z)), size: SIMD2(l == long ? short : long, l), error: abs(h1 / h2 - 1) + skew + odd * 0.5)
    }
    /// Quadriláteros na imagem, de 0 a 1, com o y para baixo.
    static func find(_ b: CVPixelBuffer) -> [[CGPoint]] {
        let paper = VNDetectDocumentSegmentationRequest(), box = VNDetectRectanglesRequest()
        box.minimumAspectRatio = 0.3; box.maximumAspectRatio = 1; box.minimumSize = 0.12; box.quadratureTolerance = 40; box.minimumConfidence = 0.5; box.maximumObservations = 8
        let h = VNImageRequestHandler(cvPixelBuffer: b); try? h.perform([box]); try? h.perform([paper])
        // as retas da borda são mais exatas que o recorte da folha: elas vêm primeiro
        return ((box.results ?? []) + (paper.results ?? []).filter { $0.confidence > 0.6 }).map { [$0.topLeft, $0.topRight, $0.bottomRight, $0.bottomLeft].map { CGPoint(x: $0.x, y: 1 - $0.y) } }
    }
}

/// Um pedaço do rascunho, desenhado nos dois olhos. A parede é grande: em pedaços, o que fica atrás da pessoa some sem levar o resto.
final class SketchTile {
    let views = [UIImageView(), UIImageView()]
    var part = CGRect(x: 0, y: 0, width: 1, height: 1)
    init() { for v in views { v.isUserInteractionEnabled = false; v.layer.anchorPoint = CGPoint(x: 0.5, y: 0.5); v.layer.position = .zero; v.contentMode = .scaleToFill } }
}

/// O rascunho na folha ou na parede. Esta janela é só a moldura com as alças.
final class SketchPanel: Panel {
    enum Kind { case a5, a4, a3, wall
        var short: Float { self == .a5 ? 0.148 : self == .a4 ? 0.210 : 0.297 }
        var long: Float { self == .a5 ? 0.210 : self == .a4 ? 0.297 : 0.420 }
        var name: String { self == .a5 ? "Folha A5" : self == .a4 ? "Folha A4" : self == .a3 ? "Folha A3" : "Parede" } }
    enum Look: Int { case color, gray, lines }
    static let pad: CGFloat = 80
    override var isChromeless: Bool { true }
    override var takesDrag: Bool { !locked }

    private(set) var kind = Kind.a4
    /// Folha (ou o próprio desenho, na parede), em metros.
    private(set) var sheet = SIMD2<Float>(0.21, 0.297)
    /// Tamanho do desenho dentro da folha: 1 = encaixado.
    private(set) var zoom: Float = 1
    var opacity: Float = 0.5 { didSet { opacity = min(1, max(0.05, opacity)) } }
    private(set) var look = Look.color, ink = 0, turns = 0, flipped = false
    /// Travado: nada mexe, para desenhar em paz.
    var locked = false { didSet { frameLayer.isHidden = locked } }
    /// Encaixou numa folha de verdade: segue os ajustes finos dela.
    var snapped = false
    private(set) var tiles: [SketchTile] = []
    private var source: CGImage, gray: CGImage?, lines: CGImage?
    private let frameLayer = UIView(), line = CAShapeLayer(), knobs = CAShapeLayer()
    var changed: (() -> Void)?
    static let inks: [(String, UIColor)] = [("preta", .black), ("branca", .white), ("vermelha", UIColor(red: 1, green: 0.12, blue: 0.12, alpha: 1)), ("azul", UIColor(red: 0.1, green: 0.45, blue: 1, alpha: 1))]

    init(_ i: UIImage) {
        source = Self.upright(i)
        super.init(appID: "rascunho-foto", title: "", size: CGSize(width: 1000, height: 1000), width: 0.3)
        content.addSubview(frameLayer)
        line.fillColor = nil; line.strokeColor = UIColor(red: 0.25, green: 0.75, blue: 1, alpha: 1).cgColor; line.lineWidth = 5
        knobs.fillColor = UIColor.white.cgColor; knobs.strokeColor = UIColor(red: 0.1, green: 0.5, blue: 1, alpha: 1).cgColor; knobs.lineWidth = 5
        frameLayer.layer.addSublayer(line); frameLayer.layer.addSublayer(knobs)
        draw(); setKind(.a4)
    }
    required init?(coder: NSCoder) { fatalError() }
    static func upright(_ i: UIImage) -> CGImage {
        let k = min(1, 2800 / max(1, max(i.size.width * i.scale, i.size.height * i.scale))), s = CGSize(width: max(1, (i.size.width * i.scale * k).rounded()), height: max(1, (i.size.height * i.scale * k).rounded())), f = UIGraphicsImageRendererFormat(); f.scale = 1; f.preferredRange = .standard
        return UIGraphicsImageRenderer(size: s, format: f).image { _ in i.draw(in: CGRect(origin: .zero, size: s)) }.cgImage!
    }

    /// Largura dividida pela altura, já com o giro.
    var aspect: Float { let a = Float(source.width) / Float(source.height); return turns % 2 == 0 ? a : 1 / a }
    /// Tamanho do desenho em metros (pode passar da folha).
    var art: SIMD2<Float> { if kind == .wall { return sheet }; let w = min(sheet.x, sheet.y * aspect) * zoom; return SIMD2(w, w / aspect) }
    var sizeText: String { let a = simd_min(art, kind == .wall ? art : sheet), m = kind == .wall; return m ? String(format: "%.0f × %.0f cm", a.x * 100, a.y * 100) : String(format: "%.1f × %.1f cm", a.x * 100, a.y * 100) }

    func setKind(_ k: Kind) {
        kind = k; snapped = false; zoom = 1
        if k == .wall { sheet = aspect > 1 ? SIMD2(1.4, 1.4 / aspect) : SIMD2(1.2 * aspect, 1.2) } else { sheet = aspect > 1 ? SIMD2(k.long, k.short) : SIMD2(k.short, k.long) }
        fit()
    }
    func snap(_ s: Sheet.Spot) { sheet = s.size; pose = s.pose; snapped = true; fit() }
    func setImage(_ i: UIImage) { source = Self.upright(i); gray = nil; lines = nil; turns = 0; flipped = false; draw(); let old = pose; setKind(kind); pose = old }
    /// Aumenta tudo de uma vez, a partir do meio.
    func scale(to k: Float, from s0: SIMD2<Float>, zoom z0: Float) {
        if kind == .wall { let w = min(8, max(0.10, s0.x * k)); sheet = SIMD2(w, w / aspect) } else { zoom = min(6, max(0.1, z0 * k)) }
        fit()
    }
    func scale(by k: Float) { scale(to: k, from: sheet, zoom: zoom) }
    func turn() { turns = (turns + 1) % 4; if kind == .wall { sheet = SIMD2(sheet.y, sheet.x) } else if !snapped { let p = pose; let z = zoom; setKind(kind); pose = p; zoom = z }; draw(); fit() }
    func mirror() { flipped.toggle(); draw() }
    func setLook(_ l: Look) { if l == .lines, look == .lines { ink = (ink + 1) % Self.inks.count }; if (l == .lines) != (look == .lines) { opacity = l == .lines ? 0.95 : 0.5 }; look = l; draw() } // linha fina precisa aparecer bem
    var lookText: String { look == .color ? "Colorido" : look == .gray ? "Sem cor" : "Contorno, linha \(Self.inks[ink].0)" }

    /// Moldura do tamanho da folha, com alças nos cantos e nos lados.
    private func fit() {
        let P = Self.pad, w: CGFloat = 1000, h = w * CGFloat(sheet.y / sheet.x), tall = h > 2200 ? 2200 / h : 1
        let box = CGRect(x: P, y: P, width: w * tall, height: h * tall)
        metersPerPoint = sheet.x / Float(box.width)
        bounds = CGRect(x: 0, y: 0, width: box.width + 2 * P, height: box.height + 2 * P); content.frame = bounds; frameLayer.frame = bounds
        line.path = CGPath(rect: box, transform: nil)
        let k = CGMutablePath(); for x in [box.minX, box.midX, box.maxX] { for y in [box.minY, box.midY, box.maxY] where !(x == box.midX && y == box.midY) { k.addEllipse(in: CGRect(x: x - 24, y: y - 24, width: 48, height: 48)) } }
        knobs.path = k; split(); changed?()
    }
    var box: CGRect { bounds.insetBy(dx: Self.pad, dy: Self.pad) }
    /// Pegou numa beirada: estica. No meio: move.
    func onEdge(_ q: CGPoint) -> Bool { let b = box; return !b.insetBy(dx: min(90, b.width * 0.18), dy: min(90, b.height * 0.18)).contains(q) }

    private func split() {
        let n = kind == .wall ? max(3, min(6, Int((max(sheet.x, sheet.y) / 0.35).rounded(.up)))) : 1
        while tiles.count < n * n { tiles.append(SketchTile()) }
        while tiles.count > n * n { tiles.removeLast().views.forEach { $0.removeFromSuperview() } }
        let a = art, seen = simd_min(SIMD2(1, 1), sheet / a) // o que passa da folha não aparece
        for (i, t) in tiles.enumerated() {
            let c = CGFloat(i % n), r = CGFloat(i / n), m = CGFloat(n), sx = CGFloat(seen.x), sy = CGFloat(seen.y)
            t.part = CGRect(x: (1 - sx) / 2 + sx * c / m, y: (1 - sy) / 2 + sy * r / m, width: sx / m, height: sy / m)
            for v in t.views { v.bounds = CGRect(x: 0, y: 0, width: 512, height: max(8, 512 * CGFloat(a.y / a.x) * t.part.height / t.part.width)); v.layer.contentsRect = t.part }
        }
        paint()
    }
    /// Onde fica o meio de um pedaço, e quantos metros vale cada ponto dele.
    func spot(_ t: SketchTile) -> (Pose, Float) {
        let a = art; var p = pose; p.position += pose.right * (Float(t.part.midX) - 0.5) * a.x - pose.up * (Float(t.part.midY) - 0.5) * a.y
        return (p, a.x * Float(t.part.width) / 512)
    }
    private var shown: CGImage?
    private func draw() {
        var c = source
        if look == .gray { gray = gray ?? Self.fade(source); c = gray ?? source }
        if look == .lines { lines = lines ?? Self.trace(source); c = lines ?? source }
        if turns != 0 || flipped || look == .lines { c = Self.remake(c, turns, flipped, look == .lines ? Self.inks[ink].1 : nil) ?? c }
        shown = c; paint(); changed?()
    }
    private func paint() { for t in tiles { for v in t.views { v.layer.contents = shown; v.layer.magnificationFilter = .linear; v.layer.minificationFilter = .trilinear } } }
    override func willClose() { for t in tiles { t.views.forEach { $0.removeFromSuperview() } }; tiles = [] }

    private static let ci = CIContext()
    static func fade(_ c: CGImage) -> CGImage? { let i = CIImage(cgImage: c), f = CIFilter.colorControls(); f.inputImage = i; f.saturation = 0; f.contrast = 1.08; return f.outputImage.flatMap { ci.createCGImage($0, from: i.extent) } }
    /// Só as linhas, sobre fundo transparente.
    static func trace(_ c: CGImage) -> CGImage? {
        let i = CIImage(cgImage: c), e = i.extent, g = CIFilter.colorControls(); g.inputImage = i; g.saturation = 0; guard let m = g.outputImage else { return nil }
        let r = Float(max(e.width, e.height)) / 95
        // compara cada ponto com a vizinhança: onde escurece de repente, é traço
        let soft = CIFilter.gaussianBlur(); soft.inputImage = m.clampedToExtent(); soft.radius = max(0.8, r * 0.075)
        let wide = CIFilter.gaussianBlur(); wide.inputImage = m.clampedToExtent(); wide.radius = max(2, r)
        guard let a = soft.outputImage?.cropped(to: e), let b = wide.outputImage?.cropped(to: e) else { return nil }
        let d = CIFilter.subtractBlendMode(); d.inputImage = a; d.backgroundImage = b; guard let x = d.outputImage else { return nil }
        let k = CIFilter.colorMatrix(); k.inputImage = x; let v: CGFloat = 9; k.rVector = CIVector(x: v, y: 0, z: 0, w: 0); k.gVector = CIVector(x: 0, y: v, z: 0, w: 0); k.bVector = CIVector(x: 0, y: 0, z: v, w: 0); k.biasVector = CIVector(x: -0.16, y: -0.16, z: -0.16, w: 0)
        let t = CIFilter.colorClamp(); t.inputImage = k.outputImage; let q = CIFilter.maskToAlpha(); q.inputImage = t.outputImage
        return q.outputImage.flatMap { ci.createCGImage($0, from: e) }
    }
    private static func remake(_ c: CGImage, _ turns: Int, _ flip: Bool, _ tint: UIColor?) -> CGImage? {
        let w = CGFloat(c.width), h = CGFloat(c.height), s = turns % 2 == 0 ? CGSize(width: w, height: h) : CGSize(width: h, height: w), f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = false; f.preferredRange = .standard
        return UIGraphicsImageRenderer(size: s, format: f).image { x in let g = x.cgContext; g.saveGState()
            g.translateBy(x: s.width / 2, y: s.height / 2); if flip { g.scaleBy(x: -1, y: 1) }; g.rotate(by: CGFloat(turns) * .pi / 2)
            UIImage(cgImage: c).draw(in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h)); g.restoreGState()
            if let tint { tint.setFill(); g.setBlendMode(.sourceIn); g.fill(CGRect(origin: .zero, size: s)) }
        }.cgImage
    }
}

/// O que a mão ou o controle está fazendo com o rascunho.
struct SketchGrab {
    var edge: Bool, from: SIMD2<Float>, pose: Pose, size: SIMD2<Float>, zoom: Float
    init?(_ s: SketchPanel, _ o: SIMD3<Float>, _ d: SIMD3<Float>) {
        guard let m = s.pose.hit(origin: o, direction: d) else { return nil }
        edge = s.onEdge(s.point(at: m)); from = m; pose = s.pose; size = s.sheet; zoom = s.zoom
    }
    func move(_ s: SketchPanel, _ o: SIMD3<Float>, _ d: SIMD3<Float>) {
        guard let m = pose.hit(origin: o, direction: d) else { return }
        if edge { // o lado que ele puxou manda; o resto cresce junto
            let side = abs(from.x) / size.x > abs(from.y) / size.y, k = side ? m.x / from.x : m.y / from.y
            if k.isFinite { s.scale(to: max(0.05, k), from: size, zoom: zoom) }
        } else { let g = m - from; guard simd_length(g) < 6 else { return }; s.pose.position = pose.position + pose.right * g.x + pose.up * g.y; if simd_length(g) > 0.004 { s.snapped = false } }
    }
}

/// Janela com os ajustes do rascunho.
final class SketchTools: Panel {
    enum Act { case kind(SketchPanel.Kind), find, photo, lock, nudge(Float, Float), spin(Float) }
    private weak var art: SketchPanel?
    private let act: (Act) -> Void, size = UILabel(), clear = UILabel(), bar = UIView(), fill = UIView()
    private var kinds: [(SketchPanel.Kind, VButton)] = [], looks: [(SketchPanel.Look, VButton)] = [], finder: VButton!
    init(_ s: SketchPanel, act: @escaping (Act) -> Void) {
        art = s; self.act = act
        super.init(appID: "rascunhos-ajustes", title: "Rascunhos", size: CGSize(width: 860, height: 830), width: 0.40)
        let w = content.bounds.width - 12, x0: CGFloat = 6
        func row(_ y: CGFloat, _ h: CGFloat, _ l: [VButton], x: CGFloat = 6, width: CGFloat? = nil) { let t = width ?? w, k = (t - CGFloat(l.count - 1) * 10) / CGFloat(l.count); for (i, b) in l.enumerated() { b.frame = CGRect(x: x + CGFloat(i) * (k + 10), y: y, width: k, height: h); content.addSubview(b) } }
        func b(_ sym: String?, _ t: String?, _ a: @escaping () -> Void) -> VButton { VButton(symbol: sym, text: t, size: 23) { DispatchQueue.main.async(execute: a) } }
        kinds = [SketchPanel.Kind.a4, .a3, .a5, .wall].map { k in (k, b(nil, k.name) { act(.kind(k)) }) }
        row(0, 66, kinds.map { $0.1 })
        finder = b("viewfinder", "") { act(.find) }
        row(78, 72, [finder, b("photo.fill", "Trocar a foto") { act(.photo) }])
        looks = [(.color, b("paintpalette.fill", "Colorido") { [weak s] in s?.setLook(.color) }), (.gray, b("circle.lefthalf.filled", "Sem cor") { [weak s] in s?.setLook(.gray) }), (.lines, b("scribble.variable", "Só contorno") { [weak s] in s?.setLook(.lines) })]
        row(162, 66, looks.map { $0.1 })
        // transparência
        row(242, 66, [b("minus", nil) { [weak s, weak self] in s?.opacity -= 0.1; self?.refresh() }], x: x0, width: 86); row(242, 66, [b("plus", nil) { [weak s, weak self] in s?.opacity += 0.1; self?.refresh() }], x: w - 80, width: 86)
        clear.frame = CGRect(x: 110, y: 240, width: w - 208, height: 34); clear.font = Style.font(22, .semibold); clear.textColor = .white; clear.textAlignment = .center; content.addSubview(clear)
        bar.frame = CGRect(x: 110, y: 284, width: w - 208, height: 14); bar.backgroundColor = Style.chip; bar.layer.cornerRadius = 7; bar.clipsToBounds = true; fill.backgroundColor = Style.accent; bar.addSubview(fill); content.addSubview(bar)
        size.frame = CGRect(x: 6, y: 322, width: w, height: 40); size.font = Style.font(26, .bold); size.textColor = .white; size.textAlignment = .center; content.addSubview(size)
        row(370, 66, [b("minus.magnifyingglass", "Menor") { [weak s] in s?.scale(by: 1 / 1.05) }, b("plus.magnifyingglass", "Maior") { [weak s] in s?.scale(by: 1.05) }, b("rotate.right", "Girar") { [weak s] in s?.turn() }, b("arrow.left.and.right.righttriangle.left.righttriangle.right", "Espelhar") { [weak s] in s?.mirror() }])
        row(448, 66, [b("arrow.left", nil) { act(.nudge(-1, 0)) }, b("arrow.right", nil) { act(.nudge(1, 0)) }, b("arrow.up", nil) { act(.nudge(0, 1)) }, b("arrow.down", nil) { act(.nudge(0, -1)) }, b("arrow.counterclockwise", nil) { act(.spin(1)) }, b("arrow.clockwise", nil) { act(.spin(-1)) }])
        let go = b("lock.fill", "Travar e desenhar") { act(.lock) }; go.base = UIColor(red: 0.09, green: 0.62, blue: 0.29, alpha: 1); go.label.font = Style.font(30, .bold)
        row(530, 92, [go]); s.changed = { [weak self] in self?.refresh() }; refresh()
    }
    required init?(coder: NSCoder) { fatalError() }
    func refresh() {
        guard let s = art else { return }
        for (k, b) in kinds { b.base = k == s.kind ? Style.accent : Style.chip }; for (l, b) in looks { b.base = l == s.look ? Style.accent : Style.chip }
        looks[2].1.label.text = s.look == .lines ? "Linha \(SketchPanel.inks[s.ink].0)" : "Só contorno"
        finder.label.text = s.kind == .wall ? "Colocar onde estou olhando" : "Achar a folha sozinho"
        clear.text = "Transparência: \(Int(((1 - s.opacity) * 100).rounded()))%"; fill.frame = CGRect(x: 0, y: 0, width: bar.bounds.width * CGFloat(1 - s.opacity), height: 14); size.text = "Desenho: \(s.sizeText)"
    }
}

/// Barrinha que fica enquanto a pessoa desenha.
final class SketchBar: Panel {
    private weak var art: SketchPanel?
    private let show = UILabel()
    init(_ s: SketchPanel, unlock: @escaping () -> Void, find: @escaping () -> Void) {
        art = s; super.init(appID: "rascunhos-barra", title: "", size: CGSize(width: 880, height: 150), width: 0.40)
        for v in subviews where v !== content && v !== glass { v.isHidden = true }
        glass.frame = bounds; content.frame = bounds.insetBy(dx: 14, dy: 14); let h = content.bounds.height
        func put(_ x: CGFloat, _ w: CGFloat, _ sym: String, _ t: String?, _ a: @escaping () -> Void) -> VButton { let b = VButton(symbol: sym, text: t, size: 23) { DispatchQueue.main.async(execute: a) }; b.frame = CGRect(x: x, y: 40, width: w, height: h - 40); content.addSubview(b); return b }
        let u = put(0, 214, "lock.open.fill", "Destravar", unlock); u.base = Style.accent
        _ = put(226, 82, "minus", nil) { [weak self] in self?.art?.opacity -= 0.1; self?.refresh() }; _ = put(318, 82, "plus", nil) { [weak self] in self?.art?.opacity += 0.1; self?.refresh() }
        _ = put(412, 82, "paintpalette.fill", nil) { [weak self] in guard let s = self?.art else { return }; s.setLook(SketchPanel.Look(rawValue: (s.look.rawValue + 1) % 3)!); self?.refresh() }
        if s.kind != .wall { _ = put(506, 346, "viewfinder", "Achar a folha de novo", find) }
        show.frame = CGRect(x: 0, y: 0, width: content.bounds.width, height: 32); show.font = Style.font(20, .semibold); show.textColor = .white; show.textAlignment = .center; content.addSubview(show); refresh()
    }
    required init?(coder: NSCoder) { fatalError() }
    private func refresh() { if let s = art { show.text = "Travado. Pode desenhar  ·  \(s.lookText)  ·  Transparência \(Int(((1 - s.opacity) * 100).rounded()))%" } }
    override func isGrip(_ p: CGPoint) -> Bool { p.y < 50 }
}
