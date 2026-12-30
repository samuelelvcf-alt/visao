import Foundation
import simd

/// O que a pessoa pediu, já decidido: corpo, detalhes, cores e jeito de se comportar.
struct Invention: Codable, Equatable {
    var name = "Coisa", body = "bola", features: [String] = [], extras: [Extra] = []
    /// Cor principal, segunda e de detalhe, em RRGGBB.
    var colors = ["E8506A", "FFFFFF", "2B2B38"], stuff = "liso"
    /// Altura em centímetros.
    var size: Float = 35
    var place = "ar", motion = "respira", effect = "nada", shows = "nada", text = "", count = 1, timer: Float = 0
    var rules: [Rule] = []
    struct Extra: Codable, Equatable { var shape = "bola", at = "cima", scale: Float = 0.3, color = "FFFFFF" }
    struct Rule: Codable, Equatable { var when = "toca", every: Float = 0, act = "pula", text = "" }

    static let bodies = ["bicho", "monstro", "passaro", "peixe", "cobra", "gosma", "aranha", "polvo", "robo", "fantasma", "dinossauro", "carro", "aviao", "foguete", "barco", "disco voador", "arvore", "flor", "cacto", "cogumelo", "casa", "castelo", "relogio", "abajur", "bola", "caixa", "planeta", "estrela", "lua", "sol", "nuvem", "coracao", "espada", "coroa", "guarda-chuva", "bolo", "sorvete", "xicara", "livro", "cadeira", "guitarra", "presente", "televisao", "geladeira", "diamante", "ovo", "chapeu", "sapato", "vulcao", "fogueira", "hamburguer", "pizza"]
    static let details = ["olhos", "um olho", "tres olhos", "boca", "boca brava", "orelhas de gato", "orelhas de coelho", "chifres", "um chifre", "antenas", "asas", "asas de morcego", "bracos", "pernas", "rabo", "espinhos", "tromba", "bico", "dentes", "juba", "rodas", "helice", "coroa", "cartola", "oculos", "capa", "bigode", "gravata"]
    static let stuffs = ["liso", "brilhante", "metal", "ouro", "vidro", "luz", "pelo", "pedra", "gelatina", "madeira"]
    static let places = ["ar", "chao", "mesa", "mao", "cabeca"]
    static let motions = ["parado", "respira", "gira", "pula", "anda", "segue", "foge", "orbita", "voa", "danca", "treme", "derrete"]
    static let effects = ["nada", "fogo", "fumaca", "faiscas", "bolhas", "coracoes", "neve", "chuva", "arco-iris"]
    static let displays = ["nada", "hora", "contagem", "texto"]
    static let triggers = ["toca", "perto", "longe", "olha", "nao olha", "sempre", "fim da contagem"]
    static let acts = ["fala", "grita", "pula", "cresce", "encolhe", "explode", "multiplica", "some", "muda de cor", "derrete", "gira", "danca", "foge", "fogo", "coracoes", "chuva", "brilha"]
    static func rgb(_ s: String) -> P3 { let v = UInt32(s.trimmingCharacters(in: CharacterSet(charactersIn: "# ")), radix: 16) ?? 0xCCCCCC; return P3(Float((v >> 16) & 255), Float((v >> 8) & 255), Float(v & 255)) / 255 }
    /// Conserta o que vier fora do combinado.
    func tidy() -> Invention {
        var i = self
        func ok(_ s: String, _ l: [String], _ d: String) -> String { l.contains(s) ? s : d }
        i.body = ok(body, Self.bodies, "bola"); i.stuff = ok(stuff, Self.stuffs, "liso"); i.place = ok(place, Self.places, "ar"); i.motion = ok(motion, Self.motions, "respira"); i.effect = ok(effect, Self.effects, "nada"); i.shows = ok(shows, Self.displays, "nada")
        var seen = Set<String>(); i.features = Array(features.filter { Self.details.contains($0) && seen.insert($0).inserted }.prefix(8))
        i.colors = (0..<3).map { k in k < colors.count && UInt32(colors[k].replacingOccurrences(of: "#", with: ""), radix: 16) != nil ? colors[k].replacingOccurrences(of: "#", with: "") : ["E8506A", "FFFFFF", "2B2B38"][k] }
        i.size = size.isFinite ? max(6, min(260, size)) : 35; i.count = max(1, min(12, count)); i.timer = timer.isFinite ? max(0, min(36000, timer)) : 0
        i.rules = Array(rules.filter { Self.triggers.contains($0.when) && Self.acts.contains($0.act) }.prefix(5)); i.extras = Array(extras.prefix(6)); i.name = String(name.prefix(40)); i.text = String(text.prefix(60))
        if i.name.isEmpty { i.name = i.body.prefix(1).uppercased() + i.body.dropFirst() }
        return i
    }
    /// Só isto muda a forma; o resto não precisa moldar de novo.
    var shapeKey: String { ([body, stuff] + features + colors + extras.map { "\($0.shape)\($0.at)\($0.scale)\($0.color)" }).joined(separator: "|") }
}

/// Uma forma simples. Várias juntas, com emenda macia, viram o corpo.
struct Prim {
    enum Kind { case ball, box, rod, cone, ring, pill, heart, star }
    var k = Kind.ball, c = P3(0, 0, 0), r = P3(0.1, 0.1, 0.1), q = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), col = P3(1, 1, 1)
    /// Maciez da emenda; material próprio; tira em vez de pôr.
    var soft: Float = 0.03, stuff: Float = -1, cut = false
    func dist(_ w: P3) -> Float {
        let p = q.inverse.act(w - c)
        switch k {
        case .ball: let a = simd_length(p / r), b = simd_length(p / (r * r)); return b < 1e-5 ? -min(r.x, min(r.y, r.z)) : a * (a - 1) / b
        case .box: let e = min(r.x, min(r.y, r.z)) * 0.35, d = simd_abs(p) - r + P3(repeating: e); return simd_length(simd_max(d, P3(0, 0, 0))) + min(0, max(d.x, max(d.y, d.z))) - e
        case .rod: let e = min(r.x, r.y) * 0.22, l = simd_length(SIMD2(p.x, p.z * r.x / r.z)), d = SIMD2(l - r.x + e, abs(p.y) - r.y + e); return simd_length(SIMD2(max(d.x, 0), max(d.y, 0))) + min(0, max(d.x, d.y)) - e
        case .cone: // base em -y, ponta em +y; r.z = raio da ponta
            let l = simd_length(SIMD2(p.x, p.z)), h = r.y, a = r.x, b = min(r.z, r.x), k1 = SIMD2(b, h), k2 = SIMD2(b - a, 2 * h), s = SIMD2(l, p.y)
            let ca = SIMD2(s.x - min(s.x, s.y < 0 ? a : b), abs(s.y) - h), t = max(0, min(1, simd_dot(k1 - s, k2) / simd_dot(k2, k2))), cb = s - k1 + k2 * t
            return (cb.x < 0 && ca.y < 0 ? -1 : 1) * sqrt(min(simd_dot(ca, ca), simd_dot(cb, cb))) - 0.006
        case .ring: return simd_length(SIMD2(simd_length(SIMD2(p.x, p.y)) - r.x, p.z)) - r.y
        case .pill: let y = max(-r.y, min(r.y, p.y)); return simd_length(P3(p.x, p.y - y, p.z)) - r.x * (r.z > 0 ? 1 + (r.z / r.x - 1) * (y / max(r.y, 1e-4) * 0.5 + 0.5) : 1)
        case .heart:
            let x = abs(p.x) / r.x, y = p.y / r.y + 0.05, z = p.z / r.z, u = SIMD2(x, y * 1.05 - 0.78 * sqrt(max(x, 0.0001)) * 0.8), l = sqrt(u.x * u.x + u.y * u.y + z * z); return (l - 0.92) * min(r.x, min(r.y, r.z)) * 0.8
        case .star:
            let a = atan2(p.x, p.y), n: Float = 5, s = 2 * Float.pi / n, b = abs(a - s * (a / s).rounded()), l = simd_length(SIMD2(p.x, p.y)), v = SIMD2(l * sin(b), l * cos(b)), o = r.x, i = r.x * 0.48, tip = SIMD2<Float>(0, o), dent = SIMD2(i * sin(s / 2), i * cos(s / 2)), e = dent - tip, nrm = simd_normalize(SIMD2(-e.y, e.x)), edge = simd_dot(v - tip, nrm) * (nrm.x >= 0 ? 1 : -1)
            let t = r.z * (1 - 0.72 * min(1, l / o)); return max(edge, abs(p.z) - t) * 0.8 - 0.01
        }
    }
}

/// Parte que mexe sozinha: gira em volta de um ponto.
struct Limb {
    enum Kind { case leg(Float), arm(Float), wing(Float), tail, wheel, rotor, mouth }
    var kind: Kind, pivot: P3, prims: [Prim]
}

/// Corpo pronto: frente em +z, pés em y = 0, altura perto de 1.
struct Mold {
    var prims: [Prim] = [], limbs: [Limb] = [], eyes: [(p: P3, r: Float)] = []
    /// Onde os detalhes encaixam.
    var top = P3(0, 1, 0), topR: Float = 0.2, face = SIMD2<Float>(0, 0.6), faceR: Float = 0.2, side = P3(0.3, 0.5, 0), back = P3(0, 0.4, -0.3), hip = P3(0.15, 0.1, 0), dial: (p: P3, r: Float)?
    /// Onde a hora ou o texto aparece, e se tem fogo próprio.
    var fire: P3?, stuff: Float = 0
    var a = P3(1, 1, 1), b = P3(1, 1, 1), d = P3(0.1, 0.1, 0.1)

    mutating func add(_ k: Prim.Kind, _ c: P3, _ r: P3, _ col: P3, soft: Float = 0.03, tilt: P3 = P3(0, 0, 0), stuff: Float = -1, cut: Bool = false) { prims.append(Self.make(k, c, r, col, soft: soft, tilt: tilt, stuff: stuff, cut: cut)) }
    static func make(_ k: Prim.Kind, _ c: P3, _ r: P3, _ col: P3, soft: Float = 0.03, tilt t: P3 = P3(0, 0, 0), stuff: Float = -1, cut: Bool = false) -> Prim {
        Prim(k: k, c: c, r: r, q: simd_quatf(angle: t.y, axis: P3(0, 1, 0)) * simd_quatf(angle: t.x, axis: P3(1, 0, 0)) * simd_quatf(angle: t.z, axis: P3(0, 0, 1)), col: col, soft: soft, stuff: stuff, cut: cut)
    }
    /// Cilindro com pontas redondas de um ponto a outro.
    static func bone(_ p: P3, _ q: P3, _ r: Float, _ r2: Float, _ col: P3, soft: Float = 0.03, stuff: Float = -1) -> Prim {
        let d = q - p, l = max(simd_length(d), 1e-4), y = d / l, x = simd_normalize(simd_cross(y, abs(y.z) > 0.9 ? P3(1, 0, 0) : P3(0, 0, 1))), z = simd_cross(x, y)
        return Prim(k: .pill, c: (p + q) / 2, r: P3(r, l / 2, r2), q: simd_quatf(simd_float3x3(x, y, z)), col: col, soft: soft, stuff: stuff)
    }
    static func field(_ l: [Prim], _ p: P3) -> Float { var d: Float = 9; for q in l where !q.cut { let e = q.dist(p), k = q.soft, h = max(k - abs(d - e), 0) / k; d = min(d, e) - h * h * k * 0.25 }; for q in l where q.cut { d = max(d, -q.dist(p)) }; return d }
    /// Onde a frente do corpo está, nesse ponto.
    func front(_ x: Float, _ y: Float) -> P3 { var p = P3(x, y, 1.6); for _ in 0..<60 { let d = Self.field(prims, p); if d < 0.002 { break }; p.z -= d * 0.9; if p.z < -1 { p.z = 0; break } }; return p }
    func lid(_ x: Float, _ z: Float) -> P3 { var p = P3(x, 2.2, z); for _ in 0..<60 { let d = Self.field(prims, p); if d < 0.002 { break }; p.y -= d * 0.9; if p.y < 0 { return P3(x, top.y, z) } }; return p }

