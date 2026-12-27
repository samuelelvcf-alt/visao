import Foundation
import simd

/// Teclas do teclado de mesa, em pontos (x para a direita, y para baixo).
enum TableKeys {
    static let pitch: Float = 100, top: Float = 64, columns = 11
    static let size = SIMD2<Float>(1640, 580)
    /// Um passo de tecla tem 2,7 cm: maior que num teclado comum, para o dedo acertar.
    static let meters: Float = 0.00027
    struct Key { var id: String; var x: Float, y: Float, w: Float, h: Float }
    static let pad = Key(id: "mouse", x: 1130, y: 70, w: 500, h: 490)
    static let all: [Key] = {
        var o: [Key] = []
        func line(_ s: String) -> [(String, Float)] { var l: [(String, Float)] = []; for c in s { l.append((String(c), 1)) }; return l }
        var rows: [[(String, Float)]] = [line("1234567890"), line("qwertyuiop´"), line("asdfghjklç~"), [], []]
        rows[0].append(("apagar", 1))
        rows[3].append(("maiuscula", 1)); rows[3] += line("zxcvbnm,.?")
        rows[4] = [("fechar", 1.5), ("@", 1), ("espaco", 5), ("-", 1), ("enter", 2.5)]
        for (r, row) in rows.enumerated() { var x: Float = 0; for (id, w) in row { o.append(Key(id: id, x: x + 5, y: top + Float(r) * pitch + 5, w: w * pitch - 10, h: pitch - 10)); x += w * pitch } }
        return o
    }()
    /// Tecla debaixo do ponto, aceitando errar por pouco.
    static func key(at p: SIMD2<Float>) -> Key? {
        func away(_ k: Key) -> Float { simd_length(SIMD2(max(k.x - p.x, max(0, p.x - k.x - k.w)), max(k.y - p.y, max(0, p.y - k.y - k.h)))) }
        return ([pad] + all).map { ($0, away($0)) }.filter { $0.1 < 26 }.min { $0.1 < $1.1 }?.0
    }
    private static let marks: [String: [String: String]] = [
        "´": ["a": "á", "e": "é", "i": "í", "o": "ó", "u": "ú"], "`": ["a": "à"],
        "~": ["a": "ã", "o": "õ", "n": "ñ"], "^": ["a": "â", "e": "ê", "o": "ô"]
    ]
    static func join(_ mark: String, _ c: String) -> String { marks[mark]?[c] ?? (c == " " ? mark : mark + c) }
}

/// Descobre quando um dedo bate na mesa só com a câmera: o dedo levanta, desce rápido e para.
struct TapFinder {
    private var past: [(y: Float, t: Double)] = []
    private var quiet = 0.0, raw: Float = 0
    private(set) var speed: Float = 0
    mutating func reset() { past = []; speed = 0 }
    /// y = quanto a ponta está à frente do nó do dedo, na mesa (levantar o dedo aumenta). Devolve quanto desceu.
    mutating func update(_ now: Float, at t: Double) -> Float? {
        guard let l = past.last, t > l.t, t - l.t < 0.2 else { if past.last.map({ t - $0.t >= 0.2 }) ?? true { past = [(now, t)]; raw = now }; return nil }
        // meio quadro de média: tira o tremor sem atrasar
        let y = (now + raw) / 2; raw = now
        let v = (y - l.y) / Float(t - l.t)
        past.append((y, t)); past.removeAll { t - $0.t > 0.34 }
        speed = v
        guard t > quiet, let top = past.max(by: { $0.y < $1.y }) else { return nil }
        let fell = top.y - y
        // velocidade máxima na descida
        var fast: Float = 0
        for (a, b) in zip(past, past.dropFirst()) where a.t >= top.t { fast = max(fast, (a.y - b.y) / Float(b.t - a.t)) }
        guard fell > 0.0105, fell < 0.075, fast > 0.10, -v < fast * 0.35 else { return nil }
        quiet = t + 0.15; past = [(y, t)]
        return fell
    }
}

