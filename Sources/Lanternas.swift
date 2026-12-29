import Foundation
import simd

/// Uma música inventada pelo app: nada de gravação dos outros.
struct Tune {
    var name: String, bpm: Double, root: Int, seed: UInt64, chords: [Int], minor: Bool, bars = 28
    static let all = [
        Tune(name: "Festa no Quintal", bpm: 100, root: 57, seed: 11, chords: [0, 5, 3, 4], minor: false),
        Tune(name: "Chuva de Prata", bpm: 112, root: 54, seed: 29, chords: [0, 3, 5, 4], minor: true),
        Tune(name: "Cometa Azul", bpm: 124, root: 52, seed: 47, chords: [0, 5, 2, 6], minor: true, bars: 32),
        Tune(name: "Trem da Madrugada", bpm: 136, root: 55, seed: 83, chords: [0, 2, 5, 4], minor: false, bars: 36)
    ]
    enum Voice { case kick, clap, shaker, bass, pluck, bell, pad }
    struct Sound { var t: Double, voice: Voice, key: Int = 0, level: Double, long: Double = 0.3 }
    struct Note { var t: Double, kind: Int, side: Int, x: Float, y: Float, angle: Float }
    var beat: Double { 60 / bpm }
    var length: Double { Double(bars) * 4 * beat + 2.5 }

