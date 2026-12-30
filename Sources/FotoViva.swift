import CoreImage
import CoreML
import Metal
import MetalKit
import UIKit
import Vision
import simd

/// Pega a foto da tela de outro celular, com a pinça, e abre ela em 3D onde a pessoa jogar.
final class PhotoSpace: SceneArena, Buttoned {
    let id: Float = 41
    var floor: Float = 1.3, wall: Float = 2.4, events: [String] = []
    private(set) var time: Float = 0
    enum Stage { case look, held, thrown, opening, open }
    private(set) var stage = Stage.look
    /// Tela do celular vista agora: quatro cantos no lugar do jogo, a meio metro.
    var screen: [P3] = []
    private var screenTime: Float = -9
    /// Foto pronta, com a malha 3D. Vem depois de pegar; enquanto isso a bolinha já está na mão.
    private(set) var photo: UIImage?
    var onShow: ((UIImage) -> Void)?, onCode: (() -> Void)?
    private(set) var mesh: [SceneVertex] = [], meshVersion = 0
    private(set) var inside = true
    private var ball = P3(0, 0, -0.5), v = P3(0, 0, 0), fly: Float = 0, open: Float = 0, impact = P3(0, 0, 0), centre = P3(0, 0, 0), turn: Float = 0, eye = P3(0, 0, 0)
    private var hands = HandPair(), text = "", textTime: Float = 0, shards: [(from: P3, color: P3, seed: Float)] = [], smoke = Smoke(), late: Float = 0
    static var address: String?
    private(set) var arrived = false

    private func say(_ s: String, _ t: Float = 3) { text = s; textTime = t }
    var buttons: [ArenaButton] {
        switch stage {
        case .look: return [ArenaButton(symbol: "qrcode", title: { "Mandar a foto original" }) { [weak self] in self?.onCode?() }]
        case .open, .opening: return [ArenaButton(symbol: "cube.transparent", title: { [weak self] in self?.inside == true ? "Ver como maquete" : "Entrar na foto" }) { [weak self] in self?.swap() }, ArenaButton(symbol: "photo.badge.plus", title: { "Pegar outra" }) { [weak self] in self?.reset() }]
        default: return []
        }
    }
    var panelRows: Int { 1 }
    var detail: String? { stage == .look ? "1. Abra a foto em tela cheia no outro celular e mostre para a câmera.\n2. Faça a pinça em cima dela e segure.\n3. Jogue onde quiser: solte a pinça." : stage == .open ? "O 3D é imaginado a partir de uma foto só. Dê passos curtos." : nil }
    func reset() { stage = .look; screen = []; photo = nil; mesh = []; shards = []; arrived = false; inside = true; events.append("portal") }
    private func swap() { inside.toggle(); open = 0; place(); events.append("portal") }

    /// Os cantos da tela que a câmera achou.
    func found(_ q: [P3]) { guard stage == .look else { return }; if q.count == 4 { screen = screen.count == 4 ? zip(screen, q).map { $0 + ($1 - $0) * 0.6 } : q; screenTime = time } }
    /// A pinça está em cima da foto agora?
    var grabbing: Bool { stage == .look && !arrived && screen.count == 4 && hands.h.contains { h in h.began && over(h.pinch) } }
    func over(_ p: P3) -> Bool {
        guard screen.count == 4 else { return false }
        let c = (screen[0] + screen[1] + screen[2] + screen[3]) / 4, r = max(simd_length(screen[0] - screen[2]), simd_length(screen[1] - screen[3])) / 2
        let d = simd_normalize(p - eye), k = simd_dot(c - eye, d); guard k > 0 else { return false }
        return simd_length(eye + d * k - c) < r * 1.25
    }
    /// Começou a pegar: a foto se desmancha e vai para os dedos.
    func grabbed(_ colors: [P3]) {
        guard stage == .look else { return }
        let q = screen, colors = colors.count == 70 ? colors : palette
        shards = colors.enumerated().map { (i: Int, c: P3) -> (from: P3, color: P3, seed: Float) in
            let u = (Float(i % 10) + 0.5) / 10, w = (Float(i / 10) + 0.5) / 7
            guard q.count == 4 else { return (ball + rnd3(0.1), c, uni(0, 9)) }
            let top: P3 = q[0] + (q[1] - q[0]) * u, low: P3 = q[3] + (q[2] - q[3]) * u, p: P3 = top + (low - top) * w
            return (p, c, uni(0, 9))
        }
        stage = .held; fly = 0; events += ["sopro", "ponto"]; say("Peguei! Jogue onde quiser", 6)
    }
    /// As cores da foto de verdade chegam um instante depois.
    func paint(_ c: [P3]) { if c.count == shards.count { for i in c.indices { shards[i].color = c[i] } } }
    /// Uma foto chegou pela internet da casa.
    func receive(_ i: UIImage) { reset(); arrived = true; onShow?(i); events += ["ponto", "sino"]; say("A foto chegou! Faça a pinça no ar para pegar", 12) }
    func show(_ i: UIImage, _ m: [SceneVertex]) { photo = i; mesh = m; meshVersion += 1 }
    func failed(_ s: String) { reset(); say(s, 5) }