    static func stuffCode(_ s: String) -> Float { Float(Invention.stuffs.firstIndex(of: s) ?? 0) }

    static func build(_ v: Invention) -> Mold {
        var m = Mold(); m.a = Invention.rgb(v.colors[0]); m.b = Invention.rgb(v.colors[1]); m.d = Invention.rgb(v.colors[2]); m.stuff = stuffCode(v.stuff)
        m.shape(v.body); for e in v.extras { m.extra(e) }; for f in v.features { m.detail(f) }
        if ["metal", "ouro", "vidro", "gelatina"].contains(v.stuff) { for i in m.prims.indices where m.prims[i].stuff != 5 { m.prims[i].stuff = -1 }; for i in m.limbs.indices { if case .mouth = m.limbs[i].kind, v.body != "barco", v.body != "hamburguer" { continue }; for j in m.limbs[i].prims.indices { m.limbs[i].prims[j].stuff = -1 } } }
        return m
    }
    private mutating func leg(_ p: P3, _ foot: P3, _ r: Float, _ ph: Float, shoe: P3? = nil) { limbs.append(Limb(kind: .leg(ph), pivot: p, prims: [Self.bone(p, foot + P3(0, r * 0.9, 0), r, r * 0.92, a, soft: 0.04), Self.make(.ball, foot + P3(0, r * 0.75, r * 0.45), P3(r * 1.12, r * 0.78, r * 1.5), shoe ?? a, soft: 0.03)])) }