    private struct Dice { var s: UInt64; mutating func roll() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(1 << 31) }; mutating func pick(_ n: Int) -> Int { min(n - 1, Int(roll() * Double(n))) } }
    private func key(_ step: Int, _ octave: Int = 0) -> Int {
        let s = minor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11], o = Int((Double(step) / 7).rounded(.down))
        return root + s[step - o * 7] + 12 * (o + octave)
    }
    /// Compõe tudo: o que toca e as lanternas. nível 0, 1 ou 2.
    func compose(level: Int) -> (sounds: [Sound], notes: [Note]) {
        var d = Dice(s: seed), out: [Sound] = [], tune: [(t: Double, step: Int, bar: Int)] = []
        // duas ideias de melodia, de dois compassos cada, que voltam e mudam um pouco
        func idea() -> [(Int, Int)] {
            var o: [(Int, Int)] = [], at = 0, s = d.pick(5)
            while at < 16 { o.append((at, s)); at += [1, 2, 2, 2, 3, 4][d.pick(6)]; s = max(-1, min(8, s + [-2, -1, -1, 1, 1, 2, 3][d.pick(7)])) }
            return o
        }
        let a = idea(), b = idea()
        for bar in 0..<bars {
            let at = Double(bar) * 4 * beat, c = chords[bar % 4], part = bar / 4, soft = part == 0 || bar >= bars - 2, high = part % 3 == 2
            for k in 0..<3 { out.append(Sound(t: at, voice: .pad, key: key(c + k * 2), level: high ? 0.10 : 0.075, long: 4 * beat)) }
            for q in 0..<4 {
                let t = at + Double(q) * beat
                if !soft || q == 0 { out.append(Sound(t: t, voice: .kick, level: 0.62)) }
                if !soft, q % 2 == 1 { out.append(Sound(t: t, voice: .clap, level: 0.30)) }
                if bar > 1 { out.append(Sound(t: t + beat / 2, voice: .shaker, level: 0.10)); if high { out.append(Sound(t: t + beat / 4, voice: .shaker, level: 0.05)); out.append(Sound(t: t + beat * 0.75, voice: .shaker, level: 0.05)) } }
                if !soft { out.append(Sound(t: t + (q == 3 ? beat / 2 : 0), voice: .bass, key: key(c + (q == 2 ? 4 : 0), -1), level: 0.36, long: beat * 0.8)) }
            }
            if bar % 2 == 0, bar < bars - 1 {
                for (p, s) in part % 2 == 0 ? a : b {
                    var step = s; if part > 2, d.roll() < 0.22 { step += d.pick(3) - 1 }
                    let b2 = bar + p / 8, near = chords[b2 % 4]
                    // nos tempos fortes, a nota mais próxima do acorde
                    if p % 4 == 0 { step = (-3...10).filter { let r = (($0 - near) % 7 + 7) % 7; return r == 0 || r == 2 || r == 4 }.min { abs($0 - step) < abs($1 - step) } ?? step }
                    let t = at + Double(p) * beat / 2
                    tune.append((t, step, b2)); out.append(Sound(t: t, voice: high ? .bell : .pluck, key: key(step, 1), level: high ? 0.26 : 0.34, long: 0.9))
                }
            }
        }
        let end = Double(bars) * 4 * beat
        for k in 0..<4 { out.append(Sound(t: end, voice: .bell, key: key(k * 2, 1), level: 0.18, long: 2)) }
        // lanternas em cima da melodia, com respiro conforme o nível
        let rest = [0.62, 0.44, 0.30][level]; var notes: [Note] = [], last = -9.0, side = 1, seen = [-9.0, -9.0], flip: [Float] = [1, 1]
        // nos níveis mais altos, a batida também traz lanternas onde a melodia descansa
        if level > 0 { for bar in 2..<(bars - 2) { for q in 0..<4 where level == 2 || q % 2 == 0 { let t = (Double(bar) * 4 + Double(q)) * beat; if !tune.contains(where: { abs($0.t - t) < rest * 0.98 }) { tune.append((t, 2 + q, bar)) } } }; tune.sort { $0.t < $1.t } }
        for m in tune where m.t > 3.2 {
            guard m.t - last > rest - 0.01 else { continue }
            let part = m.bar / 4
            side = d.roll() < 0.82 ? 1 - side : side
            if m.t - seen[side] < rest * 1.4 { side = 1 - side }
            let out: Float = side == 0 ? -1 : 1, cross = level == 2 && d.roll() < 0.15
            let x = out * (cross ? -0.05 : 0.11 + 0.13 * Float(d.roll())), y = max(-0.20, min(0.17, (Float(m.step) - 3.5) * 0.052))
            if part % 3 == 2, d.roll() < (level == 0 ? 0.35 : 0.5) { notes.append(Note(t: m.t, kind: 1, side: side, x: x, y: y, angle: 0)) } else {
                let r = d.pick(level == 0 ? 3 : 5), g: Float = [Float.pi / 2, .pi / 2, 0, .pi / 4, -.pi / 4][r]
                notes.append(Note(t: m.t, kind: 0, side: side, x: x, y: y, angle: g)); flip[side] = -flip[side]
            }
            if level > 0, part > 1, d.roll() < 0.07 * Double(level) { notes.append(Note(t: m.t, kind: 2, side: 1 - side, x: -out * 0.30, y: y > 0 ? -0.12 : 0.12, angle: 0)) }
            last = m.t; seen[side] = m.t
        }
        return (out.sorted { $0.t < $1.t }, notes)
    }
    /// Transforma em som (22 050 amostras por segundo).
    static func render(_ list: [Sound], length: Double, rate: Double = 22050) -> [Float] {
        var o = [Float](repeating: 0, count: Int(length * rate)), noise: UInt32 = 77
        func hiss() -> Double { noise = noise &* 1664525 &+ 1013904223; return Double(noise >> 8) / Double(1 << 23) - 1 }
        for s in list {
            let hz = 440 * pow(2, Double(s.key - 69) / 12), w = 2 * Double.pi * hz / rate, first = Int(s.t * rate)
            let sec: Double = [.kick: 0.28, .clap: 0.16, .shaker: 0.07][s.voice] ?? s.long + 0.25, n = min(Int(sec * rate), o.count - first)
            guard n > 0 else { continue }
            var low = 0.0, turn = 0.0
            for i in 0..<n {
                let t = Double(i) / rate, x = w * Double(i), end = min(1, Double(n - i) / 300)
                var v = 0.0
                switch s.voice {
                case .kick: turn += 2 * Double.pi * (46 + 95 * exp(-t * 32)) / rate; v = sin(turn) * exp(-t * 13)
                case .clap: let h = hiss(); low += (h - low) * 0.45; v = (h - low) * exp(-t * 30) * 1.3 + sin(2 * .pi * 190 * t) * exp(-t * 34) * 0.4
                case .shaker: let h = hiss(); low += (h - low) * 0.7; v = (h - low) * sin(min(1, t / 0.07) * .pi) * 1.4
                case .bass: v = (sin(x) + 0.35 * sin(2 * x) + 0.12 * sin(3 * x)) * min(1, t * 120) * exp(-t * 2.2) * min(1, max(0, (s.long + 0.1 - t) * 12))
                case .pluck: v = (sin(x) * exp(-t * 4.5) + 0.35 * sin(2 * x) * exp(-t * 9) + 0.25 * sin(5.4 * x) * exp(-t * 26)) * min(1, t * 700)
                case .bell: v = (sin(x) * exp(-t * 3) + 0.4 * sin(2.76 * x) * exp(-t * 6) + 0.2 * sin(5.4 * x) * exp(-t * 11)) * min(1, t * 700)
                case .pad: v = (sin(x * 1.002) + sin(x * 0.998) + 0.4 * sin(2 * x)) * 0.5 * min(1, t * 3) * min(1, max(0, (s.long + 0.2 - t) * 4))
                }
                o[first + i] += Float(v * s.level * end)
            }
        }
        // segura os picos sem estourar
        for i in o.indices { let v = o[i]; o[i] = v / (1 + abs(v) * 0.55) }
        return o
    }
}