    func update(dt: Float, eye e: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt; if textTime < 0 { text = "" }
        eye = e; hands.update(g, eye: e, dt: dt); smoke.update(dt)
        let h = hands.h.first { $0.pinching }
        switch stage {
        case .look:
            if time - screenTime > 0.7 { screen = [] }
            if arrived, let k = hands.began { ball = k.pinch; grabbed(palette) }
            if textTime < 0 { text = arrived ? "Faça a pinça no ar para pegar" : screen.isEmpty ? "Mostre a tela do outro celular" : "Achei! Faça a pinça em cima da foto" }
        case .held:
            fly += dt
            if let h { ball += (h.pinch - ball) * min(1, dt * 22); v = h.pinchV } else if fly > 0.25 {
                if simd_length(v) < 0.35 { let d = simd_normalize(ball - e); v = d * 1.6 + P3(0, 0.1, 0) } else { v *= 2.2; if simd_length(v) > 5 { v = simd_normalize(v) * 5 } }
                stage = .thrown; late = 0; events.append("sopro")
            }
        case .thrown:
            late += dt; v.y -= 2.4 * dt; ball += v * dt
            if uni(0, 1) < 0.6 { smoke.add(ball, rnd3(0.1), size: 0.03, grow: 0.05, life: 0.5, tint: P3(0.8, 0.9, 1), alpha: 0.4) }
            let hit = ball.y < -floor + 0.03 || simd_length(SIMD2(ball.x - e.x, ball.z - e.z)) > wall || late > 1.4
            if hit, !mesh.isEmpty { ball.y = max(ball.y, -floor + 0.03); impact = ball; open = 0; place(); stage = .opening; events += ["portal", "quebra"] } else if hit { ball = P3(ball.x, max(ball.y, -floor + 0.05), ball.z); v = P3(0, 0, 0); if late > 12 { failed("Não consegui abrir essa foto. Tente de novo") } else if textTime < 0 { text = "Abrindo a foto…" } }
        case .opening: open += dt; if open > 3 { stage = .open }
        case .open: open += dt
        }
    }
    private var palette: [P3] { (0..<70).map { _ in P3(uni(0.3, 1), uni(0.4, 1), uni(0.5, 1)) } }
    /// Onde a cena fica: em volta da pessoa ou como maquete no lugar em que caiu.
    private func place() {
        let d = SIMD2(impact.x - eye.x, impact.z - eye.z); turn = atan2(-d.x, -d.y)
        centre = inside ? eye : impact
    }
    var root: Root {
        if inside { return Root(p: centre, yaw: turn, k: 1) }
        let f = P3(-sin(turn), 0, -cos(turn))
        return Root(p: P3(impact.x, max(impact.y, -floor) + 0.34, impact.z) - f * 0.25, yaw: turn, k: 0.11)
    }
    var look: SceneLook { var l = SceneLook(); l.shadow = 0; l.radius = 2; l.photo = SIMD4(impact, inside ? (stage == .open ? 99 : 0.02 + open * open * 2.2 + open * 0.5) : open * 1.2); return l }
    var score: (left: String, right: String, message: String) { ("", "", text) }
    var solids: [Solid] {
        guard stage == .opening || stage == .open, !mesh.isEmpty else { return [] }
        let m = mesh
        return [Solid(key: "foto", version: meshVersion, vertices: { m }, shadow: false, place: root, ext: SIMD4(inside ? 0 : 1, 0, 0, 0))]
    }
    func items(eye: P3) -> [Item] {
        var o: [Item] = []
        if stage == .look, screen.count == 4 { // moldura em volta da tela
            for i in 0..<4 { let a = screen[i], b = screen[(i + 1) % 4], d = b - a, l = simd_length(d); guard l > 0.001 else { continue }
                let y = d / l, x = simd_normalize(simd_cross(y, abs(y.y) > 0.9 ? P3(1, 0, 0) : P3(0, 1, 0))), z = simd_cross(x, y)
                o.append(Item(shape: .tube, p: a, q: simd_quatf(simd_float3x3(x, y, z)), s: P3(0.003, l, 0.003), tint: SIMD4(0.35, 0.95, 1, 1), ext: SIMD4(0, 0, 1.2, 0), shadow: false)) }
        }
        if stage == .held || stage == .thrown {
            for (i, s) in shards.enumerated() {
                let k = stage == .thrown ? 1 : smooth((fly - Float(i % 9) * 0.035) / 0.45), a = time * (2 + hash(s.seed) * 3) + s.seed * 7, r = 0.016 + 0.012 * hash(s.seed + 3)
                let b = ball + P3(cos(a) * r, sin(a * 1.3 + s.seed) * r, sin(a) * r), lift = P3(0, sin(k * .pi) * 0.05, 0)
                o.append(Item(shape: .box, p: s.from + (b - s.from) * k + lift, q: turnY(a) * simd_quatf(angle: a * 0.7, axis: P3(1, 0, 0)), s: P3(0.009, 0.009, 0.002), tint: SIMD4(s.color, 1), ext: SIMD4(0, 0, 0.5, 0), shadow: false))
            }
        }
        if stage == .opening, inside { let r = look.photo.w; for i in 0..<26 { let a = Float(i) * 2.4 + time, d = P3(cos(a), abs(sin(a * 1.7)) * 0.7, sin(a)); o.append(Item(shape: .glow, p: impact + simd_normalize(d) * min(r, 3), s: P3(0.02, 0.02, 0.02), tint: SIMD4(0.8, 0.95, 1, 1), ext: SIMD4(0, 0, 1.5, 0), shadow: false)) } }
        return o + smoke.items(eye: eye)
    }
    func demo(_ i: UIImage, depth: (map: [Float], w: Int, h: Int)?, stage n: Int) {
        show(i, PhotoMesh.build(width: i.size.width, height: i.size.height, depth: depth))
        screen = [P3(-0.12, 0.10, -0.5), P3(0.04, 0.10, -0.5), P3(0.04, -0.12, -0.5), P3(-0.12, -0.12, -0.5)]; screenTime = 999
        if n == 0 { return }
        grabbed(palette); ball = P3(0.12, -0.02, -0.45); if n == 1 { fly = 0.3; return }
        impact = P3(0, n == 4 ? -0.45 : -floor + 0.03, -1.1); inside = n != 4; place(); stage = n == 2 ? .opening : .open; open = n == 2 ? 0.95 : 9
    }
}