    private mutating func shape(_ n: String) {
        let w = P3(0.97, 0.96, 0.93), k = P3(0.10, 0.10, 0.13), green = P3(0.24, 0.62, 0.24), wood = P3(0.50, 0.31, 0.17)
        switch n {
        case "bicho":
            add(.ball, P3(0, 0.40, -0.08), P3(0.22, 0.21, 0.32), a, soft: 0.10); add(.ball, P3(0, 0.36, 0.02), P3(0.17, 0.16, 0.22), b, soft: 0.10)
            add(.ball, P3(0, 0.70, 0.20), P3(0.26, 0.24, 0.23), a, soft: 0.12); add(.ball, P3(0, 0.63, 0.38), P3(0.13, 0.095, 0.10), b, soft: 0.07); add(.ball, P3(0, 0.675, 0.475), P3(0.045, 0.032, 0.03), k, soft: 0.01, stuff: 1)
            for (i, q) in [P3(0.13, 0.30, 0.10), P3(-0.13, 0.30, 0.10), P3(0.13, 0.30, -0.26), P3(-0.13, 0.30, -0.26)].enumerated() { leg(q, P3(q.x * 1.08, 0, q.z), 0.078, i == 0 || i == 3 ? 0 : .pi, shoe: b) }
            top = P3(0, 0.94, 0.20); topR = 0.20; face = SIMD2(0, 0.74); faceR = 0.20; side = P3(0.20, 0.50, -0.10); back = P3(0, 0.46, -0.38); hip = P3(0.13, 0.30, 0)
        case "monstro":
            add(.ball, P3(0, 0.40, 0), P3(0.27, 0.28, 0.23), a, soft: 0.10); add(.ball, P3(0, 0.36, 0.09), P3(0.19, 0.20, 0.16), b, soft: 0.05); add(.ball, P3(0, 0.74, 0.02), P3(0.29, 0.25, 0.25), a, soft: 0.13)
            leg(P3(0.13, 0.20, 0), P3(0.14, 0, 0.02), 0.085, 0); leg(P3(-0.13, 0.20, 0), P3(-0.14, 0, 0.02), 0.085, .pi)
            arms(P3(0.24, 0.52, 0.02), 0.062)
            top = P3(0, 0.98, 0.02); topR = 0.22; face = SIMD2(0, 0.76); faceR = 0.23; side = P3(0.26, 0.55, -0.06); back = P3(0, 0.40, -0.23); hip = P3(0.13, 0.2, 0)
        case "dinossauro":
            add(.ball, P3(0, 0.40, -0.10), P3(0.22, 0.24, 0.28), a, soft: 0.12); add(.ball, P3(0, 0.37, 0.0), P3(0.16, 0.19, 0.20), b, soft: 0.06); prims.append(Self.bone(P3(0, 0.52, 0.02), P3(0, 0.76, 0.14), 0.13, 0.12, a, soft: 0.12))
            add(.ball, P3(0, 0.84, 0.20), P3(0.18, 0.15, 0.20), a, soft: 0.10); add(.ball, P3(0, 0.79, 0.38), P3(0.13, 0.095, 0.15), a, soft: 0.08)
            prims += [Self.bone(P3(0, 0.36, -0.30), P3(0, 0.22, -0.60), 0.13, 0.07, a, soft: 0.10), Self.bone(P3(0, 0.22, -0.60), P3(0, 0.24, -0.84), 0.07, 0.02, a, soft: 0.05)]
            leg(P3(0.14, 0.28, -0.08), P3(0.15, 0, -0.04), 0.095, 0); leg(P3(-0.14, 0.28, -0.08), P3(-0.15, 0, -0.04), 0.095, .pi); arms(P3(0.16, 0.52, 0.10), 0.038, 0.14)
            for i in 0..<6 { let t = Float(i) / 5; add(.cone, P3(0, 0.96 - t * 0.62, 0.06 - 0.12 * t - t * t * 0.44), P3(0.055 - 0.02 * t, 0.065 - 0.02 * t, 0.004), b, soft: 0.01, tilt: P3(-0.5 - t * 0.7, 0, 0)) }
            top = P3(0, 0.98, 0.20); topR = 0.13; face = SIMD2(0, 0.88); faceR = 0.15; side = P3(0.18, 0.55, -0.08); back = P3(0, 0.45, -0.30)
        case "passaro":
            add(.ball, P3(0, 0.44, -0.02), P3(0.24, 0.28, 0.27), a, soft: 0.10); add(.ball, P3(0, 0.38, 0.09), P3(0.18, 0.21, 0.19), b, soft: 0.05); add(.ball, P3(0, 0.76, 0.06), P3(0.21, 0.20, 0.20), a, soft: 0.11)
            add(.cone, P3(0, 0.73, 0.30), P3(0.068, 0.085, 0.006), P3(1, 0.62, 0.10), soft: 0.01, tilt: P3(1.65, 0, 0), stuff: 1)
            for x: Float in [-0.07, 0, 0.07] { add(.ball, P3(x, 0.36, -0.36), P3(0.05, 0.03, 0.17), a * 0.8, soft: 0.03, tilt: P3(0.45, x * 3, 0)) }
            limbs += [1, -1].map { s in let s = Float(s); return Limb(kind: .leg(s > 0 ? 0 : .pi), pivot: P3(0.09 * s, 0.2, 0), prims: [Self.bone(P3(0.09 * s, 0.2, 0), P3(0.09 * s, 0.03, 0), 0.02, 0.02, P3(1, 0.62, 0.1)), Self.make(.ball, P3(0.09 * s, 0.02, 0.05), P3(0.055, 0.022, 0.085), P3(1, 0.62, 0.1))]) }
            top = P3(0, 0.95, 0.06); topR = 0.15; face = SIMD2(0, 0.81); faceR = 0.17; side = P3(0.22, 0.52, -0.02); back = P3(0, 0.4, -0.3); if !limbs.isEmpty { wings(false) }
        case "peixe":
            add(.ball, P3(0, 0.5, 0.05), P3(0.20, 0.33, 0.44), a, soft: 0.05); add(.ball, P3(0, 0.38, 0.08), P3(0.165, 0.22, 0.36), b, soft: 0.05)
            limbs.append(Limb(kind: .tail, pivot: P3(0, 0.5, -0.34), prims: [Self.make(.ball, P3(0, 0.66, -0.54), P3(0.03, 0.20, 0.12), b, soft: 0.08, tilt: P3(-0.7, 0, 0)), Self.make(.ball, P3(0, 0.34, -0.54), P3(0.03, 0.20, 0.12), b, soft: 0.08, tilt: P3(0.7, 0, 0)), Self.make(.ball, P3(0, 0.5, -0.40), P3(0.05, 0.07, 0.13), a, soft: 0.05)]))
            add(.ball, P3(0, 0.86, -0.02), P3(0.03, 0.15, 0.20), b, soft: 0.04, tilt: P3(-0.45, 0, 0))
            for s: Float in [1, -1] { limbs.append(Limb(kind: .wing(s), pivot: P3(0.17 * s, 0.44, 0.10), prims: [Self.make(.ball, P3(0.29 * s, 0.38, 0.02), P3(0.15, 0.022, 0.09), b, tilt: P3(0, 0.4 * s, -0.4 * s))])) }
            top = P3(0, 0.84, 0.12); topR = 0.12; face = SIMD2(0, 0.58); faceR = 0.17; side = P3(0.18, 0.5, 0); back = P3(0, 0.5, -0.4)
        case "cobra":
            let c = (0...13).map { i -> P3 in let t = Float(i) / 13, g = t * 4 * .pi, r = 0.30 - 0.13 * t; return t < 0.72 ? P3(cos(g) * r, 0.075 + 0.13 * t * 1.6, sin(g) * r) : P3(0.02, 0.24 + (t - 0.72) * 1.75, 0.10 + sin((t - 0.72) * 9) * 0.06) }
            for i in 1..<c.count { let f = Float(i) / 13; prims.append(Self.bone(c[i - 1], c[i], 0.03 + 0.055 * min(1, f * 3), 0.03 + 0.055 * min(1, f * 3), i % 2 == 0 ? a : b, soft: 0.03)) }
            add(.ball, P3(0.02, 0.80, 0.20), P3(0.15, 0.12, 0.19), a, soft: 0.07); add(.box, P3(0.02, 0.745, 0.42), P3(0.012, 0.005, 0.07), P3(0.9, 0.1, 0.2), soft: 0.004)
            top = P3(0.02, 0.91, 0.17); topR = 0.10; face = SIMD2(0.02, 0.84); faceR = 0.13; side = P3(0.12, 0.6, 0.08); back = P3(0, 0.5, 0)
        case "gosma":
            add(.ball, P3(0, 0.34, 0), P3(0.38, 0.36, 0.36), a, soft: 0.16); add(.ball, P3(0, 0.10, 0), P3(0.50, 0.11, 0.48), a, soft: 0.22); for i in 0..<5 { let g = Float(i) * 1.32 + 0.4; add(.ball, P3(cos(g) * 0.42, 0.07, sin(g) * 0.40), P3(0.12, 0.08, 0.12), a, soft: 0.10) }
            add(.ball, P3(0.10, 0.70, 0), P3(0.10, 0.09, 0.10), a, soft: 0.20); if stuff == 0 { stuff = 8 }
            top = P3(0, 0.72, 0); topR = 0.16; face = SIMD2(0, 0.44); faceR = 0.26; side = P3(0.36, 0.35, 0); back = P3(0, 0.3, -0.36)
        case "aranha":
            add(.ball, P3(0, 0.46, -0.20), P3(0.28, 0.26, 0.31), a, soft: 0.06); add(.ball, P3(0, 0.42, 0.17), P3(0.20, 0.18, 0.18), a, soft: 0.08); add(.ball, P3(0, 0.60, -0.26), P3(0.12, 0.13, 0.15), b, soft: 0.02)
            for s: Float in [1, -1] { for i in 0..<4 { let g = Float(i) * 0.52 - 0.78, o = P3(0.13 * s, 0.42, 0.10 - Float(i) * 0.04), kn = P3((0.34 + 0.04 * cos(g)) * s, 0.66, 0.10 - sin(g) * 0.34), ft = P3(0.60 * s * cos(g * 0.8), 0.015, 0.10 - sin(g) * 0.62); limbs.append(Limb(kind: .leg(Float(i) * .pi + (s > 0 ? 0 : 1.6)), pivot: o, prims: [Self.bone(o, kn, 0.035, 0.03, a), Self.bone(kn, ft, 0.03, 0.013, b)])) } }
            top = P3(0, 0.60, 0.17); topR = 0.13; face = SIMD2(0, 0.46); faceR = 0.16; side = P3(0.2, 0.5, 0); back = P3(0, 0.4, -0.5)
        case "polvo":
            add(.ball, P3(0, 0.66, 0), P3(0.31, 0.33, 0.30), a, soft: 0.10); add(.ball, P3(0, 0.36, 0.0), P3(0.23, 0.15, 0.23), a, soft: 0.15)
            for i in 0..<8 { let g = Float(i) / 8 * 2 * .pi + 0.39, u = P3(cos(g), 0, sin(g)), o = u * 0.15 + P3(0, 0.34, 0), m1 = u * 0.31 + P3(0, 0.15, 0), m2 = u * 0.45 + P3(0, 0.045, 0), m3 = u * 0.56 + P3(-u.z * 0.07, 0.10, u.x * 0.07); limbs.append(Limb(kind: .leg(Float(i) * 0.8), pivot: o, prims: [Self.bone(o, m1, 0.085, 0.065, a, soft: 0.05), Self.bone(m1, m2, 0.065, 0.045, a, soft: 0.05), Self.bone(m2, m3, 0.045, 0.02, b, soft: 0.05)])) }
            top = P3(0, 0.98, 0); topR = 0.22; face = SIMD2(0, 0.60); faceR = 0.23; side = P3(0.3, 0.6, 0); back = P3(0, 0.6, -0.3)
        case "robo":
            add(.box, P3(0, 0.40, 0), P3(0.20, 0.18, 0.15), a, soft: 0.01); add(.box, P3(0, 0.41, 0.14), P3(0.12, 0.09, 0.025), b, soft: 0.004); for i in 0..<3 { add(.ball, P3(-0.06 + Float(i) * 0.06, 0.41, 0.168), P3(0.02, 0.02, 0.012), [P3(1, 0.2, 0.2), P3(1, 0.8, 0.1), P3(0.2, 0.9, 0.4)][i], soft: 0.003, stuff: 5) }
            add(.rod, P3(0, 0.61, 0), P3(0.06, 0.04, 0.06), d, soft: 0.01); add(.box, P3(0, 0.78, 0), P3(0.23, 0.155, 0.17), a, soft: 0.01); add(.box, P3(0, 0.78, 0.155), P3(0.185, 0.11, 0.03), k, soft: 0.004, stuff: 1)
            for s: Float in [1, -1] { add(.rod, P3(0.245 * s, 0.78, 0), P3(0.055, 0.025, 0.055), b, soft: 0.005, tilt: P3(0, 0, .pi / 2)) }
            add(.rod, P3(0, 0.97, 0), P3(0.012, 0.05, 0.012), d, soft: 0.004); add(.ball, P3(0, 1.03, 0), P3(0.032, 0.032, 0.032), P3(1, 0.25, 0.2), soft: 0.004, stuff: 5)
            leg(P3(0.10, 0.22, 0), P3(0.10, 0, 0), 0.05, 0, shoe: b); leg(P3(-0.10, 0.22, 0), P3(-0.10, 0, 0), 0.05, .pi, shoe: b); arms(P3(0.22, 0.50, 0), 0.042, 0.22)
            if stuff == 0 { stuff = 1 }; top = P3(0, 0.93, 0); topR = 0.17; face = SIMD2(0, 0.79); faceR = 0.16; side = P3(0.2, 0.45, -0.06); back = P3(0, 0.4, -0.15)
        case "fantasma":
            add(.ball, P3(0, 0.66, 0), P3(0.30, 0.31, 0.28), a, soft: 0.10); add(.rod, P3(0, 0.38, 0), P3(0.30, 0.26, 0.28), a, soft: 0.14); for i in 0..<7 { let g = Float(i) / 7 * 2 * .pi; add(.ball, P3(cos(g) * 0.235, 0.13, sin(g) * 0.22), P3(0.105, 0.13, 0.105), a, soft: 0.05) }
            add(.ball, P3(0.30, 0.46, 0.10), P3(0.09, 0.055, 0.06), a, soft: 0.07); add(.ball, P3(-0.30, 0.46, 0.10), P3(0.09, 0.055, 0.06), a, soft: 0.07)
            top = P3(0, 0.96, 0); topR = 0.2; face = SIMD2(0, 0.66); faceR = 0.22; side = P3(0.3, 0.5, 0); back = P3(0, 0.4, -0.28)
        case "carro":
            add(.box, P3(0, 0.30, 0), P3(0.29, 0.14, 0.60), a, soft: 0.05, stuff: 1); add(.box, P3(0, 0.52, -0.06), P3(0.235, 0.15, 0.31), a, soft: 0.10, stuff: 1)
            add(.box, P3(0, 0.535, 0.175), P3(0.195, 0.095, 0.09), k, soft: 0.005, tilt: P3(-0.45, 0, 0), stuff: 1); add(.box, P3(0, 0.535, -0.06), P3(0.243, 0.085, 0.20), k, soft: 0.005, stuff: 1)
            add(.box, P3(0, 0.22, 0.59), P3(0.25, 0.04, 0.03), b, soft: 0.01); add(.box, P3(0, 0.22, -0.59), P3(0.25, 0.04, 0.03), b, soft: 0.01)
            for s: Float in [1, -1] { add(.ball, P3(0.20 * s, 0.33, 0.585), P3(0.06, 0.05, 0.03), P3(1, 0.96, 0.8), soft: 0.005, stuff: 5); add(.ball, P3(0.21 * s, 0.33, -0.59), P3(0.05, 0.035, 0.02), P3(1, 0.1, 0.1), soft: 0.005, stuff: 5) }
            wheels(0.28, 0.36, 0.145); top = P3(0, 0.67, -0.06); topR = 0.2; face = SIMD2(0, 0.40); faceR = 0.2; side = P3(0.29, 0.4, 0); back = P3(0, 0.36, -0.6)
        case "aviao":
            add(.ball, P3(0, 0.45, 0), P3(0.15, 0.155, 0.60), a, soft: 0.05, stuff: 1); add(.ball, P3(0, 0.57, 0.22), P3(0.10, 0.085, 0.18), k, soft: 0.01, stuff: 1)
            add(.box, P3(0, 0.42, 0.05), P3(0.72, 0.022, 0.135), b, soft: 0.04); add(.box, P3(0, 0.49, -0.50), P3(0.26, 0.018, 0.08), b, soft: 0.03); add(.box, P3(0, 0.64, -0.50), P3(0.018, 0.15, 0.09), b, soft: 0.03, tilt: P3(-0.25, 0, 0))
            for s: Float in [1, -1] { add(.rod, P3(0.34 * s, 0.35, 0.10), P3(0.06, 0.13, 0.06), d, soft: 0.01, tilt: P3(.pi / 2, 0, 0)) }; rotor(P3(0, 0.45, 0.61), flat: false, 0.22)
            top = P3(0, 0.61, 0); topR = 0.1; face = SIMD2(0, 0.45); faceR = 0.14; side = P3(0.15, 0.45, 0); back = P3(0, 0.45, -0.6)
        case "foguete":
            add(.ball, P3(0, 0.55, 0), P3(0.17, 0.48, 0.17), a, soft: 0.02, stuff: 1); add(.cone, P3(0, 0.90, 0), P3(0.125, 0.16, 0.01), b, soft: 0.03, stuff: 1); add(.ring, P3(0, 0.62, 0.155), P3(0.075, 0.02, 0), b, soft: 0.005, stuff: 1); add(.ball, P3(0, 0.62, 0.14), P3(0.07, 0.07, 0.03), P3(0.2, 0.6, 1), soft: 0.004, stuff: 1)
            for i in 0..<3 { let g = Float(i) / 3 * 2 * .pi + .pi / 6, u = P3(sin(g), 0, cos(g)); add(.ball, u * 0.20 + P3(0, 0.20, 0), P3(0.022, 0.20, 0.12), b, soft: 0.02, tilt: P3(0.28, g, 0)) }; add(.cone, P3(0, 0.07, 0), P3(0.11, 0.05, 0.075), d, soft: 0.01)
            fire = P3(0, 0.0, 0); top = P3(0, 1.05, 0); topR = 0.05; face = SIMD2(0, 0.42); faceR = 0.13; side = P3(0.17, 0.55, 0); back = P3(0, 0.4, -0.17)
        case "barco":
            add(.ball, P3(0, 0.22, 0), P3(0.27, 0.22, 0.58), a, soft: 0.03, stuff: 9); add(.box, P3(0, 0.52, 0), P3(0.6, 0.20, 0.8), a, cut: true); add(.ball, P3(0, 0.33, 0), P3(0.22, 0.12, 0.50), wood, cut: true); add(.box, P3(0, 0.17, 0), P3(0.17, 0.02, 0.40), wood, soft: 0.01, stuff: 9)
            add(.rod, P3(0, 0.62, 0), P3(0.022, 0.40, 0.022), wood, soft: 0.01); add(.ball, P3(0, 0.66, 0.08), P3(0.30, 0.26, 0.035), b, soft: 0.02)
            // o corte acima não pode levar a vela: ela vai numa parte própria
            let sail = Array(prims.suffix(2)); prims.removeLast(2); limbs.append(Limb(kind: .mouth, pivot: P3(0, 0.6, 0), prims: sail)); top = P3(0, 1.0, 0); topR = 0.04; face = SIMD2(0, 0.2); faceR = 0.14; side = P3(0.26, 0.28, 0); back = P3(0, 0.28, -0.5)
        case "disco voador":
            add(.ball, P3(0, 0.38, 0), P3(0.52, 0.12, 0.52), a, soft: 0.03, stuff: 2); add(.ball, P3(0, 0.48, 0), P3(0.23, 0.22, 0.23), b, soft: 0.03, stuff: 4); add(.ball, P3(0, 0.29, 0), P3(0.22, 0.07, 0.22), d, soft: 0.02)
            for i in 0..<10 { let g = Float(i) / 10 * 2 * .pi; add(.ball, P3(sin(g) * 0.45, 0.38, cos(g) * 0.45), P3(0.042, 0.042, 0.042), i % 2 == 0 ? P3(0.3, 1, 0.5) : P3(1, 0.8, 0.2), soft: 0.005, stuff: 5) }
            top = P3(0, 0.69, 0); topR = 0.12; face = SIMD2(0, 0.52); faceR = 0.16; side = P3(0.45, 0.4, 0); back = P3(0, 0.38, -0.5)
        case "arvore":
            prims.append(Self.bone(P3(0, 0, 0), P3(0.02, 0.55, 0), 0.085, 0.05, wood, soft: 0.06, stuff: 9)); for i in 0..<4 { let g = Float(i) * 1.57 + 0.5; prims.append(Self.bone(P3(0, 0.05, 0), P3(cos(g) * 0.17, 0.01, sin(g) * 0.17), 0.05, 0.02, wood, soft: 0.06, stuff: 9)) }
            for (i, q) in [P3(0, 0.76, 0), P3(0.2, 0.64, 0.05), P3(-0.2, 0.66, 0.03), P3(0.05, 0.66, 0.2), P3(-0.03, 0.66, -0.2), P3(0.10, 0.88, 0.02), P3(-0.12, 0.85, -0.03)].enumerated() { add(.ball, q, P3(0.20, 0.17, 0.20), i % 2 == 0 ? a : a * 0.88 + b * 0.05, soft: 0.05, stuff: 6) }
            top = P3(0.05, 1.02, 0); topR = 0.15; face = SIMD2(0, 0.70); faceR = 0.19; side = P3(0.3, 0.68, 0); back = P3(0, 0.6, -0.3); hip = P3(0.05, 0.05, 0)
        case "flor":
            prims.append(Self.bone(P3(0, 0, 0), P3(0.02, 0.62, 0), 0.026, 0.022, green)); add(.ball, P3(0.13, 0.26, 0), P3(0.13, 0.02, 0.055), green, tilt: P3(0, 0, 0.5)); add(.ball, P3(-0.13, 0.36, 0), P3(0.13, 0.02, 0.055), green, tilt: P3(0, 0, -0.5))
            for i in 0..<8 { let g = Float(i) / 8 * 2 * .pi; add(.ball, P3(sin(g) * 0.19 + 0.02, 0.76 + cos(g) * 0.19, 0.02), P3(0.075, 0.125, 0.035), a, soft: 0.015, tilt: P3(0.12, 0, -g)) }; add(.ball, P3(0.02, 0.76, 0.05), P3(0.115, 0.115, 0.06), b == P3(1, 1, 1) ? P3(1, 0.78, 0.12) : b, soft: 0.01, stuff: 6)
            top = P3(0.02, 1.05, 0); topR = 0.1; face = SIMD2(0.02, 0.76); faceR = 0.11; side = P3(0.05, 0.45, 0); back = P3(0, 0.7, -0.05)
        case "cacto":
            prims.append(Self.bone(P3(0, 0.12, 0), P3(0, 0.80, 0), 0.155, 0.14, a)); for s: Float in [1, -1] { let y: Float = s > 0 ? 0.42 : 0.54; prims += [Self.bone(P3(0, y, 0), P3(0.30 * s, y, 0), 0.075, 0.075, a, soft: 0.05), Self.bone(P3(0.30 * s, y, 0), P3(0.30 * s, y + 0.22, 0), 0.075, 0.068, a, soft: 0.05)] }
            for i in 0..<34 { let g = Float(i) * 2.4, y = 0.14 + Float(i) / 34 * 0.72; add(.cone, P3(sin(g) * 0.158, y, cos(g) * 0.158), P3(0.008, 0.02, 0.001), w, soft: 0.002, tilt: P3(.pi / 2, g, 0)) }
            for i in 0..<5 { let g = Float(i) / 5 * 6.28; add(.ball, P3(sin(g) * 0.05, 0.965, cos(g) * 0.05), P3(0.045, 0.028, 0.045), b == P3(1, 1, 1) ? P3(1, 0.35, 0.6) : b, soft: 0.01) }
            top = P3(0, 0.95, 0); topR = 0.12; face = SIMD2(0, 0.66); faceR = 0.12; side = P3(0.15, 0.6, 0); back = P3(0, 0.5, -0.15)
        case "cogumelo":
            prims.append(Self.bone(P3(0, 0.05, 0), P3(0, 0.50, 0), 0.15, 0.11, w, soft: 0.04)); add(.ball, P3(0, 0.62, 0), P3(0.42, 0.29, 0.42), a, soft: 0.02); add(.ball, P3(0, 0.44, 0), P3(0.37, 0.10, 0.37), w, soft: 0.02)
            for (g, h, r) in [(0.0, 0.70, 0.085), (0.9, 0.80, 0.06), (1.9, 0.68, 0.08), (3.0, 0.72, 0.075), (4.1, 0.69, 0.085), (5.2, 0.78, 0.065)] as [(Float, Float, Float)] { let q = lid(sin(g) * (1.02 - h) * 1.0, cos(g) * (1.02 - h) * 1.0); add(.ball, q, P3(r, r * 0.5, r), b, soft: 0.004) }
            top = P3(0, 0.90, 0); topR = 0.2; face = SIMD2(0, 0.26); faceR = 0.12; side = P3(0.14, 0.3, 0); back = P3(0, 0.3, -0.14)
        case "casa":
            add(.box, P3(0, 0.30, 0), P3(0.36, 0.30, 0.30), a, soft: 0.004); add(.cone, P3(0, 0.76, 0), P3(0.56, 0.19, 0.02), b, soft: 0.006); add(.box, P3(0.2, 0.86, -0.05), P3(0.05, 0.13, 0.05), P3(0.6, 0.3, 0.22), soft: 0.004)
            add(.box, P3(0, 0.17, 0.30), P3(0.085, 0.17, 0.018), wood, soft: 0.003, stuff: 9); add(.ball, P3(0.05, 0.17, 0.322), P3(0.014, 0.014, 0.014), P3(1, 0.8, 0.2), soft: 0.002, stuff: 1); for s: Float in [1, -1] { add(.box, P3(0.225 * s, 0.34, 0.30), P3(0.075, 0.075, 0.016), P3(1, 0.86, 0.5), soft: 0.003, stuff: 5) }
            top = P3(0, 0.95, 0); topR = 0.05; face = SIMD2(0, 0.46); faceR = 0.2; side = P3(0.36, 0.3, 0); back = P3(0, 0.3, -0.3)
        case "castelo":
            add(.box, P3(0, 0.25, 0), P3(0.34, 0.25, 0.24), a, soft: 0.004, stuff: 7); for x: Float in [-0.24, -0.08, 0.08, 0.24] { add(.box, P3(x, 0.53, 0.20), P3(0.05, 0.045, 0.035), a, soft: 0.003, stuff: 7) }
            for s: Float in [1, -1] { add(.rod, P3(0.38 * s, 0.36, 0.12), P3(0.12, 0.36, 0.12), a, soft: 0.004, stuff: 7); add(.cone, P3(0.38 * s, 0.86, 0.12), P3(0.155, 0.15, 0.005), b, soft: 0.004) }; add(.rod, P3(0, 0.46, -0.12), P3(0.15, 0.46, 0.15), a, soft: 0.004, stuff: 7); add(.cone, P3(0, 1.10, -0.12), P3(0.19, 0.19, 0.005), b, soft: 0.004)
            add(.box, P3(0, 0.13, 0.24), P3(0.085, 0.13, 0.02), wood, soft: 0.003, stuff: 9); top = P3(0, 1.29, -0.12); topR = 0.03; face = SIMD2(0, 0.38); faceR = 0.16; side = P3(0.5, 0.4, 0.1); back = P3(0, 0.4, -0.27)
        case "relogio":
            add(.rod, P3(0, 0.52, 0), P3(0.40, 0.085, 0.40), a, soft: 0.004, tilt: P3(.pi / 2, 0, 0)); add(.rod, P3(0, 0.52, 0.07), P3(0.345, 0.024, 0.345), w, soft: 0.003, tilt: P3(.pi / 2, 0, 0), stuff: 0)
            for i in 0..<12 { let g = Float(i) / 12 * 2 * .pi, l: Float = i % 3 == 0 ? 0.034 : 0.018; add(.box, P3(sin(g) * 0.29, 0.52 + cos(g) * 0.29, 0.098), P3(i % 3 == 0 ? 0.012 : 0.008, l, 0.008), k, soft: 0.002, tilt: P3(0, 0, -g), stuff: 0) }
            for s: Float in [1, -1] { prims.append(Self.bone(P3(0.20 * s, 0.24, 0), P3(0.29 * s, 0.045, 0), 0.04, 0.035, b, soft: 0.02)); add(.ball, P3(0.23 * s, 0.92, 0), P3(0.13, 0.085, 0.10), b, soft: 0.01, tilt: P3(0, 0, -0.6 * s)) }; add(.rod, P3(0, 0.95, 0), P3(0.02, 0.05, 0.02), d, soft: 0.01)
            dial = (P3(0, 0.52, 0.112), 0.30); top = P3(0, 0.98, 0); topR = 0.2; face = SIMD2(0, 0.52); faceR = 0.2; side = P3(0.4, 0.5, 0); back = P3(0, 0.45, -0.09); hip = P3(0.2, 0.14, 0)
        case "abajur":
            add(.rod, P3(0, 0.03, 0), P3(0.20, 0.03, 0.20), d, soft: 0.01); add(.rod, P3(0, 0.30, 0), P3(0.022, 0.28, 0.022), d, soft: 0.03); add(.ball, P3(0, 0.12, 0), P3(0.08, 0.09, 0.08), d, soft: 0.04); add(.cone, P3(0, 0.74, 0), P3(0.33, 0.21, 0.19), a, soft: 0.01, stuff: 5)
            top = P3(0, 0.96, 0); topR = 0.15; face = SIMD2(0, 0.72); faceR = 0.18; side = P3(0.28, 0.7, 0); back = P3(0, 0.7, -0.28)
        case "planeta":
            add(.ball, P3(0, 0.5, 0), P3(0.34, 0.34, 0.34), a, soft: 0.01); for (y, h) in [(0.64, 0.05), (0.50, 0.04), (0.36, 0.055)] as [(Float, Float)] { let r = sqrt(max(0, 0.34 * 0.34 - (y - 0.5) * (y - 0.5))); add(.rod, P3(0, y, 0), P3(r + 0.004, h / 2, r + 0.004), a * 0.72 + b * 0.28, soft: 0.05) }
            add(.ring, P3(0, 0.5, 0), P3(0.50, 0.035, 0), b, soft: 0.004, tilt: P3(1.25, 0.25, 0)); top = P3(0, 0.84, 0); topR = 0.2; face = SIMD2(0, 0.55); faceR = 0.2; side = P3(0.34, 0.5, 0); back = P3(0, 0.5, -0.34)
        case "estrela": add(.star, P3(0, 0.5, 0), P3(0.54, 0.54, 0.17), a, soft: 0.01); top = P3(0, 1.02, 0); topR = 0.04; face = SIMD2(0, 0.50); faceR = 0.16; side = P3(0.3, 0.55, 0); back = P3(0, 0.5, -0.16)
        case "lua": add(.ball, P3(0, 0.5, 0), P3(0.46, 0.46, 0.16), a, soft: 0.01); add(.ball, P3(0.24, 0.60, 0), P3(0.36, 0.36, 0.5), a, cut: true); face = SIMD2(-0.22, 0.44); faceR = 0.10; top = P3(-0.05, 0.96, 0); topR = 0.08; side = P3(0.3, 0.3, 0); back = P3(-0.2, 0.5, -0.15)
        case "sol": add(.ball, P3(0, 0.5, 0), P3(0.27, 0.27, 0.24), a, soft: 0.01, stuff: stuff == 0 ? 5 : -1); for i in 0..<12 { let g = Float(i) / 12 * 2 * .pi, l: Float = i % 2 == 0 ? 0.105 : 0.07; add(.cone, P3(sin(g) * (0.28 + l), 0.5 + cos(g) * (0.28 + l), 0), P3(0.062, l, 0.004), i % 2 == 0 ? b == P3(1, 1, 1) ? P3(1, 0.55, 0.1) : b : a, soft: 0.02, tilt: P3(0, 0, -g), stuff: 5) }; top = P3(0, 0.77, 0); face = SIMD2(0, 0.52); faceR = 0.18; side = P3(0.27, 0.5, 0); back = P3(0, 0.5, -0.24)
        case "nuvem": for (x, y, r) in [(0.0, 0.55, 0.26), (0.26, 0.47, 0.20), (-0.26, 0.47, 0.20), (0.44, 0.40, 0.13), (-0.44, 0.40, 0.13), (0.12, 0.42, 0.20), (-0.12, 0.42, 0.20)] as [(Float, Float, Float)] { add(.ball, P3(x, y, 0), P3(r, r * 0.92, r * 0.9), a, soft: 0.05) }; top = P3(0, 0.79, 0); topR = 0.2; face = SIMD2(0, 0.50); faceR = 0.2; side = P3(0.4, 0.45, 0); back = P3(0, 0.45, -0.22)
        case "coracao": add(.heart, P3(0, 0.44, 0), P3(0.46, 0.44, 0.26), a, soft: 0.01); top = P3(0, 0.80, 0); topR = 0.25; face = SIMD2(0, 0.52); faceR = 0.2; side = P3(0.42, 0.55, 0); back = P3(0, 0.45, -0.22); hip = P3(0.12, 0.2, 0)
        case "espada":
            add(.box, P3(0, 0.62, 0), P3(0.055, 0.36, 0.016), a, soft: 0.004, stuff: stuff == 0 ? 2 : -1); add(.cone, P3(0, 1.02, 0), P3(0.056, 0.055, 0.002), a, soft: 0.01, stuff: stuff == 0 ? 2 : -1); add(.box, P3(0, 0.255, 0), P3(0.17, 0.028, 0.035), b, soft: 0.01, stuff: 3); add(.rod, P3(0, 0.13, 0), P3(0.028, 0.11, 0.028), d, soft: 0.005); add(.ball, P3(0, 0.01, 0), P3(0.045, 0.045, 0.045), b, soft: 0.01, stuff: 3)
            top = P3(0, 1.07, 0); topR = 0.03; face = SIMD2(0, 0.42); faceR = 0.05; side = P3(0.05, 0.6, 0); back = P3(0, 0.5, -0.02)
        case "coroa": crown(P3(0, 0.0, 0), 0.40, a, b); top = P3(0, 0.55, 0); topR = 0.2; face = SIMD2(0, 0.16); faceR = 0.14; side = P3(0.4, 0.2, 0); back = P3(0, 0.2, -0.4); if stuff == 0 { stuff = 3 }
        case "guarda-chuva":
            add(.ball, P3(0, 0.62, 0), P3(0.50, 0.36, 0.50), a, soft: 0.004); add(.ball, P3(0, 0.58, 0), P3(0.49, 0.35, 0.49), a, cut: true); add(.box, P3(0, 0.20, 0), P3(0.8, 0.42, 0.8), a, cut: true)
            limbs.append(Limb(kind: .mouth, pivot: P3(0, 0.5, 0), prims: [Self.make(.rod, P3(0, 0.54, 0), P3(0.016, 0.46, 0.016), d), Self.bone(P3(0, 0.10, 0), P3(0.03, 0.03, 0), 0.026, 0.026, b), Self.bone(P3(0.03, 0.03, 0), P3(0.09, 0.03, 0), 0.026, 0.026, b), Self.bone(P3(0.09, 0.03, 0), P3(0.12, 0.09, 0), 0.026, 0.026, b)])); top = P3(0, 1.0, 0); topR = 0.03; face = SIMD2(0, 0.76); faceR = 0.2; side = P3(0.45, 0.66, 0); back = P3(0, 0.7, -0.45)
        case "bolo":
            add(.rod, P3(0, 0.04, 0), P3(0.46, 0.02, 0.46), w, soft: 0.004, stuff: 1); add(.rod, P3(0, 0.20, 0), P3(0.38, 0.15, 0.38), a, soft: 0.01); add(.rod, P3(0, 0.46, 0), P3(0.26, 0.13, 0.26), a, soft: 0.01); for (r, y, n) in [(0.36, 0.35, 14), (0.24, 0.59, 10), (0.385, 0.065, 18)] as [(Float, Float, Int)] { for i in 0..<n { let g = Float(i) / Float(n) * 2 * .pi; add(.ball, P3(sin(g) * r, y, cos(g) * r), P3(0.052, 0.042, 0.052), b, soft: 0.02) } }
            for i in 0..<3 { let g = Float(i) / 3 * 2 * .pi; add(.rod, P3(sin(g) * 0.11, 0.69, cos(g) * 0.11), P3(0.02, 0.10, 0.02), [P3(0.3, 0.7, 1), P3(1, 0.8, 0.2), P3(0.5, 1, 0.5)][i], soft: 0.004); add(.ball, P3(sin(g) * 0.11, 0.835, cos(g) * 0.11), P3(0.02, 0.042, 0.02), P3(1, 0.72, 0.2), soft: 0.004, stuff: 5) }
            top = P3(0, 0.62, 0); topR = 0.1; face = SIMD2(0, 0.22); faceR = 0.2; side = P3(0.38, 0.25, 0); back = P3(0, 0.25, -0.38)
        case "sorvete":
            add(.cone, P3(0, 0.27, 0), P3(0.20, 0.27, 0.01), P3(0.86, 0.60, 0.30), soft: 0.01, tilt: P3(.pi, 0, 0), stuff: 9); add(.ball, P3(0, 0.62, 0), P3(0.235, 0.21, 0.235), a, soft: 0.03); add(.ball, P3(0, 0.86, 0), P3(0.185, 0.17, 0.185), b, soft: 0.03); for i in 0..<9 { let g = Float(i) / 9 * 2 * .pi; add(.ball, P3(sin(g) * 0.20, 0.53, cos(g) * 0.20), P3(0.058, 0.05, 0.058), a, soft: 0.03) }; add(.ball, P3(0, 1.05, 0), P3(0.052, 0.052, 0.052), P3(0.85, 0.05, 0.12), soft: 0.004, stuff: 1)
            top = P3(0, 1.0, 0); topR = 0.08; face = SIMD2(0, 0.65); faceR = 0.18; side = P3(0.22, 0.6, 0); back = P3(0, 0.6, -0.22)
        case "xicara":
            add(.rod, P3(0, 0.36, 0), P3(0.31, 0.32, 0.31), a, soft: 0.004, stuff: 1); add(.rod, P3(0, 0.46, 0), P3(0.265, 0.32, 0.265), w, cut: true); add(.rod, P3(0, 0.34, 0), P3(0.268, 0.20, 0.268), P3(0.24, 0.12, 0.06), soft: 0.002, stuff: 1); add(.ring, P3(0.37, 0.37, 0), P3(0.145, 0.04, 0), a, soft: 0.02, stuff: 1)
            prims[prims.count - 3].c.y = 0.86; top = P3(0, 0.68, 0); topR = 0.2; face = SIMD2(0, 0.38); faceR = 0.2; side = P3(-0.31, 0.4, 0); back = P3(0, 0.4, -0.31)
        case "livro":
            add(.box, P3(0, 0.45, 0.075), P3(0.33, 0.44, 0.02), a, soft: 0.004); add(.box, P3(0, 0.45, -0.075), P3(0.33, 0.44, 0.02), a, soft: 0.004); add(.box, P3(-0.32, 0.45, 0), P3(0.025, 0.44, 0.09), a, soft: 0.01); add(.box, P3(0.005, 0.45, 0), P3(0.30, 0.41, 0.06), w, soft: 0.003); add(.box, P3(0.02, 0.66, 0.095), P3(0.20, 0.07, 0.006), b, soft: 0.002)
            top = P3(0, 0.89, 0); topR = 0.2; face = SIMD2(0, 0.45); faceR = 0.2; side = P3(0.33, 0.45, 0); back = P3(0, 0.45, -0.1)
        case "cadeira":
            add(.box, P3(0, 0.44, 0), P3(0.25, 0.035, 0.24), a, soft: 0.01, stuff: 9); add(.box, P3(0, 0.80, -0.22), P3(0.24, 0.17, 0.025), a, soft: 0.01, stuff: 9); for (x, z) in [(1, 1), (-1, 1), (1, -1), (-1, -1)] as [(Float, Float)] { let q = P3(0.21 * x, 0.42, 0.20 * z); limbs.append(Limb(kind: .leg(x * z > 0 ? 0 : .pi), pivot: q, prims: [Self.make(.box, P3(q.x, 0.21, q.z), P3(0.027, 0.21, 0.027), b == P3(1, 1, 1) ? a * 0.8 : b, stuff: 9)])) }; for s: Float in [1, -1] { add(.box, P3(0.2 * s, 0.60, -0.22), P3(0.024, 0.18, 0.024), a, soft: 0.01, stuff: 9) }
            top = P3(0, 0.97, -0.22); topR = 0.15; face = SIMD2(0, 0.80); faceR = 0.16; side = P3(0.25, 0.7, -0.2); back = P3(0, 0.6, -0.25)
        case "guitarra":
            add(.ball, P3(0, 0.20, 0), P3(0.25, 0.20, 0.055), a, soft: 0.03, stuff: 1); add(.ball, P3(0, 0.42, 0), P3(0.185, 0.15, 0.055), a, soft: 0.09, stuff: 1); add(.box, P3(0, 0.75, 0.02), P3(0.032, 0.32, 0.022), wood, soft: 0.01, stuff: 9); add(.box, P3(0, 1.10, 0.01), P3(0.055, 0.075, 0.018), d, soft: 0.01); add(.box, P3(0, 0.33, 0.062), P3(0.09, 0.022, 0.012), k, soft: 0.003); add(.box, P3(0, 0.20, 0.062), P3(0.09, 0.018, 0.014), b, soft: 0.003, stuff: 2); for x: Float in [-0.015, 0, 0.015] { add(.box, P3(x, 0.66, 0.05), P3(0.003, 0.46, 0.003), w, soft: 0.001, stuff: 2) }
            for i in 0..<3 { for s: Float in [1, -1] { add(.ball, P3(0.068 * s, 1.06 + Float(i) * 0.045, 0.01), P3(0.018, 0.012, 0.012), w, soft: 0.003, stuff: 2) } }; top = P3(0, 1.17, 0); topR = 0.05; face = SIMD2(0, 0.24); faceR = 0.14; side = P3(0.22, 0.3, 0); back = P3(0, 0.3, -0.05)
        case "presente":
            add(.box, P3(0, 0.30, 0), P3(0.34, 0.30, 0.34), a, soft: 0.004); add(.box, P3(0, 0.56, 0), P3(0.37, 0.075, 0.37), a, soft: 0.004); add(.box, P3(0, 0.325, 0), P3(0.07, 0.328, 0.378), b, soft: 0.003); add(.box, P3(0, 0.325, 0), P3(0.378, 0.328, 0.07), b, soft: 0.003); for s: Float in [1, -1] { add(.ring, P3(0.12 * s, 0.75, 0), P3(0.095, 0.035, 0), b, soft: 0.02, tilt: P3(0, 0.3 * s, 0)) }; add(.ball, P3(0, 0.68, 0), P3(0.055, 0.05, 0.05), b, soft: 0.02)
            top = P3(0, 0.66, 0); topR = 0.2; face = SIMD2(0, 0.33); faceR = 0.2; side = P3(0.36, 0.35, 0); back = P3(0, 0.3, -0.36)
        case "televisao":
            add(.box, P3(0, 0.46, 0), P3(0.46, 0.33, 0.20), a, soft: 0.01); add(.box, P3(-0.06, 0.47, 0.19), P3(0.33, 0.255, 0.03), k, soft: 0.006, stuff: 1); for y: Float in [0.60, 0.48] { add(.rod, P3(0.365, y, 0.20), P3(0.038, 0.02, 0.038), b, soft: 0.004, tilt: P3(.pi / 2, 0, 0)) }
            for s: Float in [1, -1] { prims += [Self.bone(P3(0.02 * s, 0.78, 0), P3(0.22 * s, 1.06, 0), 0.011, 0.011, d, soft: 0.004), Self.bone(P3(0.28 * s, 0.15, 0), P3(0.33 * s, 0.02, 0), 0.03, 0.025, d, soft: 0.01)]; add(.ball, P3(0.22 * s, 1.06, 0), P3(0.025, 0.025, 0.025), b, soft: 0.004) }
            top = P3(0, 0.79, 0); topR = 0.25; face = SIMD2(-0.06, 0.48); faceR = 0.22; side = P3(0.46, 0.45, 0); back = P3(0, 0.4, -0.2); hip = P3(0.25, 0.13, 0)
        case "geladeira":
            add(.box, P3(0, 0.5, 0), P3(0.27, 0.50, 0.24), a, soft: 0.004, stuff: 1); add(.box, P3(0, 0.66, 0.245), P3(0.26, 0.007, 0.012), d, soft: 0.002); add(.box, P3(0.20, 0.80, 0.262), P3(0.016, 0.09, 0.02), b, soft: 0.003, stuff: 2); add(.box, P3(0.20, 0.50, 0.262), P3(0.016, 0.11, 0.02), b, soft: 0.003, stuff: 2)
            top = P3(0, 1.0, 0); topR = 0.2; face = SIMD2(-0.02, 0.80); faceR = 0.17; side = P3(0.27, 0.55, 0); back = P3(0, 0.5, -0.24); hip = P3(0.14, 0.02, 0)
        case "diamante": add(.cone, P3(0, 0.36, 0), P3(0.40, 0.33, 0.005), a, soft: 0.004, tilt: P3(.pi, 0, 0), stuff: stuff == 0 ? 4 : -1); add(.cone, P3(0, 0.77, 0), P3(0.40, 0.085, 0.24), a, soft: 0.004, stuff: stuff == 0 ? 4 : -1); top = P3(0, 0.86, 0); topR = 0.2; face = SIMD2(0, 0.55); faceR = 0.18; side = P3(0.36, 0.65, 0); back = P3(0, 0.55, -0.3)
        case "ovo": add(.ball, P3(0, 0.44, 0), P3(0.33, 0.44, 0.33), a, soft: 0.12); add(.ball, P3(0, 0.36, 0), P3(0.355, 0.34, 0.355), a, soft: 0.14); for i in 0..<16 { let g = Float(i) * 2.4, y = 0.12 + Float(i) / 16 * 0.70; let q = P3(sin(g), 0, cos(g)); var r: Float = 0.6; for _ in 0..<30 { let e = Self.field(Array(prims.prefix(2)), q * r + P3(0, y, 0)); r -= e; if abs(e) < 0.002 { break } }; add(.ball, q * r + P3(0, y, 0), P3(0.04, 0.04, 0.04), b, soft: 0.01) }; top = P3(0, 0.88, 0); topR = 0.15; face = SIMD2(0, 0.52); faceR = 0.2; side = P3(0.33, 0.45, 0); back = P3(0, 0.4, -0.34)
        case "chapeu": hat(P3(0, 0, 0), 0.30, a, b); top = P3(0, 0.62, 0); topR = 0.2; face = SIMD2(0, 0.35); faceR = 0.18; side = P3(0.28, 0.35, 0); back = P3(0, 0.3, -0.28)
        case "sapato": add(.ball, P3(0, 0.20, 0.18), P3(0.17, 0.16, 0.30), a, soft: 0.10); add(.ball, P3(0, 0.26, -0.20), P3(0.16, 0.24, 0.20), a, soft: 0.12); add(.ball, P3(0, 0.56, -0.20), P3(0.11, 0.22, 0.14), d, cut: true); add(.box, P3(0, 0.05, 0.03), P3(0.185, 0.05, 0.46), b, soft: 0.01); for i in 0..<4 { add(.box, P3(0, 0.40 - Float(i) * 0.03, -0.02 + Float(i) * 0.08), P3(0.085, 0.014, 0.018), b, soft: 0.006, tilt: P3(0.3, 0, 0)) }; top = P3(0, 0.48, -0.2); topR = 0.1; face = SIMD2(0, 0.24); faceR = 0.14; side = P3(0.16, 0.3, -0.1); back = P3(0, 0.3, -0.4)
        case "vulcao":
            add(.cone, P3(0, 0.32, 0), P3(0.56, 0.32, 0.17), a, soft: 0.02, stuff: 7); add(.ball, P3(0, 0.66, 0), P3(0.13, 0.12, 0.13), k, cut: true); for i in 0..<5 { let g = Float(i) / 5 * 2 * .pi + 0.3; prims.append(Self.bone(P3(sin(g) * 0.15, 0.62, cos(g) * 0.15), P3(sin(g + 0.15) * 0.36, 0.32, cos(g + 0.15) * 0.36), 0.035, 0.022, P3(1, 0.28, 0.03), soft: 0.006, stuff: 5)) }
            fire = P3(0, 0.62, 0); top = P3(0, 0.62, 0); topR = 0.12; face = SIMD2(0, 0.30); faceR = 0.2; side = P3(0.35, 0.3, 0); back = P3(0, 0.3, -0.35)
        case "fogueira": for i in 0..<5 { let g = Float(i) / 5 * 2 * .pi; prims.append(Self.bone(P3(sin(g) * 0.34, 0.045, cos(g) * 0.34), P3(-sin(g) * 0.05, 0.30, -cos(g) * 0.05), 0.052, 0.045, wood, soft: 0.01, stuff: 9)); add(.ball, P3(sin(g + 0.6) * 0.42, 0.05, cos(g + 0.6) * 0.42), P3(0.095, 0.07, 0.085), P3(0.45, 0.45, 0.47), soft: 0.004, stuff: 7) }; fire = P3(0, 0.22, 0); top = P3(0, 0.5, 0); face = SIMD2(0, 0.1); side = P3(0.3, 0.2, 0); back = P3(0, 0.2, -0.3)
        case "hamburguer":
            let bun = P3(0.88, 0.56, 0.25); add(.ball, P3(0, 0.46, 0), P3(0.43, 0.29, 0.43), bun, soft: 0.01); add(.box, P3(0, 0.22, 0), P3(0.6, 0.22, 0.6), bun, cut: true)
            limbs.append(Limb(kind: .mouth, pivot: P3(0, 0.25, 0), prims: [Self.make(.rod, P3(0, 0.09, 0), P3(0.41, 0.09, 0.41), bun), Self.make(.rod, P3(0, 0.245, 0), P3(0.43, 0.065, 0.43), P3(0.34, 0.16, 0.08), soft: 0.004, stuff: 7), Self.make(.box, P3(0, 0.325, 0), P3(0.37, 0.016, 0.37), P3(1, 0.74, 0.12), soft: 0.004, tilt: P3(0, 0.6, 0)), Self.make(.rod, P3(0, 0.365, 0), P3(0.40, 0.025, 0.40), P3(0.86, 0.14, 0.10), soft: 0.004)] + (0..<14).map { i in let g = Float(i) / 14 * 2 * .pi; return Self.make(.ball, P3(sin(g) * 0.40, 0.405, cos(g) * 0.40), P3(0.09, 0.022, 0.09), P3(0.36, 0.75, 0.20), soft: 0.02, tilt: P3(i % 2 == 0 ? 0.25 : -0.25, g, 0)) }))
            for i in 0..<16 { let g = Float(i) * 2.4, r = 0.05 + 0.30 * sqrt(Float(i) / 16), q = lid(sin(g) * r, cos(g) * r); add(.ball, q, P3(0.016, 0.01, 0.026), P3(1, 0.93, 0.76), soft: 0.002, tilt: P3(0, g, 0)) }
            top = P3(0, 0.75, 0); topR = 0.2; face = SIMD2(0, 0.56); faceR = 0.22; side = P3(0.42, 0.5, 0); back = P3(0, 0.4, -0.42); hip = P3(0.18, 0.02, 0)
        case "pizza":
            add(.cone, P3(0, 0.45, 0), P3(0.36, 0.45, 0.012), P3(1, 0.76, 0.28), soft: 0.004, tilt: P3(.pi, 0, 0)); add(.box, P3(0, 0.45, 0.32), P3(0.6, 0.6, 0.28), a, cut: true); add(.box, P3(0, 0.45, -0.32), P3(0.6, 0.6, 0.28), a, cut: true)
            limbs.append(Limb(kind: .mouth, pivot: P3(0, 0.9, 0), prims: [Self.bone(P3(-0.35, 0.90, 0), P3(0.35, 0.90, 0), 0.07, 0.07, P3(0.80, 0.50, 0.22))] + [P3(0.10, 0.70, 0.04), P3(-0.13, 0.66, 0.04), P3(0.02, 0.45, 0.04)].map { Self.make(.rod, $0, P3(0.075, 0.012, 0.075), P3(0.78, 0.14, 0.10), soft: 0.004, tilt: P3(.pi / 2, 0, 0)) }))
            top = P3(0, 0.97, 0); topR = 0.2; face = SIMD2(0, 0.58); faceR = 0.13; side = P3(0.25, 0.65, 0); back = P3(0, 0.6, -0.04); hip = P3(0.03, 0.05, 0)
        case "caixa": add(.box, P3(0, 0.35, 0), P3(0.35, 0.35, 0.35), a, soft: 0.004); add(.box, P3(0, 0.35, 0), P3(0.355, 0.05, 0.355), b, soft: 0.004); top = P3(0, 0.7, 0); topR = 0.25; face = SIMD2(0, 0.42); faceR = 0.24; side = P3(0.35, 0.35, 0); back = P3(0, 0.35, -0.35)
        default: add(.ball, P3(0, 0.45, 0), P3(0.42, 0.42, 0.42), a, soft: 0.02); top = P3(0, 0.87, 0); topR = 0.25; face = SIMD2(0, 0.52); faceR = 0.27; side = P3(0.42, 0.45, 0); back = P3(0, 0.45, -0.42); hip = P3(0.15, 0.1, 0)
        }
    }
    private mutating func arms(_ s: P3, _ r: Float, _ l: Float = 0.24) { for k: Float in [1, -1] { let o = P3(s.x * k, s.y, s.z), e = o + P3(l * 0.55 * k, -l * 0.80, 0.03); limbs.append(Limb(kind: .arm(k), pivot: o, prims: [Self.bone(o, e, r, r * 0.9, a, soft: 0.04), Self.make(.ball, e, P3(r * 1.35, r * 1.35, r * 1.35), a, soft: 0.03)])) } }
    private mutating func wheels(_ x: Float, _ z: Float, _ r: Float) { for (i, j) in [(1, 1), (-1, 1), (1, -1), (-1, -1)] as [(Float, Float)] { let c = P3(x * i, r, z * j); limbs.append(Limb(kind: .wheel, pivot: c, prims: [Self.make(.rod, c, P3(r, 0.055, r), P3(0.06, 0.06, 0.07), tilt: P3(0, 0, .pi / 2), stuff: 0), Self.make(.rod, c + P3(0.03 * i, 0, 0), P3(r * 0.58, 0.035, r * 0.58), P3(0.8, 0.82, 0.86), soft: 0.003, tilt: P3(0, 0, .pi / 2), stuff: 2)] + (0..<5).map { k in let g = Float(k) / 5 * 2 * .pi; return Self.make(.ball, c + P3(0.062 * i, cos(g) * r * 0.32, sin(g) * r * 0.32), P3(0.012, r * 0.1, r * 0.1), P3(0.12, 0.12, 0.14), soft: 0.002, stuff: 0) })) } }
    private mutating func rotor(_ c: P3, flat: Bool, _ l: Float) { limbs.append(Limb(kind: .rotor, pivot: c, prims: [Self.make(.ball, c, P3(0.04, 0.04, 0.04), d), Self.make(.box, c, flat ? P3(l, 0.010, 0.035) : P3(l, 0.035, 0.010), d, soft: 0.02)])) }
    private mutating func wings(_ bat: Bool) {
        for s: Float in [1, -1] { let o = P3(side.x * 0.85 * s, side.y + 0.06, side.z - 0.03)
            var l: [Prim] = []
            if bat { let t = o + P3(0.40 * s, 0.24, -0.04); l = [Self.bone(o, t, 0.026, 0.014, a * 0.7)]; for i in 0..<3 { let g = Float(i), e = o + P3((0.50 - 0.15 * g) * s, 0.02 - 0.08 * g, -0.06); l += [Self.bone(t, e, 0.012, 0.007, a * 0.7), Self.make(.ball, (t + e + o) / 3, P3(0.20, 0.11, 0.010), b, soft: 0.05, tilt: P3(0, 0, (0.5 - 0.35 * g) * s))] } }
            else { let c = b == P3(1, 1, 1) || true ? b : a; for i in 0..<5 { let g = Float(i), n = simd_normalize(P3((1 - g * 0.10) * s, 0.55 - g * 0.36, -0.05)), len = 0.21 - g * 0.022; l.append(Self.make(.ball, o + n * len + P3(0, -g * 0.012, -g * 0.005), P3(len, 0.052, 0.020), i % 2 == 0 ? c : c * 0.93, soft: 0.02, tilt: P3(0, 0, atan2(n.y, n.x * s) * s))) } }
            limbs.append(Limb(kind: .wing(s), pivot: o, prims: l)) }
    }
    private mutating func crown(_ p: P3, _ r: Float, _ c: P3, _ g: P3) {
        add(.rod, p + P3(0, r * 0.32, 0), P3(r, r * 0.32, r), c, soft: 0.004, stuff: 3); for i in 0..<7 { let t = Float(i) / 7 * 2 * .pi, u = P3(sin(t) * r * 0.90, 0, cos(t) * r * 0.90); add(.cone, p + u + P3(0, r * 0.85, 0), P3(r * 0.27, r * 0.32, 0.004), c, soft: 0.01, stuff: 3); add(.ball, p + u + P3(0, r * 1.20, 0), P3(repeating: r * 0.085), c, soft: 0.004, stuff: 3); add(.ball, p + P3(sin(t) * r, r * 0.32, cos(t) * r), P3(repeating: r * 0.11), i % 2 == 0 ? P3(0.9, 0.1, 0.2) : P3(0.1, 0.4, 0.95), soft: 0.004, stuff: 1) }
    }
    private mutating func hat(_ p: P3, _ r: Float, _ c: P3, _ band: P3) { add(.rod, p + P3(0, 0.02, 0), P3(r * 1.65, 0.022, r * 1.65), c, soft: 0.02); add(.rod, p + P3(0, r * 0.95, 0), P3(r, r * 0.95, r), c, soft: 0.02); add(.rod, p + P3(0, r * 0.30, 0), P3(r * 1.03, r * 0.17, r * 1.03), band, soft: 0.004) }

