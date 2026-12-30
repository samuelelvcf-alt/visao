import CoreGraphics
import Foundation
import CoreVideo
import simd

/// Aprende as cores da ponta do aspirador e acha ela na imagem. Funciona com vassoura, rodo e pano também.
struct ToolFinder {
    static let w = 160, h = 120
    /// Imagem pequena: luz e as duas cores de cada ponto, de 0 a 255.
    struct Small { var y = [UInt8](repeating: 0, count: w * h), u = [UInt8](repeating: 0, count: w * h), v = [UInt8](repeating: 0, count: w * h) }
    private static let ny = 16, nc = 16
    private var ink = [Float](repeating: 0, count: ny * nc * nc), back = [Float](repeating: 0, count: ny * nc * nc)
    private(set) var table = [Float](repeating: 0, count: ny * nc * nc)
    private(set) var typical: Float = 0
    private(set) var lessons = 0
    var ready: Bool { lessons >= 6 && typical > 0.12 }

    private static func bin(_ s: Small, _ i: Int) -> Int { Int(s.y[i]) * ny / 256 * nc * nc + Int(s.u[i]) * nc / 256 * nc + Int(s.v[i]) * nc / 256 }
    /// Encolhe a imagem da câmera.
    static func shrink(_ b: CVPixelBuffer) -> Small {
        var s = Small()
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard CVPixelBufferGetPlaneCount(b) > 1, let y = CVPixelBufferGetBaseAddressOfPlane(b, 0)?.assumingMemoryBound(to: UInt8.self), let c = CVPixelBufferGetBaseAddressOfPlane(b, 1)?.assumingMemoryBound(to: UInt8.self) else { return s }
        let W = CVPixelBufferGetWidth(b), H = CVPixelBufferGetHeight(b), ry = CVPixelBufferGetBytesPerRowOfPlane(b, 0), rc = CVPixelBufferGetBytesPerRowOfPlane(b, 1)
        for j in 0..<h { let v = j * H / h + H / h / 2; for i in 0..<w { let u = i * W / w + W / w / 2, k = j * w + i, a = y + v * ry + u, d = c + v / 2 * rc + u / 2 * 2
            s.y[k] = UInt8((Int(a[0]) + Int(a[-3]) + Int(a[3]) + Int(a[ry * 2])) / 4); s.u[k] = d[0]; s.v[k] = d[1] } }
        return s
    }
    /// O que está no meio da caixa é diferente do chão em volta? 0 = igual, 1 = totalmente outro.
    static func differs(_ s: Small, _ box: CGRect) -> Float {
        let c = SIMD2(Float(box.midX) * Float(w), Float(box.midY) * Float(h)), r = SIMD2(max(2, Float(box.width) * Float(w) / 2), max(2, Float(box.height) * Float(h) / 2))
        var a = [Int: Float](), b = [Int: Float](), na: Float = 0, nb: Float = 0
        for j in max(0, Int(c.y - r.y * 2.4))..<max(1, min(h, Int(c.y + r.y * 2.4))) { for i in max(0, Int(c.x - r.x * 2.4))..<max(1, min(w, Int(c.x + r.x * 2.4))) {
            let l = simd_length((SIMD2(Float(i), Float(j)) - c) / r), k = bin(s, j * w + i)
            if l < 0.72 { a[k, default: 0] += 1; na += 1 } else if l > 1.35, l < 2.4 { b[k, default: 0] += 1; nb += 1 } } }
        guard na > 0, nb > 0 else { return 0 }
        return 1 - a.reduce(Float(0)) { $0 + min($1.value / na, (b[$1.key] ?? 0) / nb) }
    }
    /// box em partes da imagem (0 a 1): a ponta está ali dentro.
    mutating func learn(_ s: Small, _ box: CGRect) {
        let c = SIMD2(Float(box.midX) * Float(Self.w), Float(box.midY) * Float(Self.h)), r = SIMD2(max(2, Float(box.width) * Float(Self.w) / 2), max(2, Float(box.height) * Float(Self.h) / 2))
        for j in 0..<Self.h { for i in 0..<Self.w {
            let d = (SIMD2(Float(i), Float(j)) - c) / r, l = simd_length(d), k = Self.bin(s, j * Self.w + i)
            if l < 0.72 { ink[k] += 1 } else if l > 1.35 { back[k] += l < 4 ? 1 : 0.35 }
        } }
        lessons += 1
        let a = ink.reduce(0, +), b = back.reduce(0, +)
        for k in table.indices { let p = (ink[k] + 0.02) / (a + 1), q = (back[k] + 0.4) / (b + 1); table[k] = ink[k] > 0 ? max(0, min(1, (log(p / q) - 0.4) / 2.2)) : 0 }
        // quanto a janela certa vale agora
        let v = value(s, box); typical += (v - typical) * (lessons < 4 ? 1 : 0.3)
    }
    private func value(_ s: Small, _ b: CGRect) -> Float {
        var t: Float = 0, n: Float = 0
        for j in max(0, Int(b.minY * CGFloat(Self.h)))..<max(1, min(Self.h, Int(b.maxY * CGFloat(Self.h)) + 1)) { for i in max(0, Int(b.minX * CGFloat(Self.w)))..<max(1, min(Self.w, Int(b.maxX * CGFloat(Self.w)) + 1)) { t += table[Self.bin(s, j * Self.w + i)]; n += 1 } }
        return n > 0 ? t / n : 0
    }
    /// Acha a ponta. near = onde estava; size = tamanho esperado na imagem. Devolve o centro e a confiança.
    func find(_ s: Small, size: CGSize, near: CGPoint?) -> (at: CGPoint, sure: Float)? {
        guard ready else { return nil }
        let W = Self.w, H = Self.h
        var sum = [Float](repeating: 0, count: (W + 1) * (H + 1)), val = [Float](repeating: 0, count: W * H)
        for j in 0..<H { var row: Float = 0; for i in 0..<W { let v = table[Self.bin(s, j * W + i)]; val[j * W + i] = v; row += v; sum[(j + 1) * (W + 1) + i + 1] = sum[j * (W + 1) + i + 1] + row } }
        let rx = max(2, min(W / 3, Int(size.width * CGFloat(W) / 2))), ry = max(2, min(H / 3, Int(size.height * CGFloat(H) / 2)))
        var best: (Int, Int, Float)?
        for j in stride(from: ry, to: H - ry, by: 2) { for i in stride(from: rx, to: W - rx, by: 2) {
            let a = (j - ry) * (W + 1), b = (j + ry + 1) * (W + 1)
            let t = sum[b + i + rx + 1] - sum[a + i + rx + 1] - sum[b + i - rx] + sum[a + i - rx], n = Float((2 * rx + 1) * (2 * ry + 1))
            var v = t / n / typical
            // perto de onde estava vale mais
            if let q = near { let d = simd_length(SIMD2(Float(q.x) * Float(W) - Float(i), Float(q.y) * Float(H) - Float(j))); v *= 1 - min(0.45, d / Float(W) * 0.9) }
            if v > best?.2 ?? 0.42 { best = (i, j, v) }
        } }
        guard let (i, j, v) = best else { return nil }
        // centro de massa, para não andar aos pulos
        var m = SIMD2<Float>(0, 0), t: Float = 0
        for y in max(0, j - ry)...min(H - 1, j + ry) { for x in max(0, i - rx)...min(W - 1, i + rx) { let k = val[y * W + x]; m += SIMD2(Float(x) + 0.5, Float(y) + 0.5) * k; t += k } }
        guard t > 0 else { return nil }
        m /= t
        return (CGPoint(x: CGFloat(m.x) / CGFloat(W), y: CGFloat(m.y) / CGFloat(H)), min(1, v))
    }
}

