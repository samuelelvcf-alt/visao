import Foundation
import simd

/// Uma peça de um objeto: malha em volta do próprio meio, lugar montado e para onde vai quando abre.
struct Piece {
    var name: String, info: String, home: P3, out: P3, q = turnY(0), mesh: [SceneVertex], glass = false
    /// Movimento da peça funcionando: deslocamento e giro.
    var run: ((Float) -> (P3, simd_quatf))? = nil
    var radius: Float { mesh.reduce(0) { max($0, simd_length(P3($1.p.x, $1.p.y, $1.p.z))) } }
}
/// Um objeto que se desmonta.
final class Exploded {
    let key: String, name: String, about: String, pieces: [Piece]
    /// Tamanho no quarto: metros por unidade.
    let k: Float
    /// Até onde cabe quando abre inteiro.
    init(key: String, name: String, about: String, k: Float, pieces: [Piece]) { self.key = key; self.name = name; self.about = about; self.k = k
        // o meio do objeto fica no meio da mão
        var lo = P3(repeating: 99), hi = P3(repeating: -99)
        for p in pieces { for v in p.mesh { let w = p.home + p.q.act(P3(v.p.x, v.p.y, v.p.z)); lo = simd_min(lo, w); hi = simd_max(hi, w) } }
        let c = (lo + hi) / 2
        self.pieces = pieces.map { var p = $0; p.home -= c; return p }
    }
}

/// Receita de objeto que vem do computador (feita pela IA), em formas simples.
struct Recipe: Codable {
    struct Part: Codable {
        var name: String, info: String?, shape: String, pos: [Float], rot: [Float]?, size: [Float], color: String?, gloss: Float?, glass: Bool?, out: [Float]?, profile: [[Float]]?
        var copies: [[Float]]?
    }
    var name: String, about: String?, parts: [Part]

    private static func v(_ a: [Float]?, _ d: P3) -> P3 { guard let a, a.count >= 3, a.allSatisfy({ $0.isFinite }) else { return d }; return P3(a[0], a[1], a[2]) }
    static func rgb(_ s: String?) -> P3 { guard let s, let n = UInt32(s.replacingOccurrences(of: "#", with: ""), radix: 16) else { return P3(0.7, 0.7, 0.72) }; return P3(Float(n >> 16 & 255), Float(n >> 8 & 255), Float(n & 255)) / 255 }
    static func turn(_ e: P3) -> simd_quatf { let r = e * (.pi / 180); return simd_quatf(angle: r.y, axis: P3(0, 1, 0)) * simd_quatf(angle: r.x, axis: P3(1, 0, 0)) * simd_quatf(angle: r.z, axis: P3(0, 0, 1)) }
    private static func shape(_ p: Part) -> Build {
        var b = Build(); let c = rgb(p.color), s = simd_clamp(v(p.size, P3(1, 1, 1)), P3(repeating: 0.004), P3(repeating: 6)); b.paint(c.x, c.y, c.z, max(0, min(1, p.gloss ?? 0.4)), mat: p.glass == true ? 20 : 0)
        let h = s / 2
        switch p.shape.lowercased() {
        case "sphere", "esfera", "ellipsoid": b.ball(P3(0, 0, 0), h, 26)
        case "cylinder", "cilindro", "tube": var o = b; o.pipe(P3(0, -h.y, 0), P3(0, h.y, 0), 1, 1, 28); b.v = o.v.map { var x = $0; x.p.x *= h.x; x.p.z *= h.z; return x }
        case "cone": var o = b; o.pipe(P3(0, -h.y, 0), P3(0, h.y, 0), 1, 0.01, 28); b.v = o.v.map { var x = $0; x.p.x *= h.x; x.p.z *= h.z; return x }
        case "ring", "torus", "anel": let t = min(h.x * 0.9, h.y); b.lathe((0...12).map { let a = Float($0) / 12 * 2 * .pi; return SIMD2(h.x - t + cos(a) * t, sin(a) * t) }, 36)
        case "halfsphere", "hemisphere", "cupula": b.lathe((0...10).map { let a = Float($0) / 10 * .pi / 2; return SIMD2(max(0.001, cos(a) * h.x), -h.y + sin(a) * s.y) }, 30); b.lathe([SIMD2(0.001, -h.y), SIMD2(h.x, -h.y)], 30)
        case "capsule", "capsula": let r = min(h.x, h.y); b.lathe((0...16).map { let a = -Float.pi / 2 + Float($0) / 16 * .pi; return SIMD2(max(0.001, cos(a) * r), sin(a) * r + (a > 0 ? h.y - r : r - h.y)) }, 24)
        case "lathe", "torno":
            let q = (p.profile ?? []).filter { $0.count >= 2 && $0.allSatisfy { $0.isFinite } }.prefix(60).map { SIMD2(max(0.001, min(6, abs($0[0]))), max(-6, min(6, $0[1]))) }
            if q.count > 1 { b.lathe(Array(q), 36) } else { b.soft(P3(0, 0, 0), h, min(h.x, min(h.y, h.z)) * 0.3, 2) }
        default: b.soft(P3(0, 0, 0), h, min(h.x, min(h.y, h.z)) * 0.30, 2)
        }
        return b
    }
    /// Transforma a receita em malhas. Vale até com número estranho da IA.
    func build(key: String) -> Exploded? {
        let list = parts.prefix(60); guard !list.isEmpty else { return nil }
        var o: [Piece] = [], lo = P3(repeating: 99), hi = P3(repeating: -99)
        for (i, p) in list.enumerated() {
            var m = Self.shape(p); let at = simd_clamp(Self.v(p.pos, P3(0, 0, 0)), P3(repeating: -8), P3(repeating: 8)), q = Self.turn(Self.v(p.rot, P3(0, 0, 0)))
            if let c = p.copies, !c.isEmpty { let one = m; m = Build(); for x in c.prefix(40) { m.add(one, q.inverse.act(Self.v(x, P3(0, 0, 0)))) } }
            var out = Self.v(p.out, P3(0, 0, 0)); if simd_length(out) < 0.02 { out = P3(0, (Float(i) - Float(list.count - 1) / 2) * 0.45, 0) }
            for v in m.v { let w = at + q.act(P3(v.p.x, v.p.y, v.p.z)); lo = simd_min(lo, w); hi = simd_max(hi, w) }
            o.append(Piece(name: String(p.name.prefix(60)), info: String((p.info ?? "").prefix(400)), home: at, out: simd_clamp(out, P3(repeating: -6), P3(repeating: 6)), q: q, mesh: m.v, glass: p.glass == true))
        }
        let c = (lo + hi) / 2, size = max(0.05, (hi - lo).max()); for i in o.indices { o[i].home -= c }
        return Exploded(key: key, name: String(name.prefix(60)), about: String((about ?? "").prefix(400)), k: 0.24 / size, pieces: o)
    }
}