    private mutating func extra(_ e: Invention.Extra) {
        let s = max(0.08, min(1, e.scale)) * 0.45, c = Invention.rgb(e.color), at: [P3]
        switch e.at { case "baixo": at = [P3(0, s * 0.4, 0)]; case "frente": at = [front(face.x, face.y - faceR * 0.8)]; case "atras": at = [back]; case "lados": at = [side, P3(-side.x, side.y, side.z)]; case "volta": at = (0..<6).map { let g = Float($0) / 6 * 2 * .pi; return P3(sin(g) * (side.x + s), side.y, cos(g) * (side.x + s)) }; default: at = [top + P3(0, s * 0.5, 0)] }
        let k: Prim.Kind = ["caixa": .box, "cilindro": .rod, "cone": .cone, "anel": .ring, "coracao": .heart, "estrela": .star][e.shape] ?? .ball
        for p in at { add(k, p, k == .ring ? P3(s, s * 0.22, 0) : k == .star ? P3(s, s, s * 0.35) : k == .cone ? P3(s * 0.7, s, 0.005) : P3(repeating: s), c, soft: 0.02) }
    }
    private mutating func detail(_ f: String) {
        let k = P3(0.10, 0.10, 0.13), w = P3(0.98, 0.97, 0.94), h = faceR
        switch f {
        case "olhos": for s: Float in [1, -1] { let r = h * 0.30; eyes.append((front(face.x + s * h * 0.46, face.y) - P3(0, 0, r * 0.45), r)) }
        case "um olho": let r = h * 0.50; eyes = [(front(face.x, face.y + h * 0.05) - P3(0, 0, r * 0.45), r)]
        case "tres olhos": eyes = [-0.62, 0, 0.62].map { x in let r = h * 0.25; return (front(face.x + Float(x) * h, face.y + (x == 0 ? h * 0.42 : 0)) - P3(0, 0, r * 0.45), r) }
        case "boca", "boca brava", "dentes":
            let sad = f == "boca brava", o = SIMD2(face.x, face.y - h * 0.62), n = 9
            let pts = (0..<n).map { i -> P3 in let u = Float(i) / Float(n - 1) * 2 - 1; return front(o.x + u * h * 0.40, o.y + (sad ? -1 : 1) * u * u * h * 0.20) }
            var l = (1..<n).map { Self.bone(pts[$0 - 1], pts[$0], h * 0.050, h * 0.050, k, soft: 0.004, stuff: 1) }
            if f == "dentes" { for i in [1, 3, 5, 7] { l.append(Self.make(.cone, pts[i] + P3(0, -h * 0.13, h * 0.04), P3(h * 0.075, h * 0.12, 0.002), w, soft: 0.002, tilt: P3(.pi, 0, 0), stuff: 1)) } }
            limbs.append(Limb(kind: .mouth, pivot: pts[n / 2], prims: l))
        case "orelhas de gato": for s: Float in [1, -1] { let q = lid(top.x + s * topR * 0.78, top.z); add(.cone, q + P3(0, topR * 0.28, 0), P3(topR * 0.42, topR * 0.50, 0.01), a, soft: 0.04, tilt: P3(0, 0, -0.22 * s)); add(.cone, q + P3(0, topR * 0.24, topR * 0.17), P3(topR * 0.25, topR * 0.36, 0.006), P3(1, 0.62, 0.68), soft: 0.004, tilt: P3(0, 0, -0.22 * s)) }
        case "orelhas de coelho": for s: Float in [1, -1] { let q = lid(top.x + s * topR * 0.46, top.z); add(.ball, q + P3(0.03 * s, topR * 0.95, 0), P3(topR * 0.27, topR * 1.15, topR * 0.16), a, soft: 0.04, tilt: P3(0, 0, -0.14 * s)); add(.ball, q + P3(0.03 * s, topR * 1.0, topR * 0.11), P3(topR * 0.14, topR * 0.85, topR * 0.08), P3(1, 0.66, 0.72), soft: 0.005, tilt: P3(0, 0, -0.14 * s)) }
        case "chifres": for s: Float in [1, -1] { let q = lid(top.x + s * topR * 0.68, top.z), m = q + P3(topR * 0.45 * s, topR * 0.45, 0); prims += [Self.bone(q, m, topR * 0.20, topR * 0.14, P3(0.93, 0.86, 0.70), soft: 0.02, stuff: 1), Self.bone(m, m + P3(topR * 0.02 * s, topR * 0.60, 0.01), topR * 0.14, 0.006, P3(0.93, 0.86, 0.70), soft: 0.02, stuff: 1)] }
        case "um chifre": let q = lid(top.x, top.z + topR * 0.55); add(.cone, q + P3(0, topR * 0.50, topR * 0.20), P3(topR * 0.17, topR * 0.72, 0.004), P3(1, 0.80, 0.30), soft: 0.01, tilt: P3(0.30, 0, 0), stuff: 1)
        case "antenas": for s: Float in [1, -1] { let q = lid(top.x + s * topR * 0.4, top.z), e = q + P3(topR * 0.55 * s, topR * 1.25, 0.02); prims.append(Self.bone(q, e, 0.012, 0.010, d, soft: 0.01)); add(.ball, e, P3(repeating: max(0.03, topR * 0.17)), b == P3(1, 1, 1) ? P3(1, 0.8, 0.2) : b, soft: 0.004, stuff: 5) }
        case "asas": limbs.removeAll { if case .wing = $0.kind { return true }; return false }; wings(false)
        case "asas de morcego": limbs.removeAll { if case .wing = $0.kind { return true }; return false }; wings(true)
        case "bracos": if !limbs.contains(where: { if case .arm = $0.kind { return true }; return false }) { arms(P3(side.x * 0.94, side.y, max(side.z, 0)), 0.045, 0.26) }
        case "pernas": guard !limbs.contains(where: { if case .leg = $0.kind { return true }; return false }) else { return }
            lift(0.26); for s: Float in [1, -1] { leg(P3(max(hip.x, 0.07) * s, hip.y + 0.04, hip.z), P3(max(hip.x, 0.07) * s * 1.1, 0, hip.z + 0.02), 0.045, s > 0 ? 0 : .pi, shoe: d) }
        case "rodas": guard !limbs.contains(where: { if case .wheel = $0.kind { return true }; return false }) else { return }; lift(0.14); wheels(max(0.16, side.x * 0.75), max(0.14, abs(back.z) * 0.7), 0.13)
        case "helice": let q = lid(top.x, top.z); prims.append(Self.bone(q, q + P3(0, 0.10, 0), 0.016, 0.016, d, soft: 0.01)); rotor(q + P3(0, 0.12, 0), flat: true, max(0.30, topR * 1.7))
        case "rabo": let o = back, m = o + P3(0, 0.05, -0.14), e = o + P3(0, 0.24, -0.24); limbs.append(Limb(kind: .tail, pivot: o, prims: [Self.bone(o + P3(0, 0, 0.05), m, 0.045, 0.042, a, soft: 0.04), Self.bone(m, e, 0.042, 0.034, a, soft: 0.04), Self.make(.ball, e, P3(0.05, 0.062, 0.05), b, soft: 0.03)]))
        case "espinhos": for i in 0..<18 { let y = 0.12 + 0.80 * Float(i % 6) / 6, x = [Float(-0.12), 0, 0.12][i / 6]; var p = P3(x * (side.x / 0.25), y * top.y, -1.4); var hit = false; for _ in 0..<50 { let e = Self.field(prims, p); if e < 0.004 { hit = true; break }; p.z += e * 0.9; if p.z > 0.3 { break } }; if hit { add(.cone, p - P3(0, 0, 0.045), P3(0.035, 0.065, 0.002), b, soft: 0.006, tilt: P3(-.pi / 2 + 0.3, 0, 0)) } }
        case "tromba": let o = front(face.x, face.y - h * 0.30), m = o + P3(0, -h * 0.65, h * 0.55), e = m + P3(0, -h * 0.25, h * 0.75); prims += [Self.bone(o - P3(0, 0, 0.04), m, h * 0.26, h * 0.20, a, soft: 0.05), Self.bone(m, e, h * 0.20, h * 0.16, a, soft: 0.04), Self.bone(e, e + P3(0, h * 0.35, h * 0.12), h * 0.16, h * 0.14, a, soft: 0.04)]
        case "bico": add(.cone, front(face.x, face.y - h * 0.28) + P3(0, 0, h * 0.22), P3(h * 0.30, h * 0.36, 0.006), P3(1, 0.62, 0.10), soft: 0.01, tilt: P3(1.62, 0, 0), stuff: 1)
        case "juba": let c = P3(face.x, face.y, front(face.x, face.y).z - h * 1.15); for i in 0..<14 { let g = Float(i) / 14 * 2 * .pi; add(.ball, c + P3(sin(g) * h * 1.35, cos(g) * h * 1.25, 0), P3(h * 0.40, h * 0.52, h * 0.38), b, soft: 0.03, tilt: P3(0, 0, -g), stuff: 6) }
        case "coroa": let q = lid(top.x, top.z); crown(q - P3(0, 0.02, 0), max(0.07, topR * 0.72), P3(1, 0.78, 0.18), P3(0.9, 0.1, 0.2))
        case "cartola": let q = lid(top.x, top.z); hat(q - P3(0, 0.015, 0), max(0.07, topR * 0.68), k, P3(0.75, 0.10, 0.16))
        case "oculos": var l: [Prim] = []; let r = h * 0.40, z = max(front(face.x + h * 0.46, face.y).z, front(face.x, face.y).z) + h * 0.10; for s: Float in [1, -1] { let c = P3(face.x + s * h * 0.47, face.y, z); l += [Self.make(.ring, c, P3(r, h * 0.05, 0), k, soft: 0.004, stuff: 1), Self.bone(c + P3(r * s, 0, 0), c + P3(r * 1.25 * s, 0, -h * 0.9), h * 0.045, h * 0.04, k, soft: 0.004, stuff: 1)] }; l.append(Self.bone(P3(face.x - h * 0.10, face.y + h * 0.05, z), P3(face.x + h * 0.10, face.y + h * 0.05, z), h * 0.045, h * 0.045, k, stuff: 1)); limbs.append(Limb(kind: .mouth, pivot: P3(face.x, face.y, z), prims: l))
        case "capa": let y0 = side.y + 0.08, z = back.z - 0.05; var l: [Prim] = []; for i in 0..<4 { let t = Float(i) / 3; l.append(Self.make(.box, P3(0, y0 - t * y0 * 0.72, z - t * 0.10 - 0.02), P3(side.x * (0.75 + 0.45 * t), y0 * 0.17, 0.014), P3(0.85, 0.08, 0.14), soft: 0.09, tilt: P3(0.14, 0, 0))) }; limbs.append(Limb(kind: .tail, pivot: P3(0, y0, z), prims: l))
        case "bigode": var l: [Prim] = []; for s: Float in [1, -1] { let o = front(face.x + s * h * 0.05, face.y - h * 0.42), m = front(face.x + s * h * 0.42, face.y - h * 0.50), e = m + P3(h * 0.26 * s, h * 0.16, 0.0); l += [Self.bone(o, m, h * 0.11, h * 0.09, k, soft: 0.02), Self.bone(m, e, h * 0.09, 0.006, k, soft: 0.02)] }; limbs.append(Limb(kind: .mouth, pivot: front(face.x, face.y - h * 0.45), prims: l))
        case "gravata": let y = face.y - h * 1.35, o = front(face.x, y); add(.ball, o, P3(h * 0.12, h * 0.11, h * 0.10), P3(0.85, 0.08, 0.14), soft: 0.004); for s: Float in [1, -1] { add(.cone, o + P3(h * 0.27 * s, 0, 0), P3(h * 0.24, h * 0.17, h * 0.06), P3(0.85, 0.08, 0.14), soft: 0.01, tilt: P3(0, 0, .pi / 2 * s)) }
        default: break
        }
    }
    /// Sobe tudo para caber pernas ou rodas.
    private mutating func lift(_ h: Float) {
        let d = P3(0, h, 0); for i in prims.indices { prims[i].c += d }; for i in limbs.indices { limbs[i].pivot += d; for j in limbs[i].prims.indices { limbs[i].prims[j].c += d } }; for i in eyes.indices { eyes[i].p += d }
        top += d; face.y += h; side += d; back += d; hip += d; if let q = dial { dial = (q.p + d, q.r) }; if let f = fire { fire = f + d }
    }
}