/// As duas mãos sobre a mesa: em cada quadro, quais dedos bateram e onde.
struct TypingHands {
    /// Pontas (polegar, indicador, médio, anelar, mínimo) e nós dos dedos, já em pontos do teclado.
    struct Hand { var tips: [SIMD2<Float>?]; var knuckles: [SIMD2<Float>?]; var center: SIMD2<Float> }
    private struct Slot { var center: SIMD2<Float>; var seen: Double; var fingers: [TapFinder]; var last = -1.0; var most: Float = 0, at = SIMD2<Float>(0, 0), finger = -1, since = 0.0 }
    private var slots: [Slot] = []

    struct Tap { var at: SIMD2<Float>, finger: Int }
    mutating func update(_ hands: [Hand], at t: Double) -> [Tap] {
        slots.removeAll { t - $0.seen > 0.35 }
        var out: [Tap] = [], used = Set<Int>()
        for h in hands {
            var k = -1, close: Float = 420
            for i in slots.indices where !used.contains(i) { let d: Float = simd_length(slots[i].center - h.center); if d < close { close = d; k = i } }
            if k < 0 { slots.append(Slot(center: h.center, seen: t, fingers: [TapFinder](repeating: TapFinder(), count: 5))); k = slots.count - 1 }
            used.insert(k); slots[k].center = h.center; slots[k].seen = t
            for f in 0..<5 {
                guard let a = h.tips[f], let b = h.knuckles[f] else { slots[k].fingers[f].reset(); continue }
                // y do teclado cresce para baixo; "à frente" é o contrário
                let ahead: Float = (b.y - a.y) * TableKeys.meters
                guard let d = slots[k].fingers[f].update(ahead, at: t), t - slots[k].last > 0.12 else { continue }
                if slots[k].finger < 0 { slots[k].since = t; slots[k].most = 0 }
                if d > slots[k].most { slots[k].most = d; slots[k].finger = f; slots[k].at = a }
            }
            // os dedos vizinhos mexem junto: espera um instante e vale só o que desceu mais
            if slots[k].finger >= 0, t - slots[k].since > 0.045 {
                out.append(Tap(at: slots[k].at, finger: slots[k].finger))
                slots[k].finger = -1; slots[k].last = t
                for f in 0..<5 { slots[k].fingers[f].reset() }
            }
        }
        return out
    }
}

/// O tempo lá fora: chuva, raios e ondas.
struct Weather {
    var rain: Float = 0, storm: Float = 0, waves: Float = 0.4
    private(set) var flash: Float = 0, age: Float = 9, turn: Float = 0, seed: Float = 1
    private var wait: Float = 3, sound: Float = -1
    mutating func set(env: Int) {
        (rain, storm, waves) = env == 9 ? (0.6, 0.6, 0.6) : (0, 0, 0.45)
        age = 9; flash = 0; sound = -1; wait = env == 9 ? 1.6 : 5
    }
    /// ahead = para onde a pessoa olha, para o raio cair onde ela veja.
    mutating func strike(ahead: Float) {
        turn = ahead + Float.random(in: -0.6...0.6); seed = Float.random(in: 1...60); age = 0
        sound = Float.random(in: 0.35...1.4)
        // nunca pisca rápido demais
        wait = 2.6 + (1 - storm) * 14 * Float.random(in: 0.5...1) + Float.random(in: 0...3)
    }
    /// true = hora do trovão.
    mutating func update(_ dt: Float, ahead: Float) -> Bool {
        age += dt; wait -= dt
        if storm < 0.03 { wait = max(wait, 1.2) } else if wait <= 0 { strike(ahead: ahead) }
        let second = age - 0.24
        flash = age > 1.2 ? 0 : min(1, age / 0.03) * exp(-age * 7) + 0.75 * exp(-second * second * 260)
        guard sound >= 0 else { return false }
        sound -= dt
        return sound < 0
    }
    func data(floor: Float) -> [SIMD4<Float>] { [SIMD4(rain, storm, waves, flash), SIMD4(turn, age, seed, floor)] }
}