/// Objetos que já vêm prontos.
enum Library {
    static let ready: [Exploded] = [eye, remote, wheel, engine, earth]
    private static let toZ = simd_quatf(angle: .pi / 2, axis: P3(1, 0, 0))
    /// Casca de esfera entre dois ângulos a partir do topo (y).
    private static func shell(_ b: inout Build, _ R: Float, _ r: Float, _ a0: Float, _ a1: Float, _ n: Int = 44, shade: ((P3) -> (P3, Float))? = nil) {
        var q: [SIMD2<Float>] = []; let N = 34
        for i in 0...N { let a = a1 + (a0 - a1) * Float(i) / Float(N); q.append(SIMD2(max(0.001, sin(a) * R), cos(a) * R)) }
        for i in 0...N { let a = a0 + (a1 - a0) * Float(i) / Float(N); q.append(SIMD2(max(0.001, sin(a) * r), cos(a) * r)) }
        q.append(q[0]); b.lathe(q, n, shade: shade)
    }
    private static func make(_ c: P3, _ g: Float = 0.4, glass: Bool = false, _ f: (inout Build) -> Void) -> [SceneVertex] { var b = Build(); b.paint(c.x, c.y, c.z, g, mat: glass ? 20 : 0); f(&b); return b.v }

    private static let eye: Exploded = {
        let vein: (P3) -> (P3, Float) = { p in let n = abs(noise(p.x * 6 + 3 + 2 * noise(p.z * 5, p.y * 5), p.z * 6 + p.y * 4) - 0.5), k = smooth((0.05 - n) / 0.05) * 0.55 * noise(p.x * 2 + 7, p.z * 2); return (P3(0.95, 0.93, 0.90) * (1 - k) + P3(0.82, 0.22, 0.20) * k, 1) }
        let ret: (P3) -> (P3, Float) = { p in let n = abs(noise(p.x * 4 + 9, p.z * 4 + p.y * 2) - 0.5); let base = P3(0.90, 0.42, 0.20); return simd_length(SIMD2(p.x - 0.25, p.z)) < 0.13 && p.y < 0 ? (P3(0.98, 0.85, 0.55), 1) : (n < 0.03 ? P3(0.55, 0.05, 0.05) : base, 1) }
        let iris: (P3) -> (P3, Float) = { p in let r = simd_length(SIMD2(p.x, p.z)), a = atan2(p.z, p.x), s = noise(a * 9 + 20, r * 7) * 0.5 + 0.5 * noise(a * 26 + 50, r * 3); let k = r > 0.47 ? P3(0.05, 0.10, 0.16) : P3(0.10, 0.36, 0.52) * (0.55 + 0.9 * s) + (r < 0.27 ? P3(0.35, 0.20, 0.03) * s : P3(0, 0, 0)); return (k, 1) }
        var o: [Piece] = [
            Piece(name: "Córnea", info: "Janela transparente da frente. É ela que mais desvia a luz: faz cerca de dois terços do foco.", home: P3(0, 0, 0.55), out: P3(0, 0, 2.35), q: toZ, mesh: make(P3(0.75, 0.90, 1), 1, glass: true) { b in shell(&b, 0.66, 0.60, 0, 1.02) }, glass: true),
            Piece(name: "Íris e pupila", info: "A parte colorida. É um músculo que abre e fecha o buraco do meio, a pupila, para controlar quanta luz entra.", home: P3(0, 0, 0.84), out: P3(0, 0, 1.70), q: toZ, mesh: make(P3(1, 1, 1), 0.3) { b in b.lathe([SIMD2(0.54, -0.02), SIMD2(0.54, 0.02), SIMD2(0.45, 0.028), SIMD2(0.36, 0.034), SIMD2(0.27, 0.034), SIMD2(0.19, 0.022), SIMD2(0.19, -0.02), SIMD2(0.36, -0.02), SIMD2(0.54, -0.02)], 72, shade: iris); b.paint(0.008, 0.008, 0.010, 0.2); b.lathe([SIMD2(0.21, -0.012), SIMD2(0.001, -0.012)], 40) }),
            Piece(name: "Cristalino", info: "Lente que muda de formato para focar de perto e de longe. Quando fica opaca, é a catarata.", home: P3(0, 0, 0.62), out: P3(0, 0, 1.25), q: toZ, mesh: make(P3(1, 0.96, 0.80), 1, glass: true) { b in b.ball(P3(0, 0, 0), P3(0.42, 0.19, 0.42), 32) }, glass: true),
            Piece(name: "Músculo ciliar", info: "Anel que segura o cristalino e aperta ou solta para ele mudar de formato.", home: P3(0, 0, 0.62), out: P3(0, 0, 0.80), q: toZ, mesh: make(P3(0.72, 0.22, 0.18), 0.4) { b in b.lathe((0...12).map { let a = Float($0) / 12 * 2 * .pi; return SIMD2(0.56 + cos(a) * 0.09, sin(a) * 0.09) }, 48, wob: { (a: Float, _: Float) -> Float in 1 + 0.03 * sin(a * 36) }) }),
            Piece(name: "Esclera (frente)", info: "O branco do olho: capa dura que protege e dá forma.", home: P3(0, 0, 0), out: P3(0, 0, 0.42), q: toZ, mesh: make(P3(0.95, 0.93, 0.9), 0.6) { b in shell(&b, 1, 0.95, 0.56, 1.45, 110, shade: vein) }),
            Piece(name: "Humor vítreo", info: "Gelatina transparente que enche o olho e mantém ele redondo.", home: P3(0, 0, -0.06), out: P3(0, 0, -0.35), mesh: make(P3(0.70, 0.88, 0.95), 0.9, glass: true) { b in b.ball(P3(0, 0, 0), P3(0.82, 0.82, 0.80), 34) }, glass: true),
            Piece(name: "Retina", info: "Funciona como o sensor da câmera: tem mais de 100 milhões de células que transformam luz em sinal elétrico.", home: P3(0, 0, 0), out: P3(0, 0, -1.15), q: toZ, mesh: make(P3(0.9, 0.42, 0.2), 0.4) { b in shell(&b, 0.885, 0.85, 1.25, 3.14, 110, shade: ret) }),
            Piece(name: "Coroide", info: "Camada cheia de vasos de sangue. Leva oxigênio e comida para a retina.", home: P3(0, 0, 0), out: P3(0, 0, -1.65), q: toZ, mesh: make(P3(0.42, 0.06, 0.06), 0.4) { b in shell(&b, 0.94, 0.895, 1.35, 3.14) }),
            Piece(name: "Esclera (fundo)", info: "A mesma capa branca, na parte de trás. Os músculos prendem nela.", home: P3(0, 0, 0), out: P3(0, 0, -2.20), q: toZ, mesh: make(P3(0.95, 0.93, 0.9), 0.6) { b in shell(&b, 1, 0.95, 1.45, 3.14, 110, shade: vein) }),
            Piece(name: "Nervo óptico", info: "Cabo com cerca de um milhão de fios que leva a imagem para o cérebro. Onde ele sai fica o ponto cego.", home: P3(0.25, 0, -1.25), out: P3(0, 0, -2.75), q: toZ, mesh: make(P3(0.95, 0.80, 0.45), 0.3) { b in b.pipe(P3(0, 0.32, 0), P3(0, -0.45, 0), 0.15, 0.13, 20); b.paint(0.8, 0.12, 0.1, 0.4); b.pipe(P3(0.03, 0.3, 0.02), P3(0.03, -0.52, 0.02), 0.03, 0.03, 8); b.paint(0.2, 0.25, 0.7, 0.4); b.pipe(P3(-0.05, 0.3, 0.02), P3(-0.05, -0.52, 0.02), 0.03, 0.03, 8) })]
        for (i, d) in [P3(0, 1, 0), P3(0, -1, 0), P3(1, 0, 0), P3(-1, 0, 0)].enumerated() {
            let n = ["Músculo de cima", "Músculo de baixo", "Músculo do lado", "Músculo do nariz"][i]
            o.append(Piece(name: n, info: "Um dos seis músculos que giram o olho para todos os lados.", home: d * 1.0 + P3(0, 0, -0.35), out: d * 0.85 + P3(0, 0, -0.5), q: simd_quatf(angle: i == 0 || i == 1 ? 0 : .pi / 2, axis: P3(0, 0, 1)), mesh: make(P3(0.72, 0.16, 0.14), 0.35) { b in var g: [[P3]] = []; for j in 0...14 { let t = Float(j) / 14, z: Float = 0.60 - t * 1.75, w: Float = 0.20 * (0.55 + 0.45 * sin(t * 3)), y: Float = (i % 2 == 0 ? 1 : -1) * (-0.32 * t * t - 0.16 * (t - 0.35) * (t - 0.35)) , up: Float = i >= 2 ? -abs(y) * (i == 2 ? 1 : -1) : y; g.append((0..<10).map { let a = Float($0) / 10 * 2 * .pi; return P3(cos(a) * w, up + sin(a) * 0.05, z) }) }; b.grid(g, closed: true, flip: true) }))
        }
        return Exploded(key: "olho", name: "Olho humano", about: "A luz entra pela córnea, passa pela pupila, é focada pelo cristalino e vira imagem na retina.", k: 0.075, pieces: o)
    }()