/// Transforma a foto em relevo: perto fica perto, longe fica longe, e o resto em volta é a própria foto espelhada.
enum PhotoMesh {
    /// Distância em metros de cada ponto. Mapa: maior = mais perto.
    static func spread(_ d: (map: [Float], w: Int, h: Int)) -> (Float, Float) {
        var s = stride(from: 0, to: d.map.count, by: max(1, d.map.count / 4000)).map { d.map[$0] }; s.sort()
        guard s.count > 20 else { return (0, 1) }
        let a = s[s.count / 25], b = s[s.count - 1 - s.count / 25]; return (a, max(a + 1e-5, b))
    }
    static func build(width: CGFloat, height: CGFloat, depth d: (map: [Float], w: Int, h: Int)?) -> [SceneVertex] {
        // o lado maior ocupa uns 80 graus
        let long: Float = 0.84, tx: Float = width >= height ? long : long * Float(width / height), ty: Float = width >= height ? long * Float(height / width) : long
        let nx = 150, ny = 120, range = d.map(spread) ?? (0, 1)
        func near(_ u: Float, _ v: Float) -> Float {
            guard let d else { return 0.15 + 0.7 * v }
            // média 3x3, para o relevo não ficar serrilhado
            var t: Float = 0; for j in -1...1 { for i in -1...1 { let x = min(d.w - 1, max(0, Int(u * Float(d.w - 1)) + i)), y = min(d.h - 1, max(0, Int(v * Float(d.h - 1)) + j)); t += d.map[y * d.w + x] } }
            return max(0, min(1, (t / 9 - range.0) / (range.1 - range.0)))
        }
        func metres(_ n: Float) -> Float { 1 / (1 / 8.0 + n * (1 / 1.5 - 1 / 8.0)) }
        func fold(_ x: Float) -> Float { var t = x.truncatingRemainder(dividingBy: 2); if t < 0 { t += 2 }; return t > 1 ? 2 - t : t }
        var o: [SceneVertex] = []
        // u e v da foto, o quanto desfoca
        func vert(_ p: P3, _ u: Float, _ v: Float, _ blur: Float) -> SceneVertex { SceneVertex(p: SIMD4(p, 1), n: SIMD4(0, 0, 1, 0), c: SIMD4(blur, 0, 0, 0), u: SIMD4(fold(u), 0, 25, fold(v))) }
        func quad(_ a: SceneVertex, _ b: SceneVertex, _ c: SceneVertex, _ d: SceneVertex) {
            // pedaço esticado entre o que está perto e o que está longe: some na maquete
            let z = [-a.p.z, -b.p.z, -c.p.z, -d.p.z], torn: Float = z.min()! > 0 && z.max()! > z.min()! * 1.22 ? 1 : 0
            for var v in [a, b, c, a, c, d] { v.c.y = torn; o.append(v) }
        }
        // a foto, e uma borda em volta que vai se afastando e desfocando
        let rim = 26, big: Float = 0.75
        func side(_ i: Int, _ n: Int) -> Float { i < 0 ? -big * powf(Float(-i) / Float(rim), 1.5) : i > n ? 1 + big * powf(Float(i - n) / Float(rim), 1.5) : Float(i) / Float(n) }
        var rows: [[SceneVertex]] = []
        for j in -rim...(ny + rim) { let v = side(j, ny); var r: [SceneVertex] = []
            for i in -rim...(nx + rim) { let u = side(i, nx), out = max(max(-u, u - 1), max(-v, v - 1), 0) / big
                var z = metres(near(max(0, min(1, u)), max(0, min(1, v)))); z += (9 - z) * smooth(out * 1.6)
                r.append(vert(P3((u - 0.5) * 2 * tx, (0.5 - v) * 2 * ty, -1) * z, u, v, min(1, out * 3))) }
            rows.append(r) }
        for j in 0..<(rows.count - 1) { for i in 0..<(rows[j].count - 1) { quad(rows[j + 1][i], rows[j + 1][i + 1], rows[j][i + 1], rows[j][i]) } }
        // redoma bem desfocada atrás de tudo
        let R: Float = 14, na = 48, nb = 24
        func dome(_ a: Int, _ b: Int) -> SceneVertex {
            let y = (Float(a) / Float(na) - 0.5) * 2 * .pi, t = (0.5 - Float(b) / Float(nb)) * .pi, ax = atan(tx), ay = atan(ty)
            // em cima e embaixo tudo vira uma cor só, sem bico
            let pole = smooth((abs(t) - 1.0) / 0.5), k = y / ax * 0.5 * (1 - pole)
            return vert(P3(sin(y) * cos(t), sin(t), -cos(y) * cos(t)) * R, 0.5 + k, 0.5 - max(-1.4, min(1.4, t)) / ay * 0.5, 1)
        }
        for a in 0..<na { for b in 0..<nb { quad(dome(a, b + 1), dome(a + 1, b + 1), dome(a + 1, b), dome(a, b)) } }
        return o
    }
}