/// O chão que falta limpar, em quadradinhos de 4 cm.
struct DirtMap {
    static let cell: Float = 0.04, n = 280, tile = 28
    private(set) var clean = [Float](repeating: 0, count: n * n)
    private(set) var floor = [Bool](repeating: false, count: n * n)
    private(set) var total = 0, done = 0
    /// Muda quando o pedaço de 1,1 m muda: só ele é redesenhado.
    private(set) var version = [Int](repeating: 1, count: (n / tile) * (n / tile))
    static func center(_ k: Int) -> SIMD2<Float> { SIMD2((Float(k % n - n / 2) + 0.5) * cell, (Float(k / n - n / 2) + 0.5) * cell) }
    init() {}
    init(_ m: RoomMap) {
        for k in floor.indices { let c = Self.center(k); floor[k] = m.room(c.x, c.y) > 0; if floor[k] { total += 1 } }
    }
    var part: Float { total > 0 ? Float(done) / Float(total) : 0 }
    func isDirty(_ x: Float, _ z: Float) -> Bool {
        let i = Int((x / Self.cell).rounded(.down)) + Self.n / 2, j = Int((z / Self.cell).rounded(.down)) + Self.n / 2
        guard i >= 0, j >= 0, i < Self.n, j < Self.n else { return false }
        return floor[j * Self.n + i] && clean[j * Self.n + i] < 0.5
    }
    /// A ponta passou de a até b. Devolve quantos quadradinhos novos.
    mutating func wipe(_ a: SIMD2<Float>, _ b: SIMD2<Float>, r: Float) -> Int {
        let lo = simd_min(a, b) - SIMD2(repeating: r + 0.06), hi = simd_max(a, b) + SIMD2(repeating: r + 0.06), h = Self.n / 2
        let i0 = max(1, Int(lo.x / Self.cell) + h - 1), i1 = min(Self.n - 2, Int(hi.x / Self.cell) + h + 1), j0 = max(1, Int(lo.y / Self.cell) + h - 1), j1 = min(Self.n - 2, Int(hi.y / Self.cell) + h + 1)
        guard i0 <= i1, j0 <= j1 else { return 0 }
        let d = b - a, l = max(1e-6, simd_length_squared(d))
        var new = 0, touched = Set<Int>()
        for j in j0...j1 { for i in i0...i1 {
            let k = j * Self.n + i, c = Self.center(k), t = max(0, min(1, simd_dot(c - a, d) / l)), q = simd_length(c - a - d * t)
            let v = max(0, min(1, (r - q) / 0.05 + 0.5)); guard v > clean[k] + 0.01 else { continue }
            if floor[k], clean[k] < 0.5, v >= 0.5 { new += 1 }
            clean[k] = v
            // o quadradinho da beira é usado pelo pedaço vizinho também
            for (x, y) in [(i, j), (i - 1, j), (i + 1, j), (i, j - 1), (i, j + 1), (i - 1, j - 1)] { touched.insert(min(9, y / Self.tile) * (Self.n / Self.tile) + min(9, x / Self.tile)) }
        } }
        done += new
        for t in touched { version[t] += 1 }
        return new
    }
    /// Malha de um pedaço. y = altura do chão.
    func mesh(_ t: Int, y: Float) -> [SceneVertex] {
        let n = Self.n, h = Self.cell / 2, w = n / Self.tile, i0 = t % w * Self.tile, j0 = t / w * Self.tile
        var o: [SceneVertex] = []
        // valor de cada canto: média dos quatro vizinhos
        func corner(_ i: Int, _ j: Int) -> SIMD4<Float> {
            var c: Float = 0, f: Float = 0
            for (x, z) in [(i - 1, j - 1), (i, j - 1), (i - 1, j), (i, j)] { let k = max(0, min(n - 1, z)) * n + max(0, min(n - 1, x)); c += clean[k]; f += floor[k] ? 1 : 0 }
            return SIMD4(c / 4, f / 4, 0, 0)
        }
        for j in j0..<(j0 + Self.tile) { for i in i0..<(i0 + Self.tile) {
            let k = j * n + i; guard floor[k], clean[k] < 0.995 else { continue }
            let m = Self.center(k), q = [P3(m.x - h, y, m.y + h), P3(m.x + h, y, m.y + h), P3(m.x + h, y, m.y - h), P3(m.x - h, y, m.y - h)], c = [corner(i, j + 1), corner(i + 1, j + 1), corner(i + 1, j), corner(i, j)]
            for a in [0, 1, 2, 0, 2, 3] { o.append(SceneVertex(p: SIMD4(q[a], 1), n: SIMD4(0, 1, 0, 0), c: c[a], u: SIMD4(0, 0, 23, 1))) }
        } }
        // pedaço todo limpo: um triângulo que não aparece
        return o.isEmpty ? [SceneVertex](repeating: SceneVertex(p: SIMD4(0, -99, 0, 1), n: SIMD4(0, 1, 0, 0), c: SIMD4(1, 0, 0, 0), u: SIMD4(0, 0, 23, 1)), count: 3) : o
    }
}