/// Malha lisa em volta das formas.
enum Skin {
    static func mesh(_ prims: [Prim], stuff: Float, detail n: Int, origin: P3 = P3(0, 0, 0)) -> [SceneVertex] {
        let solid = prims.filter { !$0.cut }, cuts = prims.filter { $0.cut }; guard !solid.isEmpty else { return [] }
        var lo = P3(repeating: 9), hi = P3(repeating: -9), reach = [Float]()
        for p in solid { let r: Float = p.k == .ring ? p.r.x + p.r.y : p.k == .pill ? p.r.y + max(p.r.x, p.r.z) : p.k == .star ? p.r.x : p.k == .ball ? max(p.r.x, max(p.r.y, p.r.z)) : simd_length(p.r); reach.append(r)
            // caixa justa em volta da forma girada
            let m = simd_float3x3(p.q), e: P3 = p.k == .ring || p.k == .star ? P3(r, r, p.k == .ring ? p.r.y : p.r.z) : p.k == .pill ? P3(max(p.r.x, p.r.z), p.r.y + max(p.r.x, p.r.z), max(p.r.x, p.r.z)) : p.k == .cone ? P3(p.r.x, p.r.y, p.r.x) + 0.01 : p.k == .rod ? P3(p.r.x, p.r.y, p.r.z) : p.r * (p.k == .heart ? 1.25 : 1)
            let h = simd_abs(m.columns.0) * e.x + simd_abs(m.columns.1) * e.y + simd_abs(m.columns.2) * e.z; lo = simd_min(lo, p.c - h); hi = simd_max(hi, p.c + h) }
        let size = hi - lo, s = max(size.x, max(size.y, size.z)) / Float(n); lo -= P3(repeating: s * 2); hi += P3(repeating: s * 2)
        let N = SIMD3<Int>(Int((hi.x - lo.x) / s) + 2, Int((hi.y - lo.y) / s) + 2, Int((hi.z - lo.z) / s) + 2), nx = N.x, ny = N.y, nz = N.z
        func field(_ p: P3) -> Float { Mold.field(solid, p) }
        func full(_ p: P3) -> Float { var d = field(p); for c in cuts { d = max(d, -c.dist(p)) }; return d }
        // primeiro por blocos: longe da superfície não precisa olhar ponto por ponto
        var g = [Float](repeating: 1, count: nx * ny * nz); let B = 6, half = Float(B) * s * 0.5, far = half * 1.75 + 0.05
        var k = 0; while k < nz { var j = 0; while j < ny { var i = 0; while i < nx {
            let c = lo + (P3(Float(i), Float(j), Float(k)) + Float(B) * 0.5) * s
            let near = solid.indices.filter { simd_length(solid[$0].c - c) < reach[$0] + far + solid[$0].soft }, some = near.map { solid[$0] }, d = some.isEmpty ? far : Mold.field(some, c)
            let cutNear = cuts.filter { $0.dist(c) < far * 1.5 }
            if abs(d) > far * 1.6, cutNear.isEmpty { let v: Float = d > 0 ? 1 : -1; if v < 0 { for z in k..<min(nz, k + B) { for y in j..<min(ny, j + B) { for x in i..<min(nx, i + B) { g[(z * ny + y) * nx + x] = v } } } } }
            else if !some.isEmpty { for z in k..<min(nz, k + B) { for y in j..<min(ny, j + B) { for x in i..<min(nx, i + B) { let p = lo + P3(Float(x), Float(y), Float(z)) * s; var v = Mold.field(some, p); for q in cutNear { v = max(v, -q.dist(p)) }; g[(z * ny + y) * nx + x] = v } } } }
            i += B }; j += B }; k += B }
        var id = [Int32](repeating: -1, count: g.count), pts: [P3] = []
        for z in 0..<(nz - 1) { for y in 0..<(ny - 1) { for x in 0..<(nx - 1) {
            let o = (z * ny + y) * nx + x; var mask = 0, sum = P3(0, 0, 0), n: Float = 0
            func v(_ i: Int) -> Float { g[o + (i & 1) + ((i >> 1) & 1) * nx + ((i >> 2) & 1) * nx * ny] }
            for i in 0..<8 where v(i) < 0 { mask |= 1 << i }
            if mask == 0 || mask == 255 { continue }
            for (a, b) in edges where (mask >> a) & 1 != (mask >> b) & 1 { let t = v(a) / (v(a) - v(b)), p = corner(a), q = corner(b); sum += p + (q - p) * t; n += 1 }
            id[o] = Int32(pts.count); pts.append(lo + (P3(Float(x), Float(y), Float(z)) + sum / n) * s)
        } } }
        let e = s * 0.6
        let verts = pts.map { p0 -> SceneVertex in
            var p = p0; let near = solid.indices.filter { simd_length(solid[$0].c - p) < reach[$0] + s * 3 + solid[$0].soft }.map { solid[$0] }, l = near.isEmpty ? solid : near
            func f(_ q: P3) -> Float { var d = Mold.field(l, q); for c in cuts { d = max(d, -c.dist(q)) }; return d }
            func grad(_ q: P3) -> P3 { let v = P3(f(q + P3(e, 0, 0)) - f(q - P3(e, 0, 0)), f(q + P3(0, e, 0)) - f(q - P3(0, e, 0)), f(q + P3(0, 0, e)) - f(q - P3(0, 0, e))), m = simd_length(v); return m > 1e-7 ? v / m : P3(0, 1, 0) }
            var n = grad(p); p -= n * max(-s * 0.4, min(s * 0.4, f(p))); n = grad(p)
            // cor da forma mais perto; na emenda macia, mistura
            var col = P3(0, 0, 0), w: Float = 0, best: Float = 9, mat = stuff; for q in l { let d = q.dist(p); let sharp = max(0.004, q.soft * 0.16), k = exp(-max(-0.01, d) / sharp); col += q.col * k; w += k; if d < best { best = d; mat = q.stuff < 0 ? stuff : q.stuff } }
            // canto escondido fica mais escuro
            let open = max(0.45, min(1, 0.5 + 0.5 * f(p + n * 0.07) / 0.07))
            return SceneVertex(p: SIMD4(p - origin, 1), n: SIMD4(n, 0), c: SIMD4(w > 1e-6 ? col / w : P3(1, 1, 1), 0.35), u: SIMD4(1, mat, 28, open))
        }
        var o: [SceneVertex] = []; o.reserveCapacity(pts.count * 6)
        func quad(_ a: Int32, _ b: Int32, _ c: Int32, _ d: Int32, _ flip: Bool) { guard a >= 0, b >= 0, c >= 0, d >= 0 else { return }; let A = verts[Int(a)], B = verts[Int(b)], C = verts[Int(c)], D = verts[Int(d)]; o += flip ? [A, C, B, A, D, C] : [A, B, C, A, C, D] }
        for z in 1..<(nz - 1) { for y in 1..<(ny - 1) { for x in 1..<(nx - 1) { let i = (z * ny + y) * nx + x, v = g[i] < 0
            if (g[i + 1] < 0) != v { quad(id[i], id[i - nx], id[i - nx - nx * ny], id[i - nx * ny], v) }
            if (g[i + nx] < 0) != v { quad(id[i], id[i - nx * ny], id[i - 1 - nx * ny], id[i - 1], v) }
            if (g[i + nx * ny] < 0) != v { quad(id[i], id[i - 1], id[i - 1 - nx], id[i - nx], v) } } } }
        return o
    }
    private static let edges = [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7)]
    private static func corner(_ i: Int) -> P3 { P3(Float(i & 1), Float((i >> 1) & 1), Float((i >> 2) & 1)) }
}