    private static let remote: Exploded = {
        func plate(_ z: Float, _ h: P3, _ r: Float, _ c: P3, _ g: Float) -> [SceneVertex] { make(c, g) { b in b.soft(P3(0, 0, 0), h, r, 3) } }
        var keys: [(P3, P3, P3)] = [(P3(-0.30, 1.72, 0), P3(0.10, 0.10, 0.09), P3(0.85, 0.10, 0.08))]
        for r in 0..<4 { for c in 0..<3 { keys.append((P3(Float(c - 1) * 0.28, -0.25 - Float(r) * 0.30, 0), P3(0.10, 0.09, 0.08), P3(0.82, 0.83, 0.86))) } }
        for (x, y) in [(Float(-0.34), Float(0.42)), (0.34, 0.42), (-0.34, 0.12), (0.34, 0.12)] { keys.append((P3(x, y, 0), P3(0.09, 0.12, 0.08), P3(0.55, 0.57, 0.62))) }
        let pad = make(P3(0.30, 0.31, 0.34), 0.1) { b in
            b.soft(P3(0, 0.15, -0.05), P3(0.46, 1.78, 0.02), 0.015, 1)
            for k in keys { b.paint(k.2.x, k.2.y, k.2.z, 0.25); b.soft(k.0, k.1, 0.04, 2) }
            b.paint(0.75, 0.76, 0.8, 0.3); b.pipe(P3(0, 1.10, -0.04), P3(0, 1.10, 0.08), 0.30, 0.29, 32); b.paint(0.20, 0.50, 0.95, 0.4); b.pipe(P3(0, 1.10, 0.0), P3(0, 1.10, 0.10), 0.13, 0.125, 24)
        }
        let board = make(P3(0.03, 0.30, 0.13), 0.5) { b in
            b.soft(P3(0, 0, 0), P3(0.45, 1.80, 0.022), 0.01, 1)
            for i in 0..<16 { b.paint(0.10, 0.52, 0.24, 0.5); let x = -0.36 + Float(i % 4) * 0.24, y = -1.5 + Float(i) * 0.2; b.box(P3(x, y, 0.025), P3(0.010, 0.22, 0.003)); b.box(P3(x + 0.09, y + 0.21, 0.025), P3(0.10, 0.010, 0.003)) }
            for k in keys { b.paint(0.85, 0.65, 0.20, 0.9); b.pipe(P3(k.0.x, k.0.y - 0.15, 0.02), P3(k.0.x, k.0.y - 0.15, 0.03), 0.07, 0.07, 16) }
        }
        func battery(_ x: Float) -> Piece { Piece(name: "Pilha AA", info: "Dá 1,5 volt. As duas juntas dão 3 volts, o bastante para o controle funcionar por meses.", home: P3(x, -0.95, -0.20), out: P3(x * 1.4, -0.1, -1.55), mesh: make(P3(0.08, 0.08, 0.09), 0.8) { b in b.pipe(P3(0, -0.72, 0), P3(0, 0.38, 0), 0.19, 0.19, 28); b.paint(0.85, 0.50, 0.12, 0.9); b.pipe(P3(0, 0.38, 0), P3(0, 0.70, 0), 0.19, 0.19, 28); b.paint(0.8, 0.81, 0.84, 1); b.pipe(P3(0, 0.70, 0), P3(0, 0.77, 0), 0.07, 0.07, 18) }) }
        return Exploded(key: "controle", name: "Controle remoto", about: "Cada botão fecha um contato na placa. O chip transforma isso num código de piscadas de luz invisível, que a TV lê.", k: 0.062, pieces: [
            Piece(name: "Tampa da frente", info: "Casca de plástico com os furos por onde passam os botões.", home: P3(0, 0, 0.12), out: P3(0, 0, 1.75), mesh: make(P3(0.07, 0.07, 0.08), 0.55) { b in
                // moldura com vãos
                for x in [Float(-1), 1] { b.soft(P3(x * 0.50, 0, 0), P3(0.06, 2.05, 0.12), 0.05, 3) }; for (y, h) in [(Float(1.98), Float(0.08)), (1.50, 0.08), (0.72, 0.07), (-1.65, 0.42)] { b.soft(P3(0, y, 0.02), P3(0.52, h, 0.10), 0.04, 2) } }),
            Piece(name: "Botões de borracha", info: "Uma peça só de borracha. Embaixo de cada botão tem uma pastilha preta que conduz eletricidade.", home: P3(0, 0, 0.12), out: P3(0, 0, 1.0), mesh: pad),
            Piece(name: "Placa", info: "Onde ficam as trilhas de cobre. Quando a borracha encosta no contato dourado, o circuito fecha.", home: P3(0, 0, -0.02), out: P3(0, 0, 0.20), mesh: board),
            Piece(name: "Chip", info: "O cérebro: vê qual botão foi apertado e cria o código certo para a TV.", home: P3(0.05, 0.75, -0.07), out: P3(0.55, 0, -0.35), mesh: make(P3(0.05, 0.05, 0.06), 0.5) { b in b.soft(P3(0, 0, 0), P3(0.15, 0.20, 0.035), 0.01, 1); b.paint(0.8, 0.8, 0.84, 1); for s in [Float(-1), 1] { for i in 0..<7 { b.box(P3(s * 0.18, -0.15 + Float(i) * 0.05, 0.02), P3(0.03, 0.010, 0.006)) } } }),
            Piece(name: "Cristal", info: "Vibra sempre no mesmo ritmo e serve de relógio para o chip.", home: P3(-0.25, 0.85, -0.07), out: P3(-0.55, 0.1, -0.35), mesh: make(P3(0.85, 0.86, 0.9), 1) { b in b.soft(P3(0, 0, 0), P3(0.06, 0.11, 0.04), 0.035, 2) }),
            Piece(name: "LED infravermelho", info: "Lâmpada que pisca uns 38 mil vezes por segundo numa luz que o olho não vê. A câmera do celular às vezes consegue ver!", home: P3(0, 1.95, -0.02), out: P3(0, 1.0, 0.2), mesh: make(P3(0.75, 0.80, 1.0), 1) { b in b.lathe([SIMD2(0.10, -0.12), SIMD2(0.10, 0.04), SIMD2(0.085, 0.10), SIMD2(0.05, 0.14), SIMD2(0.001, 0.155)], 24); b.paint(0.8, 0.8, 0.84, 1); for x in [Float(-0.04), 0.04] { b.pipe(P3(x, -0.12, 0), P3(x, -0.30, 0), 0.010, 0.010, 6) } }),
            battery(-0.23), battery(0.23),
            Piece(name: "Casca de trás", info: "Segura as pilhas e a placa no lugar.", home: P3(0, 0, -0.22), out: P3(0, 0, -0.95), mesh: make(P3(0.06, 0.06, 0.07), 0.45) { b in for x in [Float(-1), 1] { b.soft(P3(x * 0.51, 0, 0), P3(0.05, 2.05, 0.20), 0.045, 3) }; b.soft(P3(0, 0.98, -0.16), P3(0.53, 1.06, 0.045), 0.04, 2); b.soft(P3(0, -1.98, 0), P3(0.53, 0.07, 0.20), 0.05, 2); b.soft(P3(0, 2.0, 0), P3(0.53, 0.05, 0.20), 0.045, 2) }),
            Piece(name: "Tampa das pilhas", info: "Encaixa por um dentinho de plástico.", home: P3(0, -1.0, -0.40), out: P3(0, -0.35, -2.15), mesh: make(P3(0.08, 0.08, 0.09), 0.45) { b in b.soft(P3(0, 0, 0), P3(0.47, 0.88, 0.035), 0.03, 2); for i in 0..<5 { b.paint(0.16, 0.16, 0.18, 0.3); b.box(P3(0, 0.60 + Float(i) * 0.04, -0.035), P3(0.16, 0.008, 0.006)) } })])
    }()