/// Acha a tela do celular na câmera, endireita e recorta só a foto.
final class PhotoGrabber {
    private let queue = DispatchQueue(label: "fotoviva", qos: .userInitiated)
    private var busy = false, last = 0.0, model: VNCoreMLModel?
    private let ci = CIContext()
    /// Cantos em partes da imagem, com a origem em cima à esquerda: cima-esquerda, cima-direita, baixo-direita, baixo-esquerda.
    private(set) var quad: [CGPoint] = []

    func prepare() { queue.async { [weak self] in if self?.model == nil { self?.model = DepthScanner.load() } } }
    func look(_ b: CVPixelBuffer, at t: Double, near: CGPoint?, _ done: @escaping ([CGPoint]) -> Void) {
        guard !busy, t - last > 0.12 else { return }
        busy = true; last = t
        queue.async { [weak self] in
            let q = Self.screens(b, near: near)
            DispatchQueue.main.async { self?.busy = false; if let q { self?.quad = q; done(q) } }
        }
    }
    static func screens(_ b: CVPixelBuffer, near: CGPoint?) -> [CGPoint]? {
        let r = VNDetectRectanglesRequest()
        r.minimumAspectRatio = 0.35; r.maximumAspectRatio = 1; r.minimumSize = 0.12; r.quadratureTolerance = 28; r.minimumConfidence = 0.5; r.maximumObservations = 8
        try? VNImageRequestHandler(cvPixelBuffer: b).perform([r])
        func flip(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: 1 - p.y) }
        let all = (r.results ?? []).map { [flip($0.topLeft), flip($0.topRight), flip($0.bottomRight), flip($0.bottomLeft)] }.filter { area($0) < 0.6 }
        // a maior e mais perto do meio (ou dos dedos)
        let c = near ?? CGPoint(x: 0.5, y: 0.5)
        return all.max { a, b in value(a, c) < value(b, c) }
    }
    static func area(_ q: [CGPoint]) -> CGFloat { abs(q.indices.reduce(CGFloat(0)) { let a = q[$1], b = q[($1 + 1) % q.count]; return $0 + a.x * b.y - b.x * a.y }) / 2 }
    private static func value(_ q: [CGPoint], _ c: CGPoint) -> CGFloat { let m = CGPoint(x: q.map(\.x).reduce(0, +) / 4, y: q.map(\.y).reduce(0, +) / 4); return sqrt(area(q)) - hypot(m.x - c.x, m.y - c.y) * 0.6 }

    /// Recorta agora e devolve logo as cores; a foto com o relevo vem um pouco depois.
    func take(_ b: CVPixelBuffer, _ q: [CGPoint], colors: @escaping ([P3]) -> Void, done: @escaping (UIImage?, [SceneVertex]) -> Void) {
        queue.async { [weak self] in
            guard let self, let c = self.straighten(CIImage(cvPixelBuffer: b), q), let cut = Self.trim(c) else { DispatchQueue.main.async { done(nil, []) }; return }
            let k = Self.palette(cut); DispatchQueue.main.async { colors(k) }
            self.lift(UIImage(cgImage: self.polish(cut)), done)
        }
    }
    func open(_ i: UIImage, _ done: @escaping (UIImage?, [SceneVertex]) -> Void) { queue.async { [weak self] in self?.lift(Self.upright(i), done) } }
    private func lift(_ i: UIImage, _ done: @escaping (UIImage?, [SceneVertex]) -> Void) {
        if model == nil { model = DepthScanner.load() }
        let d = model.flatMap { m in i.cgImage.flatMap { Self.buffer($0) }.flatMap { DepthScanner.infer(m, $0) } }
        let v = PhotoMesh.build(width: i.size.width, height: i.size.height, depth: d)
        DispatchQueue.main.async { done(i, v) }
    }
    func straighten(_ i: CIImage, _ q: [CGPoint]) -> CGImage? {
        guard q.count == 4 else { return nil }
        let e = i.extent; func p(_ c: CGPoint) -> CIVector { CIVector(x: e.minX + c.x * e.width, y: e.minY + (1 - c.y) * e.height) }
        let o = i.applyingFilter("CIPerspectiveCorrection", parameters: ["inputTopLeft": p(q[0]), "inputTopRight": p(q[1]), "inputBottomRight": p(q[2]), "inputBottomLeft": p(q[3])])
        return o.extent.width > 20 && o.extent.height > 20 ? ci.createCGImage(o, from: o.extent) : nil
    }
    /// Um pouco maior e mais nítida: a tela filmada sai apagada.
    private func polish(_ c: CGImage) -> CGImage {
        let i = CIImage(cgImage: c), k = min(3, max(1, 1400 / CGFloat(max(c.width, c.height))))
        let o = i.applyingFilter("CILanczosScaleTransform", parameters: ["inputScale": k]).applyingFilter("CINoiseReduction", parameters: ["inputNoiseLevel": 0.015, "inputSharpness": 0.5]).applyingFilter("CIColorControls", parameters: ["inputSaturation": 1.12, "inputContrast": 1.05])
        return ci.createCGImage(o, from: o.extent.integral.insetBy(dx: 1, dy: 1)) ?? c
    }
    /// Tira a moldura do celular e as barras lisas em cima e embaixo da foto.
    static func trim(_ c: CGImage) -> CGImage? {
        let w = 96, h = 96
        guard let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return c }
        g.draw(c, in: CGRect(x: 0, y: 0, width: w, height: h))
        let d = g.data!.assumingMemoryBound(to: UInt8.self)
        func px(_ x: Int, _ y: Int) -> SIMD3<Float> { let k = (y * w + x) * 4; return SIMD3(Float(d[k]), Float(d[k + 1]), Float(d[k + 2])) }
        /// Fração de pontos da linha parecidos com a cor de fundo dela, se for bem escura ou bem clara.
        func flat(_ n: Int, _ at: (Int) -> SIMD3<Float>) -> Bool {
            let l = (6..<(n - 6)).map { at($0) }, m = l.map { ($0.x + $0.y + $0.z) / 3 }.sorted(), mid = m[m.count / 2]
            guard mid < 34 || mid > 226 else { return false }
            return Float(m.filter { abs($0 - mid) < 22 }.count) / Float(m.count) > 0.72
        }
        let rows = (0..<h).map { y in flat(w) { px($0, y) } }
        func run(_ f: [Bool]) -> Range<Int> { // maior trecho com foto, perdoando falhas pequenas
            var best = 0..<0, s: Int?, gap = 0
            for i in 0...f.count { if i < f.count, !f[i] { if s == nil { s = i }; gap = 0 } else if let a = s { gap += 1; if gap > 4 || i == f.count { let e = i - gap + 1; if e - a > best.count { best = a..<e }; s = nil; gap = 0 } } }
            return best
        }
        var r = run(rows); if r.count < 20 { r = 0..<h }
        let cols = (0..<w).map { x in flat(r.count > 14 ? r.count : h) { px(x, min(h - 1, r.lowerBound + $0)) } }
        var k = run(cols); if k.count < 20 { k = 0..<w }
        let W = CGFloat(c.width), H = CGFloat(c.height), m: CGFloat = 0.012
        let box = CGRect(x: (CGFloat(k.lowerBound) / 96 + m) * W, y: (CGFloat(r.lowerBound) / 96 + m) * H, width: (CGFloat(k.count) / 96 - 2 * m) * W, height: (CGFloat(r.count) / 96 - 2 * m) * H).integral
        return c.cropping(to: box) ?? c
    }
    static func palette(_ c: CGImage) -> [P3] {
        guard let g = CGContext(data: nil, width: 10, height: 7, bitsPerComponent: 8, bytesPerRow: 40, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return [] }
        g.interpolationQuality = .medium; g.draw(c, in: CGRect(x: 0, y: 0, width: 10, height: 7))
        let d = g.data!.assumingMemoryBound(to: UInt8.self)
        return (0..<70).map { P3(Float(d[$0 * 4]), Float(d[$0 * 4 + 1]), Float(d[$0 * 4 + 2])) / 255 }
    }
    /// Deitada certa e sem ser gigante.
    static func upright(_ i: UIImage) -> UIImage {
        let k = min(1, 2048 / max(i.size.width * i.scale, i.size.height * i.scale)), s = CGSize(width: (i.size.width * i.scale * k).rounded(), height: (i.size.height * i.scale * k).rounded()), f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: s, format: f).image { _ in i.draw(in: CGRect(origin: .zero, size: s)) }
    }
    static func buffer(_ c: CGImage) -> CVPixelBuffer? {
        var b: CVPixelBuffer?; let w = 518, h = 392
        CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_32BGRA, [kCVPixelBufferCGBitmapContextCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &b)
        guard let b else { return nil }
        CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
        guard let g = CGContext(data: CVPixelBufferGetBaseAddress(b), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        g.draw(c, in: CGRect(x: 0, y: 0, width: w, height: h))
        return b
    }
    /// Página que o outro celular abre para mandar a foto original.
    static let page = """
    <!DOCTYPE html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Mandar foto</title>
    <style>body{margin:0;min-height:100vh;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:22px;background:#0e1116;color:#fff;font:19px system-ui;text-align:center;padding:24px;box-sizing:border-box}label{background:#2f7bff;padding:22px 34px;border-radius:20px;font-weight:700;font-size:22px}input{display:none}img{max-width:80vw;max-height:40vh;border-radius:14px}</style>
    <h2>Mandar foto para o Vision</h2><label>Escolher foto<input type="file" accept="image/*" id="f"></label><img id="i"><p id="t">A foto vai direto para o iPhone, pela rede de casa.</p>
    <script>f.onchange=async()=>{const a=f.files[0];if(!a)return;t.textContent='Mandando…';try{const m=new Image();m.src=URL.createObjectURL(a);await m.decode();i.src=m.src;const k=Math.min(1,2048/Math.max(m.naturalWidth,m.naturalHeight)),c=document.createElement('canvas');c.width=m.naturalWidth*k;c.height=m.naturalHeight*k;c.getContext('2d').drawImage(m,0,0,c.width,c.height);const b=await new Promise(r=>c.toBlob(r,'image/jpeg',.86));const r=await fetch(location.pathname.replace(/\\/$/,'')+'/foto',{method:'POST',body:b});t.textContent=r.ok?'Chegou! Agora pegue ela no ar, no Vision.':'Abra o Pegar foto no Vision e tente de novo.'}catch(e){t.textContent='Não deu certo. Os dois estão no mesmo Wi-Fi?'}}</script></html>
    """
}