/// Quanto a pessoa já limpou na vida: nível e dias seguidos.
struct CleanDiary {
    var store = UserDefaults.standard
    var points: Int { store.integer(forKey: "limpeza.pontos") }
    var level: Int { 1 + Int((Float(points) / 400).squareRoot()) }
    var days: Int { store.integer(forKey: "limpeza.dias") }
    func add(_ p: Int, today: Date = Date()) {
        store.set(points + p, forKey: "limpeza.pontos")
        let c = Calendar.current, d = c.startOfDay(for: today)
        if let l = store.object(forKey: "limpeza.ultimo") as? Date {
            let gap = c.dateComponents([.day], from: l, to: d).day ?? 9
            if gap == 0 { return }
            store.set(gap == 1 ? days + 1 : 1, forKey: "limpeza.dias")
        } else { store.set(1, forKey: "limpeza.dias") }
        store.set(d, forKey: "limpeza.ultimo")
    }
}

/// Quem lê a sala com a câmera (lava e limpeza).
protocol RoomReader: AnyObject { var map: RoomMap { get }; var wantsScan: Bool { get }; var floorSeen: Bool { get set } }
extension LavaRunGame: RoomReader {}

/// Limpar a casa vira jogo: o chão some debaixo de grama, mar, espaço, lava ou neve, e o aspirador de verdade revela.
final class CleanGame: SceneArena, Buttoned, RoomReader {
    let id: Float = 39
    var floor: Float = 1.3 { didSet { if stage == .scan { map.floorY = -floor } } } // acertar a altura não apaga o que já foi lido
    var floorSeen = false
    var wall: Float = 2.4, events: [String] = []
    private(set) var time: Float = 0
    enum Stage { case scan, tool, ready, run, won }
    private(set) var stage = Stage.scan
    let map = RoomMap()
    var wantsScan: Bool { stage == .scan }
    private(set) var dirt = DirtMap()
    static let themes = ["Grama", "Mar", "Espaço", "Lava", "Neve"]
    private(set) var theme = UserDefaults.standard.integer(forKey: "limpeza.tema") % 5
    var diary = CleanDiary()