    private static let wheel: Exploded = {
        func gear(_ b: inout Build, _ n: Int, _ r: Float, _ t: Float) { b.lathe([SIMD2(0.10, -t), SIMD2(r, -t), SIMD2(r, t), SIMD2(0.10, t), SIMD2(0.10, -t)], n * 6, wob: { (a: Float, _: Float) -> Float in let k: Float = sin(a * Float(n)); return 1 + 0.055 * max(-1, min(1, k * 2.2)) }) }
        let twist: (Float) -> (P3, simd_quatf) = { t in (P3(0, 0, 0), simd_quatf(angle: 0.9 * sin(t * 0.8), axis: P3(0, 0, 1))) }
        func fast(_ d: Float) -> (Float) -> (P3, simd_quatf) { { t in (P3(0, 0, 0), simd_quatf(angle: d * 0.9 * sin(t * 0.8), axis: P3(0, 0, 1))) } }
        return Exploded(key: "volante", name: "Volante de jogo", about: "O sensor conta quanto você girou e manda pro jogo. Os motores empurram de volta pra você sentir a pista: é o force feedback.", k: 0.115, pieces: [
            Piece(name: "Aro", info: "Forrado de couro. É preso no eixo, então tudo que os motores fazem você sente na mão.", home: P3(0, 0, 0.42), out: P3(0, 0, 1.35), mesh: make(P3(0.045, 0.045, 0.05), 0.25) { b in
                var o = Build(); o.paint(0.045, 0.045, 0.05, 0.25); o.lathe((0...14).map { let a = Float($0) / 14 * 2 * .pi; return SIMD2(1.12 + cos(a) * 0.105, sin(a) * 0.115) }, 72); o.paint(0.15, 0.35, 0.85, 0.4); o.lathe((0...8).map { let a = Float($0) / 8 * 2 * .pi; return SIMD2(1.018 + cos(a) * 0.012, sin(a) * 0.012) }, 72); b.add(o, P3(0, 0, 0), toZ) }, run: twist),
            Piece(name: "Raios de alumínio", info: "Três braços de metal que ligam o aro ao centro.", home: P3(0, 0, 0.42), out: P3(0, 0, 0.95), mesh: make(P3(0.72, 0.73, 0.77), 0.95) { b in for a in [Float(0), .pi, -.pi / 2] { var o = Build(); o.paint(0.72, 0.73, 0.77, 0.95); o.soft(P3(0.66, 0, 0), P3(0.40, 0.11, 0.022), 0.015, 1); o.paint(0.05, 0.05, 0.06, 0.4); for x in [Float(0.55), 0.75] { o.pipe(P3(x, 0, 0.015), P3(x, 0, 0.026), 0.045, 0.045, 16) }; b.add(o, P3(0, 0, 0), simd_quatf(angle: a, axis: P3(0, 0, 1))) } }, run: twist),
            Piece(name: "Centro com botões", info: "Placa com os botões. O sinal deles passa por um cabo enrolado que aguenta o giro.", home: P3(0, 0, 0.50), out: P3(0, 0, 1.85), mesh: make(P3(0.07, 0.07, 0.08), 0.5) { b in b.pipe(P3(0, 0, -0.05), P3(0, 0, 0.05), 0.34, 0.33, 40); b.paint(0.16, 0.16, 0.18, 0.7); b.pipe(P3(0, 0, 0.05), P3(0, 0, 0.065), 0.19, 0.18, 32); for i in 0..<4 { let a = Float(i) * .pi / 2; b.paint([0.85, 0.10, 0.15, 0.90][i], [0.12, 0.65, 0.35, 0.70][i], [0.1, 0.2, 0.9, 0.1][i], 0.7); b.pipe(P3(0.20 + cos(a) * 0.065, 0.14 + sin(a) * 0.065, 0.04), P3(0.20 + cos(a) * 0.065, 0.14 + sin(a) * 0.065, 0.075), 0.026, 0.024, 14) } }, run: twist),
            Piece(name: "Borboletas de marcha", info: "Alavancas atrás do volante: uma sobe e a outra desce a marcha.", home: P3(0, 0, 0.30), out: P3(0, 0, 0.55), mesh: make(P3(0.75, 0.76, 0.80), 0.95) { b in for s in [Float(-1), 1] { b.soft(P3(s * 0.60, 0.10, 0), P3(0.24, 0.13, 0.014), 0.012, 1); b.soft(P3(s * 0.40, 0.05, 0), P3(0.10, 0.05, 0.02), 0.015, 1) } }, run: twist),
            Piece(name: "Eixo", info: "Barra de aço que liga o volante à engrenagem grande.", home: P3(0, 0, -0.05), out: P3(0, 0, 0.12), q: toZ, mesh: make(P3(0.62, 0.64, 0.68), 1) { b in b.pipe(P3(0, -0.55, 0), P3(0, 0.45, 0), 0.085, 0.085, 28); b.pipe(P3(0, 0.40, 0), P3(0, 0.47, 0), 0.17, 0.17, 28) }),
            Piece(name: "Engrenagem grande", info: "Gira junto com o volante. Por ser grande, multiplica a força dos motores.", home: P3(0, 0, -0.50), out: P3(0, 0, -0.45), q: toZ, mesh: make(P3(0.80, 0.62, 0.25), 0.9) { b in gear(&b, 44, 0.46, 0.05) }, run: twist),
            Piece(name: "Motor 1", info: "Puxa o volante para um lado, para você sentir curva, buraco e batida.", home: P3(-0.56, -0.05, -0.78), out: P3(-0.75, -0.25, -1.15), q: toZ, mesh: make(P3(0.70, 0.71, 0.74), 0.9) { b in b.pipe(P3(0, -0.30, 0), P3(0, 0.16, 0), 0.20, 0.20, 30); b.paint(0.10, 0.10, 0.11, 0.5); b.pipe(P3(0, -0.36, 0), P3(0, -0.30, 0), 0.17, 0.20, 30); b.paint(0.80, 0.62, 0.25, 0.9); b.pipe(P3(0, 0.16, 0), P3(0, 0.33, 0), 0.095, 0.095, 12) }),
            Piece(name: "Motor 2", info: "Trabalha junto com o outro para dar mais força.", home: P3(0.56, -0.05, -0.78), out: P3(0.75, -0.25, -1.15), q: toZ, mesh: make(P3(0.70, 0.71, 0.74), 0.9) { b in b.pipe(P3(0, -0.30, 0), P3(0, 0.16, 0), 0.20, 0.20, 30); b.paint(0.10, 0.10, 0.11, 0.5); b.pipe(P3(0, -0.36, 0), P3(0, -0.30, 0), 0.17, 0.20, 30); b.paint(0.80, 0.62, 0.25, 0.9); b.pipe(P3(0, 0.16, 0), P3(0, 0.33, 0), 0.095, 0.095, 12) }),
            Piece(name: "Sensor de giro", info: "Disquinho com ímã ou furos que um sensor lê. É assim que o jogo sabe o ângulo exato do volante.", home: P3(0, 0.0, -0.66), out: P3(0, 0.75, -1.1), q: toZ, mesh: make(P3(0.12, 0.45, 0.25), 0.5) { b in b.pipe(P3(0, -0.02, 0), P3(0, 0.02, 0), 0.20, 0.20, 32); b.paint(0.06, 0.06, 0.07, 0.5); b.soft(P3(0.10, 0.04, 0), P3(0.06, 0.03, 0.06), 0.01, 1) }, run: fast(-3)),
            Piece(name: "Placa", info: "Recebe tudo dos sensores, conversa com o jogo pelo cabo USB e manda força para os motores.", home: P3(0, -0.62, -0.72), out: P3(0, -0.75, -1.25), mesh: make(P3(0.03, 0.28, 0.13), 0.5) { b in b.soft(P3(0, 0, 0), P3(0.50, 0.03, 0.24), 0.01, 1); b.paint(0.05, 0.05, 0.06, 0.5); b.soft(P3(0.12, 0.05, 0), P3(0.10, 0.025, 0.10), 0.01, 1); b.soft(P3(-0.22, 0.045, 0.08), P3(0.06, 0.02, 0.05), 0.01, 1); b.paint(0.8, 0.8, 0.84, 1); b.soft(P3(-0.38, 0.05, -0.16), P3(0.07, 0.04, 0.08), 0.01, 1); for i in 0..<5 { b.paint(0.15, 0.2, 0.6, 0.7); b.pipe(P3(0.30 + Float(i % 3) * 0.07, 0.02, -0.10 + Float(i / 3) * 0.12), P3(0.30 + Float(i % 3) * 0.07, 0.13, -0.10 + Float(i / 3) * 0.12), 0.026, 0.026, 12) } }),
            Piece(name: "Caixa", info: "A base que prende na mesa e guarda tudo dentro.", home: P3(0, -0.12, -0.78), out: P3(0, 0, -2.45), mesh: make(P3(0.06, 0.06, 0.07), 0.45) { b in b.soft(P3(0, 0.62, 0), P3(0.92, 0.05, 0.42), 0.045, 2); b.soft(P3(0, -0.66, 0), P3(0.92, 0.05, 0.42), 0.045, 2); for x in [Float(-1), 1] { b.soft(P3(x * 0.88, 0, 0), P3(0.05, 0.66, 0.42), 0.045, 2) }; b.soft(P3(0, 0, -0.38), P3(0.90, 0.64, 0.045), 0.04, 2) })])
    }()