/// Quem toca a música do jogo.
protocol Tape: AnyObject { func load(_ t: Tune, _ s: [Tune.Sound]); var ready: Bool { get }; func play(); func stop(); var now: Double? { get } }

/// Lanternas no Ritmo: elas saem do portão da lua no compasso, e as folhas de luz cortam.
final class LanternGame: SceneArena, Buttoned, PadArena {
    let id: Float = 42
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = [], buzz: [(Int, Float)] = [], pad = PadState()
    var wallRay: ((P3, P3) -> (p: P3, n: P3)?)?
    var tape: Tape?
    private(set) var time: Float = 0
    enum Stage { case choose, load, count, play, done }
    private(set) var stage = Stage.choose
    var playing: Bool { stage == .play || stage == .count || stage == .load }
    private(set) var tune = 0, level = UserDefaults.standard.integer(forKey: "lanternas.nivel")
    struct Live { var n: Tune.Note, done = false, gone: Float = -1, cut: Float = 0 }
    private(set) var live: [Live] = []
    private var next = 0, notes: [Tune.Note] = [], now = 0.0, wands = WandPair(), smoke = Smoke(), bits: [Bit] = [], pulse: Float = 0
    private(set) var points = 0, combo = 0, best = 0, hits = 0, total = 0
    private var text = "Escolha a música e toque em COMEÇAR", textTime: Float = 99
    struct Bit { var p: P3, v: P3, q: simd_quatf, w: P3, tint: P3, life: Float }
    static let tints = [P3(1.0, 0.36, 0.03), P3(0.03, 0.66, 0.44)], lead = 1.9, near: Float = 0.80
    private func say(_ s: String, _ t: Float = 1.2) { text = s; textTime = t }
    private var recordKey: String { "lanternas.\(tune).\(level)" }