    // ponta do aspirador
    var finder = ToolFinder()
    /// Ponto do chão para onde a pessoa olha; usado quando não dá para seguir o aspirador.
    var gaze: P3?
    private(set) var byGaze = false
    /// Tem um móvel ou parede no caminho do olhar.
    var blocked = false
    /// Tem LiDAR: o chão e os móveis vêm medidos, sem precisar pintar com o olhar.
    var sees = false
    private var lastGaze: P3?
    private(set) var head: P3?
    private var headTime: Float = -9, hold: Float = 0, jump: (P3, Int)?, ring: P3?
    /// O aparelho tem que procurar a ponta agora.
    var wantsTool: Bool { !byGaze && (stage == .tool || stage == .run) }
    /// Enquanto aprende: onde a ponta deve estar.
    var lesson: P3? { stage == .tool ? ring : nil }
    var lost: Bool { stage == .run && !byGaze && time - headTime > 1.2 }

    struct Prize { var p: P3, kind: Int, born: Float, v = P3(0, 0, 0), seed: Float }
    private(set) var prizes: [Prize] = []
    private var smoke = Smoke(), bits: [Chunk] = [], hands = HandPair()
    private(set) var points = 0, coins = 0, combo = 0
    private var comboTime: Float = 0, clock: Float = 0, spawn: Float = 0, text = "", textTime: Float = 0, refreshAt: Float = 0, scanTime: Float = 0, sound: Float = 0, mark = 0
    init() { map.floorY = -1.3 }
    private func say(_ s: String, _ t: Float = 3) { text = s; textTime = t }
    var progress: Float { min(1, map.area / 6) }

    var buttons: [ArenaButton] {
        let looks = ArenaButton(symbol: "paintpalette.fill", title: { [weak self] in "Chão: " + Self.themes[self?.theme ?? 0] }) { [weak self] in self?.nextTheme() }
        switch stage {
        case .scan: return map.area > 1.6 ? [ArenaButton(symbol: "checkmark", title: { "Pronto, já mostrei o chão" }, big: true) { [weak self] in self?.endScan() }] : []
        case .tool: return [looks, ArenaButton(symbol: "scope", title: { "Sem reconhecer: usar o olhar" }) { [weak self] in self?.useGaze() }]
        case .ready: return [ArenaButton(symbol: "play.fill", title: { "COMEÇAR A LIMPAR" }, big: true) { [weak self] in self?.go() }, looks]
        case .run: return [looks, ArenaButton(symbol: "viewfinder", title: { "Mostrar o aspirador de novo" }) { [weak self] in self?.teach() }, ArenaButton(symbol: "flag.checkered", title: { "Terminei" }) { [weak self] in self?.win() }]
        case .won: return [ArenaButton(symbol: "play.fill", title: { "OUTRO CÔMODO" }, big: true) { [weak self] in self?.again() }, looks]
        }
    }
    func nextTheme() { theme = (theme + 1) % Self.themes.count; UserDefaults.standard.set(theme, forKey: "limpeza.tema"); events.append("portal") }
    func endScan() {
        map.refresh(); guard map.area > 1.6 else { say("Preciso ver mais chão livre", 4); return }
        dirt = DirtMap(map); events += ["ponto", "portal"]; teach()
    }
    func teach() { if stage != .run { points = 0; coins = 0; clock = 0 }; stage = .tool; finder = ToolFinder(); hold = 0; ring = nil; head = nil; byGaze = false; say("Ponha a ponta do aspirador dentro do círculo e segure parado", 8) }
    func useGaze() { byGaze = true; stage = clock > 0 ? .run : .ready; say("Olhe para onde está limpando", 5) }
    private func again() { stage = .scan; scanTime = 0; map.clearAll(); prizes = []; points = 0; coins = 0; clock = 0; mark = 0; say("Mostre o chão do outro cômodo") }
    func go() { stage = .run; prizes = []; bits = []; combo = 0; spawn = 0; if clock == 0 { mark = 0 }; events += ["sino"]; say("Valendo! Limpe tudo", 3) }