    private static let engine: Exploded = {
        let R: Float = 0.42, L: Float = 1.25, w: Float = 3.4
        func top(_ t: Float) -> (y: Float, tilt: Float) { let a = t * w, x = sin(a) * R, y = cos(a) * R, l = (L * L - x * x).squareRoot(); return (y + l, asin(x / L)) }
        let crank: (Float) -> (P3, simd_quatf) = { t in (P3(0, 0, 0), simd_quatf(angle: -t * w, axis: P3(0, 0, 1))) }
        let base = R + L
        func valve(_ s: Float, _ o: Float) -> (Float) -> (P3, simd_quatf) { { t in let a = (t * w / 2 + o).truncatingRemainder(dividingBy: 2 * .pi); return (P3(0, -0.14 * max(0, sin(a)) * (a < .pi ? 1 : 0), 0), turnY(0)) } }
        let steel = P3(0.68, 0.70, 0.74)
        return Exploded(key: "motor", name: "Motor de carro (um cilindro)", about: "Quatro tempos: puxa ar e gasolina, aperta, explode e solta a fumaça. A explosão empurra o pistão, que gira o virabrequim.", k: 0.066, pieces: [
            Piece(name: "Vela", info: "Solta a faísca que explode a mistura de ar e gasolina, dezenas de vezes por segundo.", home: P3(0, 2.62, 0), out: P3(0, 1.75, 0), mesh: make(P3(0.93, 0.93, 0.92), 0.8) { b in b.pipe(P3(0, 0.12, 0), P3(0, 0.45, 0), 0.075, 0.06, 18); b.paint(0.75, 0.76, 0.8, 1); b.pipe(P3(0, 0.02, 0), P3(0, 0.14, 0), 0.12, 0.12, 6); b.pipe(P3(0, -0.28, 0), P3(0, 0.02, 0), 0.065, 0.065, 16); b.pipe(P3(0, 0.45, 0), P3(0, 0.55, 0), 0.035, 0.035, 12); b.paint(0.8, 0.8, 0.85, 1); b.pipe(P3(0, -0.36, 0), P3(0, -0.28, 0), 0.015, 0.015, 8) }),
            Piece(name: "Válvula de admissão", info: "Abre para o ar com gasolina entrar.", home: P3(-0.30, 2.42, 0), out: P3(-0.55, 1.15, 0), mesh: make(P3(0.45, 0.60, 0.80), 1) { b in b.lathe([SIMD2(0.001, -0.32), SIMD2(0.19, -0.32), SIMD2(0.19, -0.29), SIMD2(0.05, -0.20), SIMD2(0.028, -0.10), SIMD2(0.028, 0.55), SIMD2(0.001, 0.55)], 24); for i in 0..<9 { b.paint(0.75, 0.76, 0.8, 1); let y = 0.18 + Float(i) * 0.035; b.lathe((0...6).map { let a = Float($0) / 6 * 2 * .pi; return SIMD2(0.085 + cos(a) * 0.012, y + sin(a) * 0.012) }, 20) } }, run: valve(-1, 0)),
            Piece(name: "Válvula de escape", info: "Abre para a fumaça queimada sair pelo escapamento.", home: P3(0.30, 2.42, 0), out: P3(0.55, 1.15, 0), mesh: make(P3(0.70, 0.35, 0.25), 1) { b in b.lathe([SIMD2(0.001, -0.32), SIMD2(0.19, -0.32), SIMD2(0.19, -0.29), SIMD2(0.05, -0.20), SIMD2(0.028, -0.10), SIMD2(0.028, 0.55), SIMD2(0.001, 0.55)], 24); for i in 0..<9 { b.paint(0.75, 0.76, 0.8, 1); let y = 0.18 + Float(i) * 0.035; b.lathe((0...6).map { let a = Float($0) / 6 * 2 * .pi; return SIMD2(0.085 + cos(a) * 0.012, y + sin(a) * 0.012) }, 20) } }, run: valve(1, .pi * 1.5)),
            Piece(name: "Cabeçote", info: "Tampa do cilindro. Segura as válvulas e a vela.", home: P3(0, 2.36, 0), out: P3(0, 0.62, -0.75), mesh: make(P3(0.55, 0.57, 0.60), 0.6) { b in for z in [Float(-1), 1] { b.soft(P3(0, 0, z * 0.42), P3(0.74, 0.20, 0.13), 0.04, 2) }; for x in [Float(-1), 1] { b.soft(P3(x * 0.62, 0, 0), P3(0.12, 0.20, 0.5), 0.04, 2) } }),
            Piece(name: "Cilindro", info: "O tubo onde o pistão sobe e desce. As aletas de fora jogam o calor fora.", home: P3(0, 1.45, 0), out: P3(0, 0, -1.35), mesh: make(P3(0.75, 0.88, 0.95), 0.9, glass: true) { b in b.lathe([SIMD2(0.58, -0.70), SIMD2(0.58, 0.70), SIMD2(0.50, 0.70), SIMD2(0.50, -0.70), SIMD2(0.58, -0.70)], 44); for i in 0..<8 { let y = -0.6 + Float(i) * 0.17; b.lathe([SIMD2(0.58, y - 0.015), SIMD2(0.72, y - 0.012), SIMD2(0.72, y + 0.012), SIMD2(0.58, y + 0.015)], 44) } }, glass: true),
            Piece(name: "Pistão", info: "Leva o empurrão da explosão. Num carro comum ele sobe e desce umas 50 vezes por segundo acelerando.", home: P3(0, base, 0), out: P3(0, 0.38, 0.45), mesh: make(P3(0.78, 0.79, 0.82), 0.95) { b in b.lathe([SIMD2(0.40, -0.26), SIMD2(0.485, -0.26), SIMD2(0.485, 0.10), SIMD2(0.47, 0.10), SIMD2(0.47, 0.12), SIMD2(0.485, 0.12), SIMD2(0.485, 0.16), SIMD2(0.47, 0.16), SIMD2(0.47, 0.18), SIMD2(0.485, 0.18), SIMD2(0.485, 0.25), SIMD2(0.001, 0.25)], 44); b.paint(0.15, 0.15, 0.17, 0.5); b.lathe([SIMD2(0.474, 0.10), SIMD2(0.474, 0.12)], 44); b.lathe([SIMD2(0.474, 0.16), SIMD2(0.474, 0.18)], 44); b.paint(0.6, 0.62, 0.66, 1); b.pipe(P3(0, -0.08, -0.40), P3(0, -0.08, 0.40), 0.085, 0.085, 20) }, run: { t in (P3(0, top(t).y - base, 0), turnY(0)) }),
            Piece(name: "Biela", info: "Braço que liga o pistão ao virabrequim e transforma sobe e desce em giro.", home: P3(0, base - L / 2, 0), out: P3(0, -0.05, 0.95), mesh: make(steel, 0.8) { b in b.soft(P3(0, 0, 0), P3(0.075, L / 2 - 0.10, 0.045), 0.03, 2); for (y, r) in [(L / 2 - 0.08, Float(0.14)), (-L / 2, 0.20)] { var o = Build(); o.paint(steel.x, steel.y, steel.z, 0.8); o.lathe([SIMD2(r, -0.075), SIMD2(r, 0.075), SIMD2(r * 0.6, 0.075), SIMD2(r * 0.6, -0.075), SIMD2(r, -0.075)], 28); b.add(o, P3(0, y, 0), toZ) } }, run: { t in let q = top(t), r = simd_quatf(angle: q.tilt, axis: P3(0, 0, 1)); return (P3(0, q.y, 0) + r.act(P3(0, -L / 2, 0)) - P3(0, base - L / 2, 0), r) }),
            Piece(name: "Virabrequim", info: "Eixo torto que recebe a força da biela e gira. É ele que move as rodas.", home: P3(0, 0, 0), out: P3(0, -0.60, 0.35), mesh: make(P3(0.50, 0.52, 0.56), 0.9) { b in for z in [Float(-1), 1] { b.pipe(P3(0, 0, z * 0.15), P3(0, 0, z * 0.80), 0.13, 0.13, 24); b.soft(P3(0, 0.10, z * 0.16), P3(0.17, 0.46, 0.06), 0.05, 2); b.soft(P3(0, -0.38, z * 0.16), P3(0.38, 0.20, 0.06), 0.05, 2) }; b.pipe(P3(0, R, -0.16), P3(0, R, 0.16), 0.115, 0.115, 24) }, run: crank),
            Piece(name: "Volante do motor", info: "Disco pesado que guarda o embalo e deixa o giro liso entre uma explosão e outra.", home: P3(0, 0, -0.90), out: P3(0, -0.60, -1.15), mesh: make(P3(0.35, 0.36, 0.40), 0.8) { b in b.pipe(P3(0, 0, -0.08), P3(0, 0, 0.08), 0.72, 0.72, 60); b.paint(0.12, 0.12, 0.13, 0.5); for i in 0..<6 { let a = Float(i) / 6 * 2 * .pi; b.pipe(P3(cos(a) * 0.45, sin(a) * 0.45, 0.07), P3(cos(a) * 0.45, sin(a) * 0.45, 0.09), 0.09, 0.09, 16) } }, run: crank),
            Piece(name: "Cárter", info: "Bacia de óleo. O óleo sobe, molha as peças e não deixa elas gastarem.", home: P3(0, -0.52, 0), out: P3(0, -1.55, 0), mesh: make(P3(0.12, 0.13, 0.15), 0.5) { b in b.soft(P3(0, -0.38, 0), P3(0.80, 0.05, 0.70), 0.04, 2); for x in [Float(-1), 1] { b.soft(P3(x * 0.78, -0.05, 0), P3(0.045, 0.36, 0.70), 0.04, 2); b.soft(P3(0, -0.05, x * 0.67), P3(0.80, 0.36, 0.045), 0.04, 2) }; b.paint(0.75, 0.48, 0.08, 1); b.box(P3(0, -0.25, 0), P3(0.74, 0.02, 0.64)) })])
    }()