    var buttons: [ArenaButton] {
        if playing { return [ArenaButton(symbol: "stop.fill", title: { "Parar" }) { [weak self] in self?.end(early: true) }] }
        return [ArenaButton(symbol: "play.fill", title: { "COMEÇAR" }, big: true) { [weak self] in self?.start() },
                ArenaButton(symbol: "music.note", title: { [weak self] in Tune.all[self?.tune ?? 0].name }) { [weak self] in if let g = self { g.tune = (g.tune + 1) % Tune.all.count; g.stage = .choose } },
                ArenaButton(symbol: "speedometer", title: { [weak self] in ["Calmo", "Animado", "Festa"][self?.level ?? 0] }) { [weak self] in if let g = self { g.level = (g.level + 1) % 3; UserDefaults.standard.set(g.level, forKey: "lanternas.nivel"); g.stage = .choose } }]
    }
    func start() {
        guard !playing else { return }
        let t = Tune.all[tune], c = t.compose(level: level)
        notes = c.notes; total = notes.filter { $0.kind < 2 }.count; next = 0; live = []; points = 0; combo = 0; best = 0; hits = 0
        now = -3; stage = tape == nil ? .count : .load; say("Afinando…", 9); tape?.load(t, c.sounds)
    }
    func end(early: Bool) {
        tape?.stop(); live = []; stage = .done
        let old = UserDefaults.standard.integer(forKey: recordKey)
        if early { say("Parou. \(points) pontos", 99); return }
        let k = Float(hits) / Float(max(1, total)), stars = String(repeating: "★", count: k > 0.92 ? 5 : k > 0.8 ? 4 : k > 0.62 ? 3 : k > 0.4 ? 2 : 1)
        if points > old { UserDefaults.standard.set(points, forKey: recordKey) }
        say("\(stars)  \(Int(k * 100))% · \(points) pontos" + (points > old ? " · recorde!" : ""), 99); events.append("sino")
    }
    func leave() { tape?.stop() }