    /// A câmera achou a ponta (ou não). p = lugar no chão.
    func saw(_ p: P3?, sure: Float) {
        guard let p else { return }
        guard stage == .run else { return }
        if let h = head, time - headTime < 1.0, simd_length(p - h) > 0.55 {
            // pulo grande: só acredita se repetir
            if let j = jump, simd_length(j.0 - p) < 0.35 { jump = (p, j.1 + 1); if j.1 < 4 { return } } else { jump = (p, 1); return }
        }
        jump = nil
        let a = head.map { time - headTime < 0.5 && simd_length($0 - p) < 0.9 ? $0 : p } ?? p, q = a + (p - a) * 0.6
        head = q; headTime = time
        sweep(a, q)
    }
    /// No círculo só tem chão: ainda não puseram a ponta.
    func nothing() { if stage == .tool, hold > 0 { hold = max(0, hold - 0.5); if hold == 0 { finder = ToolFinder() } } }
    /// Uma aula: a imagem do círculo foi usada para aprender.
    func learned() {
        guard stage == .tool else { return }
        hold += 1
        if hold >= 14 {
            if finder.ready { stage = clock > 0 ? .run : .ready; head = ring; headTime = time; events += ["ponto", "sino"]; say("Aprendi o seu aspirador!", 4) }
            else { finder = ToolFinder(); hold = 0; events.append("dor"); say("A ponta tem a mesma cor do chão. Cole uma fita colorida nela, ou use o olhar", 7) }
        }
    }
    private func sweep(_ a: P3, _ b: P3) {
        let r: Float = 0.155, new = dirt.wipe(SIMD2(a.x, a.z), SIMD2(b.x, b.z), r: r)
        if new > 0 {
            points += new; comboTime = 1.6; combo = min(9, combo + (new > 30 ? 1 : 0))
            if sound <= 0 { sound = 0.16; events.append("sopro") }
            if uni(0, 1) < 0.5 { smoke.add(b + P3(uni(-0.12, 0.12), 0.03, uni(-0.12, 0.12)), P3(uni(-0.2, 0.2), uni(0.2, 0.5), uni(-0.2, 0.2)), size: 0.03, grow: 0.08, life: 0.5, tint: [P3(0.35, 0.7, 0.25), P3(0.5, 0.8, 1), P3(0.6, 0.5, 1), P3(1, 0.4, 0.1), P3(1, 1, 1)][theme], alpha: 0.5) }
            let k = Int(dirt.part * 4); if k > mark, k < 4 { mark = k; events += ["ponto", "sino"]; say(["", "Um quarto já foi!", "Metade! Continue", "Falta pouco!"][k], 3) }
        }
        for i in prizes.indices.reversed() where simd_length(SIMD2(prizes[i].p.x - b.x, prizes[i].p.z - b.z)) < 0.24 {
            let c = prizes.remove(at: i), v = [25, 60, 200][c.kind] * (1 + combo / 3)
            points += v; coins += 1; combo = min(9, combo + 1); comboTime = 2.5; events += c.kind == 2 ? ["ponto", "portal"] : ["ponto"]
            if c.kind == 2 { say("TESOURO! +\(v)", 3) }
            for _ in 0..<14 { bits.append(Chunk(p: c.p, v: P3(uni(-0.9, 0.9), uni(0.8, 2), uni(-0.9, 0.9)), q: turnY(uni(0, 6)), w: rnd3(9), s: P3(0.014, 0.014, 0.014), tint: c.kind == 1 ? P3(0.5, 0.9, 0.3) : P3(1, 0.8, 0.15), life: 0.9)) }
        }
    }
    func win() {
        guard stage == .run else { return }
        stage = .won; let stars = dirt.part > 0.9 ? 3 : dirt.part > 0.6 ? 2 : 1
        points += stars * 100; let was = diary.level; diary.add(points)
        say(String(repeating: "★", count: stars) + "  +\(points) pontos" + (diary.level > was ? "  SUBIU PARA O NÍVEL \(diary.level)!" : ""), 60); events += ["sino", "ponto", "portal"]
        let c = head ?? P3(0, -floor, -1); for _ in 0..<150 { bits.append(Chunk(p: c + P3(0, 0.4, 0), v: P3(uni(-1.5, 1.5), uni(1.8, 3.8), uni(-1.5, 1.5)), q: turnY(uni(0, 6)), w: rnd3(9), s: P3(0.022, 0.003, 0.034), tint: [P3(1, 0.75, 0.1), P3(0.95, 0.2, 0.2), P3(0.2, 0.7, 1), P3(0.3, 0.9, 0.3)].randomElement()!, life: uni(2, 4))) }
    }
    func update(dt: Float, eye: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt; comboTime -= dt; sound -= dt; smoke.update(dt); hands.update(g, eye: eye, dt: dt)
        if textTime < 0 { text = "" }; if comboTime < 0 { combo = 0 }
        for i in bits.indices { bits[i].life -= dt; bits[i].v.y -= 3.2 * dt; bits[i].p += bits[i].v * dt; bits[i].q = spin(bits[i].q, bits[i].w, dt) }
        bits.removeAll { $0.life < 0 || $0.p.y < -floor }
        switch stage {
        case .scan:
            scanTime += dt; map.time = time; refreshAt -= dt
            if floorSeen {
                map.walk(eye)
                // pinta o chão com o olhar, como uma lanterna
                if !sees, let q = gaze, !blocked, simd_length(SIMD2(q.x - eye.x, q.z - eye.z)) < 3.0 {
                    let a = lastGaze.map { simd_length($0 - q) < 0.7 ? $0 : q } ?? q
                    map.brush(SIMD2(a.x, a.z), SIMD2(q.x, q.z), r: 0.38); lastGaze = q
                } else { lastGaze = nil }
            }
            if refreshAt <= 0 { refreshAt = 0.25; map.refresh() }
            if textTime < 0 { text = !floorSeen ? "Aponte para o chão para eu achar a altura" : (map.area < 1.6 ? "Olhe para o chão que vai limpar: ele acende" : "Acenda todo o chão e aperte Pronto") }
        case .tool:
            // o círculo fica no chão, um pouco à frente, e para quando começa a aprender
            if let q = gaze, ring == nil || (hold == 0 && simd_length(q - ring!) > 0.45) { ring = P3(q.x, -floor, q.z) }
            if textTime < 0 { text = hold > 0 ? "Aprendendo… segure parado" : "Ponha a ponta do aspirador dentro do círculo" }
        case .ready: if textTime < 0 { text = "Aperte COMEÇAR" }
        case .run:
            clock += dt
            if byGaze, let q = gaze { let p = P3(q.x, -floor, q.z), a = head.map { simd_length($0 - p) < 0.6 ? $0 : p } ?? p, b = a + (p - a) * min(1, dt * 8); head = b; headTime = time; sweep(a, b) }
            else if lost, textTime < 0 { text = "Não estou vendo a ponta. Olhe para ela" }
            treasures(dt)
            if dirt.part > 0.96 { win() }
        case .won: break
        }
    }
    private func treasures(_ dt: Float) {
        spawn -= dt
        if spawn < 0, prizes.count < 7 {
            spawn = uni(0.8, 1.8)
            // só nasce onde ainda está sujo
            for _ in 0..<30 { let k = Int.random(in: 0..<dirt.floor.count), c = DirtMap.center(k); guard dirt.floor[k], dirt.isDirty(c.x, c.y), !prizes.contains(where: { simd_length(SIMD2($0.p.x, $0.p.z) - c) < 0.5 }) else { continue }
                let x = uni(0, 1); prizes.append(Prize(p: P3(c.x, -floor + 0.10, c.y), kind: x < 0.68 ? 0 : x < 0.95 ? 1 : 2, born: time, seed: uni(0, 9))); break }
        }
        for i in prizes.indices where prizes[i].kind == 1 { // bichinhos de poeira fogem devagar
            var v = P3(sin(time * 0.9 + prizes[i].seed * 7), 0, cos(time * 0.7 + prizes[i].seed * 5)) * 0.12
            if let h = head { let d = prizes[i].p - h, l = simd_length(d); if l < 0.7, l > 0.01 { v += P3(d.x, 0, d.z) / l * 0.22 } }
            let q = prizes[i].p + v * dt; if dirt.isDirty(q.x, q.z) { prizes[i].p = q; prizes[i].v = v }
        }
        prizes.removeAll { !dirt.isDirty($0.p.x, $0.p.z) && time - $0.born > 1 }
    }
    var detail: String? { "Nível \(diary.level) · \(diary.points) pontos · \(diary.days) dia\(diary.days == 1 ? "" : "s") seguido\(diary.days == 1 ? "" : "s")\nO chão de mentira esconde fio, brinquedo e degrau. Tire do caminho antes e ande devagar." }
    var score: (left: String, right: String, message: String) {
        switch stage {
        case .scan: return ("Lendo o chão \(Int(progress * 100))%", "\(String(format: "%.1f", map.area).replacingOccurrences(of: ".", with: ",")) m²", text)
        case .run, .won: return ("Limpo \(Int(dirt.part * 100))%", "\(points) pts" + (combo > 2 ? "  x\(1 + combo / 3)" : ""), text)
        default: return ("", "", text)
        }
    }
    var look: SceneLook {
        var l = SceneLook(); l.center = P3(0, -floor + 0.4, 0); l.radius = 2.8; l.shadow = 0.5
        if theme == 3 { l.ground = P3(0.6, 0.3, 0.14) }
        if stage == .run, let h = head, !lost { l.tool = SIMD4(h.x, h.y, h.z, byGaze ? 0.06 : 0.17) }
        return l
    }
    var solids: [Solid] {
        var o: [Solid] = []; let r = Root(p: P3(0, map.floorY, 0)), v = map.version
        if stage == .scan { return [Solid(key: "tapete", version: v, vertices: { [map] in map.carpet() }, tint: SIMD4(0.35, 0.85, 0.80, 1), shadow: false, place: r, soft: true)] }
        guard stage != .won || dirt.part < 1 else { return [] }
        guard stage != .tool || clock > 0 else { return o }
        let y = -floor + 0.004, d = dirt
        for t in d.version.indices where any[t] { o.append(Solid(key: "sujo\(t)", version: d.version[t] + round * 100000, vertices: { d.mesh(t, y: y) }, shadow: false, ext: SIMD4(Float(theme), 0, 0, 0))) }
        return o
    }
    /// Pedaços que têm chão.
    private var any: [Bool] { if anyRound == round, !anyCache.isEmpty { return anyCache }; var a = [Bool](repeating: false, count: dirt.version.count); let w = DirtMap.n / DirtMap.tile; for k in dirt.floor.indices where dirt.floor[k] { a[k / DirtMap.n / DirtMap.tile * w + k % DirtMap.n / DirtMap.tile] = true }; anyCache = a; anyRound = round; return a }
    private var anyCache: [Bool] = [], anyRound = -1
    private var round: Int { map.version }
    func items(eye: P3) -> [Item] {
        var o: [Item] = []; let one = P3(1, 1, 1)
        func ringAt(_ p: P3, _ r: Float, _ c: SIMD4<Float>) { o.append(Item(shape: .holo, p: p + P3(0, 0.012, 0), s: P3(r, 1, r), tint: c, ext: SIMD4(1, 0, 0, 0), soft: true, shadow: false)) }
        if stage == .tool, let r = ring { ringAt(r, 0.24, hold > 0 ? SIMD4(0.3, 1, 0.4, 1) : SIMD4(0.3, 0.8, 1, 1)); for i in 0..<Int(min(14, hold)) { let a = Float(i) / 14 * 2 * .pi; o.append(Item(shape: .glow, p: r + P3(sin(a) * 0.27, 0.02, -cos(a) * 0.27), s: one * 0.022, tint: SIMD4(0.3, 1, 0.4, 1), ext: SIMD4(0, 0, 1, 0), shadow: false)) } }
        if stage == .scan, floorSeen, !blocked, let q = gaze { ringAt(P3(q.x, -floor, q.z), 0.38, SIMD4(0.75, 1, 0.95, 0.55)) }
        if stage == .run, let h = head, !lost { ringAt(h, 0.20, SIMD4(1, 1, 1, 0.75)) }
        for c in prizes {
            let k = smooth((time - c.born) / 0.4), up = P3(0, 0.03 * sin(time * 3 + c.seed), 0)
            switch c.kind {
            case 0: o.append(Item(shape: .tube, p: c.p + up, q: turnY(time * 2.4 + c.seed) * simd_quatf(angle: .pi / 2, axis: P3(1, 0, 0)), s: P3(0.11, 0.018, 0.11) * k, tint: SIMD4(0.95, 0.42, 0.02, 1), ext: SIMD4(0, 0, 0.06, 0))); o.append(Item(shape: .tube, p: c.p + up, q: turnY(time * 2.4 + c.seed) * simd_quatf(angle: .pi / 2, axis: P3(1, 0, 0)), s: P3(0.078, 0.021, 0.078) * k, tint: SIMD4(1, 0.62, 0.06, 1), ext: SIMD4(0, 0, 0.12, 0), shadow: false))
            case 1: // bichinho de poeira
                let f = turnY(atan2(c.v.x, c.v.z)), b = c.p + P3(0, abs(sin(time * 6 + c.seed)) * 0.03 - 0.02, 0)
                o.append(Item(shape: .ball, p: b, q: f, s: P3(0.13, 0.11, 0.13) * k, tint: SIMD4(0.42, 0.36, 0.46, 1)))
                for s in [Float(-1), 1] { o.append(Item(shape: .ball, p: b + f.act(P3(s * 0.028, 0.022, 0.052)) * k, s: one * 0.034 * k, tint: SIMD4(1, 1, 1, 1))); o.append(Item(shape: .ball, p: b + f.act(P3(s * 0.028, 0.022, 0.066)) * k, s: one * 0.016 * k, tint: SIMD4(0.02, 0.02, 0.03, 1))) }
            default: // baú
                o.append(Item(shape: .wood, p: c.p - P3(0, 0.08, 0), q: turnY(c.seed), s: P3(0.20, 0.10, 0.14) * k, tint: SIMD4(0.40, 0.20, 0.07, 1), ext: SIMD4(0.20, 0.10, 0.14, 3))); o.append(Item(shape: .soft, p: c.p + P3(0, 0.0, 0), q: turnY(c.seed), s: P3(0.215, 0.05, 0.155) * k, tint: SIMD4(0.42, 0.16, 0.03, 1), ext: SIMD4(0, 0, 0.04, 0))); o.append(Item(shape: .glow, p: c.p + turnY(c.seed).act(P3(0, -0.015, 0.082)) * k, s: P3(0.045, 0.05, 0.02) * k, tint: SIMD4(1, 0.65, 0.1, 1), ext: SIMD4(0, 0, 0.8 + 0.5 * sin(time * 4), 0), shadow: false))
            }
        }
        for b in bits { o.append(Item(shape: .box, p: b.p, q: b.q, s: b.s, tint: SIMD4(b.tint, 1), ext: SIMD4(0, 0, 0.3, 0), shadow: false)) }
        return o + smoke.items(eye: eye)
    }
    /// Sala de mentira, para fotos e testes.
    func demo(_ t: Float) {
        for f in 0..<40 { let a = Float(f) * 0.21, e = P3(sin(a * 0.5) * 0.7, 0, cos(a * 0.5) * 0.9); map.walk(e); for _ in 0..<900 { let y = a + uni(-0.7, 0.7), p = uni(-1.1, -0.35), d = P3(sin(y) * cos(p), sin(p), -cos(y) * cos(p)), q = e + d * (-floor / d.y); if abs(q.x) < 2, abs(q.z) < 2.4 { map.add(q, eye: e, color: P3(0.45, 0.34, 0.2)) } } }
        map.refresh(); if t < 1 { return }
        theme = max(0, min(4, Int(t) - 1)); endScan(); stage = .ready; go(); let y = -floor
        for i in 0...60 { let k = Float(i) / 60; time += 0.05; saw(P3(-0.75 + sin(k * 5) * 0.35, y, 0.2 - 2.1 * k), sure: 1) }
        for i in 0...50 { let k = Float(i) / 50; time += 0.05; saw(P3(-0.75 + sin(5) * 0.35 + 1.2 * k, y, -1.9 + 1.0 * k * k), sure: 1) }
        prizes = [Prize(p: P3(0.55, y + 0.10, -1.55), kind: 0, born: 0, seed: 1), Prize(p: P3(-0.1, y + 0.10, -1.25), kind: 1, born: 0, v: P3(0.1, 0, 0.2), seed: 2), Prize(p: P3(0.9, y + 0.1, -1.9), kind: 2, born: 0, seed: 0.5), Prize(p: P3(-0.95, y + 0.10, -2.1), kind: 0, born: 0, seed: 4)]
    }
}