    private static let earth: Exploded = {
        func half(_ R: Float, _ r: Float, _ s: Float, _ c: P3, _ mat: Float, _ g: Float) -> [SceneVertex] {
            var b = Build(); b.paint(c.x, c.y, c.z, g, mat: mat); let N = 26, M = 26
            func dome(_ q: Float, _ flip: Bool) { var gd: [[P3]] = []; for i in 0...N { let t = -Float.pi / 2 + Float(i) / Float(N) * .pi; gd.append((0...M).map { let a = Float($0) / Float(M) * .pi - .pi / 2; return P3(cos(a) * cos(t) * s, sin(t), -sin(a) * cos(t)) * q }) }; b.grid(gd, closed: false, flip: flip) }
            dome(R, s < 0); b.mat = 0; b.color = c * 0.75; if r > 0 { dome(r, s > 0) }
            // a parte cortada
            b.color = c; var cut: [[P3]] = []; for q in [max(0.001, r), (R + r) / 2, R] { cut.append((0..<52).map { let a = Float($0) / 52 * 2 * .pi; return P3(0, sin(a) * q, cos(a) * q) }) }; b.grid(cut, closed: true, flip: s < 0)
            return b.v
        }
        let L: [(String, String, Float, Float, P3)] = [("Crosta", "Casca de pedra onde a gente vive. Tem de 5 a 70 km: fina como a casca de uma maçã.", 1.0, 0.95, P3(0.42, 0.30, 0.20)), ("Manto", "Pedra quente que se mexe bem devagar e empurra os continentes. Tem quase 2.900 km.", 0.945, 0.56, P3(0.80, 0.22, 0.06)), ("Núcleo externo", "Ferro derretido girando. Cria o campo magnético que protege a Terra do Sol.", 0.555, 0.21, P3(1.0, 0.55, 0.08))]
        var o: [Piece] = []
        for (i, l) in L.enumerated() { for s in [Float(1), -1] { o.append(Piece(name: l.0, info: l.1, home: P3(0, 0, 0), out: P3(s * (2.7 - Float(i) * 0.75), 0, 0), mesh: half(l.2, l.3, s, l.4, i == 0 ? 21 : 0, i == 2 ? 0.7 : 0.15))) } }
        o.append(Piece(name: "Núcleo interno", info: "Bola sólida de ferro, com mais de 5.000 °C: quase tão quente quanto a superfície do Sol.", home: P3(0, 0, 0), out: P3(0, 0.001, 0), mesh: make(P3(1, 0.90, 0.55), 0.9) { b in b.ball(P3(0, 0, 0), P3(0.205, 0.205, 0.205), 30) }))
        return Exploded(key: "terra", name: "Planeta Terra", about: "Por dentro a Terra é feita de camadas, da casca fria até uma bola de ferro muito quente.", k: 0.105, pieces: o)
    }()
}