/// Quadradinho (QR) com o endereço, para o outro celular ler.
final class CodePanel: Panel {
    init(address: String?) {
        super.init(appID: "codigo", title: "Mandar a foto original", size: CGSize(width: 620, height: 800), width: 0.34)
        let w = content.bounds.width, l = UILabel(frame: CGRect(x: 10, y: w - 60, width: w - 20, height: 150))
        l.numberOfLines = 0; l.textAlignment = .center; l.textColor = .white; l.font = Style.font(25, .semibold); content.addSubview(l)
        guard let a = address else { l.text = "Conecte o iPhone no Wi-Fi de casa e abra de novo."; return }
        l.text = "Aponte a câmera do outro celular aqui. Os dois precisam estar no mesmo Wi-Fi.\nhttp://\(a)"
        let f = CIFilter(name: "CIQRCodeGenerator", parameters: ["inputMessage": Data("http://\(a)".utf8), "inputCorrectionLevel": "M"])
        if let o = f?.outputImage?.transformed(by: CGAffineTransform(scaleX: 14, y: 14)), let c = CIContext().createCGImage(o, from: o.extent) {
            let b = UIView(frame: CGRect(x: 60, y: 0, width: w - 120, height: w - 120)); b.backgroundColor = .white; b.layer.cornerRadius = 22
            let v = UIImageView(frame: b.bounds.insetBy(dx: 26, dy: 26)); v.image = UIImage(cgImage: c); v.layer.magnificationFilter = .nearest; b.addSubview(v); content.addSubview(b)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
}