    /// Lugar de uma lanterna quando faltam k segundos para a batida.
    static func spot(_ n: Tune.Note, _ k: Double) -> P3 {
        let f = Float(k), far = max(0, f), bow = far * far * 0.10
        return P3(n.x * near + (n.x < 0 ? -1 : 1) * bow * sin(min(1, far / 1.9) * .pi) * 2.2, (n.y - 0.04) * near + 0.10 * bow, -near - f * (far > 0 ? 2.1 : 1.2))
    }
    func update(dt: Float, eye: P3, hands: [GameHand]) {
        time += dt; textTime -= dt; pulse = max(0, pulse - dt * 3); smoke.update(dt); wands.update(hands, pad: pad, eye: eye, dt: dt)
        if textTime < 0 { text = "" }
        for i in bits.indices { bits[i].v.y -= 3 * dt; bits[i].p += bits[i].v * dt; bits[i].q = spin(bits[i].q, bits[i].w, dt); bits[i].life -= dt }
        bits.removeAll { $0.life <= 0 || $0.p.y < -floor }
        switch stage {
        case .choose, .done: return
        case .load: if tape?.ready ?? true { stage = .count; now = -3 }; return
        case .count:
            let was = Int((-now).rounded(.up)); now += Double(dt); let n = Int((-now).rounded(.up))
            if n != was, n > 0 { events.append("toque"); say("\(n)…", 1) }
            if now >= 0 { now = 0; stage = .play; tape?.play(); say("Vai!") }
        case .play:
            now += Double(dt)
            // o relógio é a música: assim nunca sai do compasso
            if let t = tape?.now { let e = t - now; now += abs(e) > 0.12 ? e : e * 0.12 }
        }
        while next < notes.count, notes[next].t - now < Self.lead { live.append(Live(n: notes[next])); next += 1 }
        let b = Tune.all[tune].beat; if stage == .play, (now / b).rounded(.down) != ((now - Double(dt)) / b).rounded(.down) { pulse = 1 }
        for i in live.indices {
            if live[i].done { live[i].gone += dt; continue }
            let n = live[i].n, k = n.t - now, p = Self.spot(n, k)
            if k < -0.30 {
                live[i].done = true; live[i].gone = 9
                if n.kind < 2 { if combo > 9 { say("Quebrou a sequência") }; combo = 0 }
                continue
            }
            guard k < 0.26 else { continue }
            for h in 0..<2 {
                if n.kind == 1 {
                    // vaga-lume: apertar o gatilho com a folha perto dele
                    let a = wands.w[h], q = WandPair.flat(p, eye), t = WandPair.flat(a.base + a.dir * wands.length * 0.7, eye), g = WandPair.flat(a.base, eye)
                    if a.on, a.began || (a.fire && abs(k) < 0.05), min(simd_length(q - t), simd_length(q - g)) < 0.30 { score(i, h, p, good: true, k: k); break }
                    continue
                }
                guard let c = wands.cuts(h, p, radius: n.kind == 2 ? 0.085 : 0.150, eye: eye) else { continue }
                if n.kind == 2 {
                    live[i].done = true; live[i].gone = 9; combo = 0; points = max(0, points - 50); say("Ai, espinho!"); events.append("soco"); buzz.append((h, 1))
                    smoke.burst(p, 8, speed: 0.6, size: 0.05, life: 0.5, tint: P3(0.25, 0.08, 0.30)); break
                }
                let line = abs(c.dir.x * cos(n.angle) + c.dir.y * sin(n.angle))
                live[i].cut = atan2(c.dir.y, c.dir.x); score(i, h, p, good: line > 0.72, k: k); break
            }
        }
        live.removeAll { $0.done && $0.gone > 0.5 }
        if stage == .play, now > Tune.all[tune].length - 1 { end(early: false) }
    }
    private func score(_ i: Int, _ hand: Int, _ p: P3, good: Bool, k: Double) {
        let n = live[i].n, right = hand == n.side
        live[i].done = true; live[i].gone = 9
        combo += 1; best = max(best, combo); hits += 1
        let base = (good ? 100 : 50) + (abs(k) < 0.09 ? 50 : 0), bonus = 1 + min(3, combo / 10)
        points += (right ? base : base / 2) * bonus
        if combo % 10 == 0 { say("\(combo) seguidas! ×\(1 + min(3, combo / 10))"); events.append("ponto") } else { say(!right ? "Troque de mão: vale o dobro" : good && abs(k) < 0.09 ? "Perfeito!" : good ? "Boa!" : "Siga a faixa clara", 0.8) }
        events.append(n.kind == 1 ? "clique" : "corte"); buzz.append((hand, good ? 0.8 : 0.45))
        let c = Self.tints[n.side], a = live[i].cut, side = P3(-sin(a), cos(a), 0)
        if n.kind == 0 { for s in [Float(-1), 1] { bits.append(Bit(p: p + side * 0.035 * s, v: side * 0.9 * s + P3(cos(a) * 0.5, sin(a) * 0.5 + 0.5, -0.4), q: turn(P3(0, 1, 0), to: side * s), w: rnd3(5), tint: c, life: 0.9)) } }
        for _ in 0..<(good ? 10 : 5) { smoke.add(p + rnd3(0.04), rnd3(0.9), size: 0.030, grow: 0.03, life: uni(0.25, 0.55), heat: 0, tint: c * 1.2, alpha: 0.8) }
    }
    var score: (left: String, right: String, message: String) {
        playing ? ("\(points)", combo > 1 ? "\(combo) seguidas  ×\(1 + min(3, combo / 10))" : "", text) : (Tune.all[tune].name, "recorde \(UserDefaults.standard.integer(forKey: recordKey))", text)
    }
    var look: SceneLook { var l = SceneLook(); l.center = P3(0, -0.4, -1.8); l.radius = 2.4; l.shadow = 0.35; return l }
    func items(eye: P3) -> [Item] {
        var o: [Item] = []
        // portão da lua: um anel de pedras com luz por dentro
        let gate = P3(0, -0.02, -Self.near - Float(Self.lead) * 2.1), glow = 0.25 + 0.75 * pulse
        for i in 0..<20 {
            let a = Float(i) / 20 * 2 * .pi, r: Float = 0.86, q = simd_quatf(angle: a, axis: P3(0, 0, 1))
            o.append(Item(shape: .rock, p: gate + P3(cos(a) * r, sin(a) * r, 0), q: q, s: P3(0.20, 0.31, 0.20), tint: SIMD4(0.34, 0.32, 0.50, 1)))
            if i % 2 == 0 { let s = 0.018 + 0.016 * glow; o.append(Item(shape: .glow, p: gate + P3(cos(a) * 0.74, sin(a) * 0.74, 0.06), s: P3(s, s, s), tint: SIMD4(Self.tints[i / 2 % 2], 1), shadow: false)) }
        }
        for l in live where !l.done {
            let k = l.n.t - now, p = Self.spot(l.n, k), age = Float(Self.lead - k), grow = min(1, age * 4), c = Self.tints[l.n.side], sway = 0.10 * sin(time * 2.4 + Float(l.n.t) * 3)
            let q = simd_quatf(angle: sway, axis: P3(0, 0, 1))
            switch l.n.kind {
            case 0:
                o.append(Item(shape: .lantern, p: p, q: q, s: P3(0.20, 0.20, 0.20) * grow, tint: SIMD4(c, 1), ext: SIMD4(0, 0, 0.16 + 0.22 * pulse, 0)))
                // a faixa clara mostra o sentido do corte
                let d = P3(cos(l.n.angle), sin(l.n.angle), 0)
                for j in -3...3 { let u = Float(j) * 0.030, z = 0.108 * (1 - (u / 0.108) * (u / 0.108) * 0.75).squareRoot(), s: Float = 0.021 - 0.0018 * Float(abs(j)); o.append(Item(shape: .glow, p: p + (d * u + P3(0, 0, z)) * grow, s: P3(s, s, s) * grow, tint: SIMD4(1, 0.98, 0.90, 1), shadow: false)) }
            case 1:
                let f = 0.045 * (1 + 0.25 * sin(time * 9 + Float(l.n.t))) * grow
                o.append(Item(shape: .glow, p: p, s: P3(f, f, f), tint: SIMD4(c * 0.4 + P3(0.6, 0.6, 0.5), 1), shadow: false))
                for s in [Float(-1), 1] { o.append(Item(shape: .leaf, p: p, q: simd_quatf(angle: s * (1.1 + 0.45 * sin(time * 30)), axis: P3(0, 0, 1)), s: P3(0.10, 0.12, 0.05) * grow, tint: SIMD4(c, 1), ext: SIMD4(0, 0, 0.5, 0))) }
                // anel que fecha na hora de apertar
                let r = 0.07 + 0.22 * Float(max(0, k)); for j in 0..<10 { let a = Float(j) * 0.2 * .pi; o.append(Item(shape: .glow, p: p + P3(cos(a) * r, sin(a) * r, 0), s: P3(0.011, 0.011, 0.011), tint: SIMD4(1, 1, 1, 1), shadow: false)) }
            default:
                let w = simd_quatf(angle: time * 2, axis: simd_normalize(P3(0.4, 1, 0.2)))
                o.append(Item(shape: .rock, p: p, q: w, s: P3(0.10, 0.10, 0.10) * grow, tint: SIMD4(0.10, 0.04, 0.14, 1)))
                for d in [P3(1, 0, 0), P3(-1, 0, 0), P3(0, 1, 0), P3(0, -1, 0), P3(0, 0, 1), P3(0, 0, -1), P3(0.6, 0.6, 0.5), P3(-0.6, 0.6, 0.5), P3(0.6, -0.6, 0.5), P3(-0.6, -0.6, 0.5)] { let e = w.act(simd_normalize(d)); o.append(Item(shape: .cone, p: p + e * 0.035 * grow, q: turn(P3(0, 1, 0), to: e), s: P3(0.032, 0.075, 0.032) * grow, tint: SIMD4(0.42, 0.10, 0.52, 1))) }
            }
        }
        for b in bits { let k = min(1, b.life * 3); o.append(Item(shape: .half, p: b.p, q: b.q, s: P3(0.19, 0.19, 0.19) * k, tint: SIMD4(b.tint, 1), ext: SIMD4(0, 0, 0.18, 0))) }
        o += wands.items(0, tint: Self.tints[0]) + wands.items(1, tint: Self.tints[1])
        return o + smoke.items(eye: eye)
    }
    /// Para as fotos e os testes.
    func skip(to t: Double) { stage = .play; now = t; while next < notes.count, notes[next].t < t - 0.2 { next += 1 } }
    var clockNow: Double { now }
    var chart: [Tune.Note] { notes }
}
