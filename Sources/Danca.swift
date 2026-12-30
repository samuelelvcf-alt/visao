import Foundation
import simd

/// A dança de uma música: pedaços das gravações emendados, cada um para um lado e depois para o outro. Sempre a mesma para a mesma música.
final class Choreo {
    struct Step { var clip: Int, from: Float, rate: Float, flip: Bool, at: Float, beats: Float, star = false; var end: Float { at + beats } }
    private(set) var steps: [Step] = []
    let beats: Float, cast: Cast
    private var seen: [Int: DancePose] = [:]
    /// Pedaços de 8 batidas de cada dança, do mais calmo ao mais forte.
    static func pieces(_ c: Cast, rate: Float) -> [(clip: Int, from: Int, power: Float)] {
        var o: [(clip: Int, from: Int, power: Float)] = []; let n = Int(8 * rate)
        for k in Cast.dances { var i = 2; while i + n + 2 < c.clips[k].beats.count { o.append((clip: k, from: i, power: c.clips[k].power[i..<(i + n)].reduce(0, +) / Float(n))); i += n } }
        return o.sorted { $0.power < $1.power }
    }
    /// level 0 leve, 1 animado, 2 fogo. bpm = batidas por minuto da dança.
    init(_ c: Cast, seed: UInt64, beats total: Float, bpm: Double, level: Int) {
        cast = c; beats = total
        var s = seed &* 0x9E3779B97F4A7C15 | 1
        func roll(_ n: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) % UInt64(max(1, n))) }
        // as gravações têm perto de 138 batidas: nas músicas lentas, dois movimentos por batida
        let rate: Float = bpm < 94 ? 2 : 1, all = Self.pieces(c, rate: rate), n = all.count
        let pool = level == 0 ? Array(all.prefix(n * 6 / 10)) : level == 1 ? all : Array(all.suffix(n * 6 / 10)), hot = Array(pool.suffix(pool.count / 2))
        var bag: [Int] = [], fire: [Int] = [], last = -1
        func take(_ strong: Bool) -> (clip: Int, from: Int, power: Float) {
            if strong { if fire.isEmpty { fire = Array(hot.indices) } } else if bag.isEmpty { bag = Array(pool.indices) }
            // evita dois pedaços seguidos da mesma gravação
            let from = strong ? fire : bag, src = strong ? hot : pool, ok = from.filter { src[$0].clip != last }, list = ok.isEmpty ? from : ok, g = list[roll(list.count)]
            if strong { fire.removeAll { $0 == g } } else { bag.removeAll { $0 == g } }
            last = src[g].clip; return src[g]
        }
        func part(_ strong: Bool) -> [Step] {
            var o: [Step] = []
            for _ in 0..<2 { let p = take(strong); for f in [false, true] { o.append(Step(clip: p.clip, from: Float(p.from), rate: rate, flip: f, at: 0, beats: 8)) } }
            return o
        }
        let chorus = part(true); var i = 0, at: Float = 0
        while at < total - 8 {
            // estrofe nova, refrão sempre igual, e uma comemoração de vez em quando
            var block = i % 2 == 1 ? chorus : part(false); if i % 4 == 3 { block[3] = Self.cheer(c, roll(3), 8) }
            for var q in block where at < total - 8 { q.at = at; steps.append(q); at += q.beats }
            i += 1
        }
        var end = Self.cheer(c, 0, max(8, total - at)); end.at = at; steps.append(end)
    }
    /// O pedaço em que as mãos vão mais alto.
    static func cheer(_ c: Cast, _ n: Int, _ beats: Float) -> Step {
        let k = Cast.cheers.lowerBound + n % Cast.cheers.count, b = c.clips[k].beats.count, len = min(Int(beats), b - 4)
        let high = (0..<b).map { i -> Float in let p = c.pose(c.body(k, c.clips[k].beats[i], flip: false)); return p.hand[0].y + p.hand[1].y }
        var best: (v: Float, i: Int) = (-99, 1); for i in 1..<max(2, b - len - 1) { let v = high[i..<(i + len)].reduce(0, +); if v > best.v { best = (v, i) } }
        return Step(clip: k, from: Float(best.i), rate: 1, flip: false, at: 0, beats: beats, star: true)
    }
    func step(at b: Float) -> Int? { guard b >= 0, !steps.isEmpty else { return nil }; var a = 0, z = steps.count - 1; while a < z { let m = (a + z + 1) / 2; if steps[m].at <= b { a = m } else { z = m - 1 } }; return b < steps[a].end ? a : nil }
    private func play(_ s: Step, _ b: Float) -> Body {
        var x = (b - s.at) * s.rate; let room = Float(cast.clips[s.clip].beats.count) - s.from - 1.5
        // comemoração comprida: vai e volta
        if x > room { let k = x.truncatingRemainder(dividingBy: 2 * room); x = k > room ? 2 * room - k : k }
        return cast.body(s.clip, cast.frame(s.clip, beat: s.from + x), flip: s.flip)
    }
    /// O corpo numa batida qualquer (com quebrados).
    func body(_ b: Float) -> Body {
        let i = step(at: b) ?? (b < 0 ? 0 : steps.count - 1), s = steps[i], q = play(s, b), half: Float = 0.7
        if i > 0, b - s.at < half { return Body.mix(play(steps[i - 1], b), q, smooth(0.5 + (b - s.at) / half * 0.5)) }
        if i + 1 < steps.count, s.end - b < half { return Body.mix(q, play(steps[i + 1], b), smooth(0.5 - (s.end - b) / half * 0.5)) }
        return q
    }
    func pose(_ b: Float) -> DancePose { let k = Int((b * 16).rounded()); if let p = seen[k] { return p }; if seen.count > 400 { seen = [:] }; let p = cast.pose(body(b)); seen[k] = p; return p }
    /// Dançando à vontade, enquanto a música não entra.
    static func idle(_ c: Cast, _ b: Float, flip: Bool) -> Body {
        let n = Float(c.clips[8].beats.count) - 6, x = (b.truncatingRemainder(dividingBy: 2 * n) + 2 * n).truncatingRemainder(dividingBy: 2 * n), y = x > n ? 2 * n - x : x
        return c.body(8, c.frame(8, beat: 2 + y), flip: flip)
    }
}

/// Quem toca: a janela do YouTube, um arquivo ou a música feita pelo app.
protocol Deck: AnyObject {
    /// Em que segundo da música estamos. nil = ainda não está tocando.
    var now: Double? { get }
    var length: Double? { get }
    /// O que está faltando ("Esperando o anúncio…").
    var note: String { get }
    var over: Bool { get }
    /// Batida que já se sabe: bpm e segundo de uma batida "um".
    var known: (bpm: Double, one: Double)? { get }
    /// O microfone consegue ouvir esta música?
    var listens: Bool { get }
    func play()
    func hold(_ on: Bool)
    func stop()
    /// Guarda a batida achada, para a próxima vez.
    func learned(bpm: Double, one: Double)
}

/// Uma música da lista.
struct Song: Equatable {
    /// web = toca no YouTube; tune e classic = feitas pelo app; file = arquivo do iPhone; search = a pessoa procura.
    enum Kind: Equatable { case web, tune(Int), classic(Int), file(String), search }
    var name: String, by: String, bpm: Double, kind = Kind.web, scene = 0
    var seed: UInt64 { (name + by).unicodeScalars.reduce(5381) { ($0 << 5) &+ $0 &+ UInt64($1.value) } }
    /// Músicas muito rápidas ou lentas são dançadas na metade ou no dobro.
    static func dance(_ bpm: Double) -> Double { bpm > 142 ? bpm / 2 : bpm < 70 ? bpm * 2 : bpm }
}

/// Vision Dance: três dançarinos na sua frente, num cenário em volta. Você imita como num espelho.
final class DanceGame: SceneArena, Buttoned, PadArena {
    let id: Float = 47
    static var chosen = Song(name: "Festa no Quintal", by: "Vision", bpm: 100, kind: .tune(0))
    var floor: Float = 1.45, wall: Float = 6
    var events: [String] = [], buzz: [(Int, Float)] = [], pad = PadState()
    var wallRay: ((P3, P3) -> (p: P3, n: P3)?)?
    let song: Song, cast = Cast.shared
    var deck: Deck?, onPick: (() -> Void)?
    private(set) var time: Float = 0
    enum Phase { case ready, intro, wait, dance, done }
    private(set) var stage = Phase.ready
    var playing: Bool { stage == .intro || stage == .wait || stage == .dance }
    /// Segundos da abertura cantada e os instantes de cada palavra.
    static let opening: Float = 3.7, words: [Float] = [0, 0.73, 1.69, 2.06, 2.42]
    private(set) var intro: Float = 0
    /// Parada, só para a foto de conferência.
    private var still = false
    private(set) var clock: BeatClock, scene: Int, choreo: Choreo?
    private(set) var level = min(2, UserDefaults.standard.object(forKey: "danca.nivel") as? Int ?? 1), lead = UserDefaults.standard.integer(forKey: "danca.quem") % Cast.names.count
    private(set) var points = 0, combo = 0, best = 0, marks = [0, 0, 0, 0]
    /// Segundo da música e batida de agora, contada desde o começo da dança.
    private(set) var now = 0.0, beat: Float = -8
    private var started: Double?, paused = false, text = "", textTime: Float = 0, smoke = Smoke(), taps: [Double] = [], was = [false, false], last = 0.0, lastStep = -1, flash: Float = 0, praise: Float = 0, mark = -1, period = 0.5
    private(set) var judge = DanceJudge()
    var speed: Double { Song.dance(clock.bpm) }

    init(song: Song = DanceGame.chosen) {
        self.song = song; clock = BeatClock(bpm: song.bpm); scene = song.scene % Stage.names.count; renew(240)
    }
    private func renew(_ seconds: Double) { let q = speed; choreo = cast.map { Choreo($0, seed: song.seed, beats: max(32, Float((seconds / 60 * q / 4).rounded(.down)) * 4), bpm: q, level: level) } }
    private func say(_ s: String, _ t: Float = 1.4) { text = s; textTime = t }
    private var recordKey: String { "danca.\(song.name).\(level)" }
    var record: Int { UserDefaults.standard.integer(forKey: recordKey) }

    var buttons: [ArenaButton] {
        if playing {
            return [ArenaButton(symbol: paused ? "play.fill" : "pause.fill", title: { [weak self] in self?.paused == true ? "Continuar" : "Pausar" }) { [weak self] in self?.pause() },
                    ArenaButton(symbol: "stop.fill", title: { "Parar" }) { [weak self] in self?.finish(early: true) },
                    ArenaButton(symbol: "metronome.fill", title: { "Acertar a batida" }) { [weak self] in self?.askTaps() }]
        }
        return [ArenaButton(symbol: "play.fill", title: { "DANÇAR" }, big: true) { [weak self] in self?.start() },
                ArenaButton(symbol: "music.note.list", title: { "Músicas" }) { [weak self] in self?.onPick?() },
                ArenaButton(symbol: "person.fill", title: { [weak self] in Cast.names[self?.lead ?? 0] }) { [weak self] in if let g = self { g.lead = (g.lead + 1) % Cast.names.count; UserDefaults.standard.set(g.lead, forKey: "danca.quem") } },
                ArenaButton(symbol: "flame.fill", title: { [weak self] in ["Leve", "Animado", "Fogo"][self?.level ?? 0] }) { [weak self] in if let g = self { g.level = (g.level + 1) % 3; UserDefaults.standard.set(g.level, forKey: "danca.nivel") } },
                ArenaButton(symbol: "photo.fill", title: { [weak self] in Stage.names[self?.scene ?? 0] }) { [weak self] in if let g = self { g.scene = (g.scene + 1) % Stage.names.count } }]
    }
    func pause() { guard stage != .intro else { return }; paused.toggle(); deck?.hold(paused) }
    func askTaps() { taps = []; say("Aperte o gatilho junto com a batida, 4 vezes", 8) }
    func start() {
        guard !playing else { return }
        points = 0; combo = 0; best = 0; marks = [0, 0, 0, 0]; started = nil; beat = -8; now = 0; last = 0; paused = false; lastStep = -1; mark = -1; taps = []; judge = DanceJudge()
        clock = BeatClock(bpm: song.bpm); stage = .intro; intro = 0; text = ""; events.append("abertura")
    }
    func finish(early: Bool) {
        guard playing else { return }
        deck?.stop(); stage = .done
        let n = marks.reduce(0, +), stars = Self.stars(share)
        if early && n < 8 { say("Parou. Vamos de novo?", 99); return }
        let rec = points > record; if rec { UserDefaults.standard.set(points, forKey: recordKey) }
        say(String(repeating: "★", count: stars) + String(repeating: "☆", count: 5 - stars) + "  \(points) pontos" + (rec ? " · recorde!" : ""), 99); events.append("sino")
        for i in 0..<3 { smoke.burst(place(i) + P3(0, 1.8, 0), 14, speed: 1.4, size: 0.045, life: 1.8, tint: Self.party[i], alpha: 1) }
    }
    func leave() { deck?.stop() }
    static func stars(_ k: Float) -> Int { k > 0.66 ? 5 : k > 0.52 ? 4 : k > 0.38 ? 3 : k > 0.22 ? 2 : 1 }
    /// Quanto da dança saiu certo, de 0 a 1.
    var share: Float { let n = marks.reduce(0, +); return n == 0 ? 0 : (Float(marks[0]) + 0.75 * Float(marks[1]) + 0.45 * Float(marks[2])) / Float(n) }

    /// O microfone achou a batida. at = segundo da música.
    func heard(bpm: Double, at t: Double, sure: Float) { let had = clock.locked; clock.hear(bpm: bpm, at: t, sure: sure); if clock.locked, !had || Int(t) % 10 < 2 { deck?.learned(bpm: clock.bpm, one: clock.one) } }
    /// A pessoa bateu junto com a música.
    func tap(at t: Double) {
        if let l = taps.last, t - l > 1.6 || t < l { taps = [] }
        taps.append(t)
        guard taps.count >= 4 else { say("\(taps.count) de 4…", 2); return }
        guard clock.tapped(taps) == true else { say("Bata mais uma vez, no ritmo", 1.6); if taps.count > 6 { taps.removeFirst(3) }; return }
        deck?.learned(bpm: clock.bpm, one: clock.one); say("Batida certinha!", 1.6); events.append("sino"); if taps.count > 8 { taps.removeFirst() }
        if stage == .dance, started != nil { period = 60 / speed; let s = now - Double(beat) * period; started = s + clock.offBeat(s, period: period, near: now) }
    }
    func update(dt: Float, eye: P3, hands: [GameHand]) {
        time += dt; textTime -= dt; flash = max(0, flash - dt * 2.4); praise = max(0, praise - dt * 1.6); smoke.update(dt)
        let hit = (pad.fire[0] && !was[0]) || (pad.fire[1] && !was[1]); was = pad.fire
        if textTime < 0 { text = "" }
        let old = beat; defer { if beat.rounded(.down) != old.rounded(.down) { flash = 1 } }
        guard playing else { beat += dt * Float(speed / 60); return }
        if deck?.over == true { finish(early: false); return }
        guard !paused else { say("Pausado", 0.2); return }
        if stage == .intro {
            // "Vision Dance, dance, dance, dance!" e só depois começa a música
            if still { return }
            let was = intro; intro += dt; beat += dt * 124 / 60
            for (i, w) in Self.words.enumerated() where was <= w && intro > w { flash = 1; for k in 0..<10 { let a = Float(k) / 10 * 2 * .pi + Float(i); smoke.add(P3(cos(a) * 0.9, -floor + 2.2 + sin(a) * 0.35, -Self.far + 0.2), P3(cos(a) * 1.1, sin(a) * 0.9 + 0.3, 0.2), size: 0.05, grow: 0, life: 0.9, tint: Self.party[(i + k) % 3], alpha: 1) } }
            if intro >= Self.opening { stage = .wait; beat = -8; deck?.play() }
            return
        }
        if deck == nil { now += Double(dt) } else if let t = deck?.now {
            // o relógio é a música
            now += Double(dt); let e = t - now; now += abs(e) > 0.25 ? e : e * 0.08
        } else {
            say(deck?.note ?? "Preparando a música…", 0.3)
            if stage == .wait { beat += dt * Float(speed / 60) }
            return
        }
        if now < last - 1 { started = nil; if stage == .dance { stage = .wait } } // voltou a música
        last = now
        if hit { tap(at: now) }
        if !clock.locked { if let k = deck?.known { clock.set(bpm: k.bpm, one: k.one) } else if deck == nil { clock.set(bpm: song.bpm, one: 0) } }
        let p = 60 / speed
        // a música mudou de velocidade: a dança continua de onde estava
        if stage == .dance, p != period, started != nil { started = now - Double(beat) * p }
        period = p
        if stage == .wait {
            beat += dt * Float(speed / 60)
            guard clock.locked else { say(deck?.listens == true && now < 16 ? "Ouvindo a batida…" : "Aperte o gatilho junto com a batida, 4 vezes", 0.3); return }
            // entra no próximo compasso
            let bar = period * 4, k = ((now + 0.9 - clock.one) / bar).rounded(.up); started = clock.one + k * bar
            renew(max(20, (deck?.length ?? 240) - started! - 2)); mark = -1; lastStep = -1; stage = .dance; say("Lá vai! Imite como num espelho", 2)
        }
        guard var s = started, let c = choreo else { return }
        // a batida ouvida corrige aos poucos, sem ninguém notar
        s += clock.offBeat(s, period: period, near: now) * Double(min(1, dt * 0.5)); started = s
        beat = Float((now - s) / period)
        judge.see(hands, eye: eye, at: now)
        if let i = c.step(at: beat), i != lastStep { lastStep = i; if c.steps[i].star { events.append("ponto"); say("Brilhe!", 1.2) } }
        // dá a nota um pouco depois da batida, quando a mão já chegou
        let done = Int(((beat - 0.55 / Float(period)) / 2).rounded(.down))
        if done > mark, done >= 0 { mark = done; rate(Float(done * 2)) }
        if beat > c.beats + 1 { finish(early: false) }
    }
    private func rate(_ b: Float) {
        guard let c = choreo, b >= 2, b <= c.beats, let s = started else { return }
        let k = judge.score(c, beat: b, start: s, period: period), g = k > 0.66 ? 0 : k > 0.48 ? 1 : k > 0.32 ? 2 : 3
        let star = c.step(at: b - 0.5).map { c.steps[$0].star } ?? false
        marks[g] += 1; combo = g < 2 ? combo + 1 : 0; best = max(best, combo)
        points += [100, 70, 35, 0][g] * (star ? 3 : 1) * (1 + min(3, combo / 8))
        if text != "Brilhe!" { say(["Perfeito!", "Muito bom!", "Boa!", "Olhe para o meio"][g], 0.9) }
        if g < 2 { praise = 1; for h in 0..<2 { buzz.append((h, g == 0 ? 0.5 : 0.25)) }; let n = g == 0 ? 9 : 4; for i in 0..<n { let a = Float(i) / Float(n) * 2 * .pi; smoke.add(place(1) + P3(cos(a) * 0.5, 0.15, sin(a) * 0.5), P3(cos(a) * 0.3, uni(0.9, 1.5), sin(a) * 0.3), size: 0.035, grow: 0, life: uni(0.6, 1.1), tint: Self.party[i % 3], alpha: 1) } }
    }
    var score: (left: String, right: String, message: String) {
        playing ? ("\(points)", combo > 1 ? "\(combo) seguidos  ×\(1 + min(3, combo / 8))" : "", text) : (song.name, record > 0 ? "recorde \(record)" : song.by, stage == .done ? text : "Toque em DANÇAR")
    }
    /// Plaquinha em cima dos dançarinos.
    var sign: (text: String, at: P3)? { stage != .intro && playing && !text.isEmpty ? (text, P3(0, -floor + 2.08, -Self.far)) : nil }

    static let far: Float = 2.9, mini = P3(0.62, -0.72, -1.75)
    static let party = [P3(1.0, 0.30, 0.05), P3(0.98, 0.80, 0.10), P3(0.08, 0.62, 0.95)]
    /// Cor da luva: laranja é a sua esquerda, verde é a sua direita.
    static let glove = [P3(1.0, 0.32, 0.04), P3(0.06, 0.80, 0.36)]
    var look: SceneLook { Stage.look(scene, floor: floor) }
    var solids: [Solid] { Stage.solids(scene, floor: floor, pulse: flash * flash, beat: beat) }
    /// 0 = esquerda, 1 = meio (quem você imita), 2 = direita.
    func place(_ i: Int) -> P3 { i == 1 ? P3(0, -floor + 0.02, -Self.far) : P3(i == 0 ? -1.18 : 1.18, -floor + 0.02, -Self.far - 0.55) }
    var people: [Folk] {
        guard let c = cast else { return [] }
        let b = beat, trio = [(lead + 1) % 5, lead, (lead + 2) % 5]; var o: [Folk] = []
        for i in [1, 0, 2] {
            let lag: Float = i == 1 ? 0 : 0.04, body: Body
            if stage == .dance, let d = choreo { body = d.body(max(0, b - lag)) } else if stage == .done { let u = abs((b * 0.8 + Float(i) * 7).truncatingRemainder(dividingBy: 40)); body = c.body(10 + i, c.frame(10 + i, beat: 1 + (u > 20 ? 40 - u : u)), flip: false) } else { body = Choreo.idle(c, b + Float(i) * 5, flip: i == 0) }
            o.append(c.person(body, trio[i], at: place(i), face: i == 0 ? 0.14 : i == 2 ? -0.14 : 0, scale: i == 1 ? 1 : 0.97))
        }
        // o próximo passo, em miniatura
        if stage == .dance, let d = choreo, let i = d.step(at: b), i + 1 < d.steps.count, d.steps[i].end - b < 5 {
            let n = d.steps[i + 1], u = smooth((5 - (n.at - b)) * 1.5), t = n.star ? SIMD4<Float>(1, 0.72, 0.10, 1) : SIMD4<Float>(0.30, 0.85, 1, 1)
            o.append(c.person(d.body(n.at + 1 + (time * Float(speed / 60)).truncatingRemainder(dividingBy: 6)), lead, at: Self.mini, scale: max(0.01, 0.30 * u), ghost: t))
        }
        return o
    }
    func items(eye: P3) -> [Item] {
        var o = Stage.items(scene, floor: floor, time: time, pulse: flash * flash, beat: beat)
        let c = place(1)
        if stage == .dance, let d = choreo, let i = d.step(at: beat), i + 1 < d.steps.count {
            let n = d.steps[i + 1], left = n.at - beat
            if left < 5 {
                let u = max(0.01, 1 - left / 4), t = n.star ? P3(1, 0.70, 0.08) : P3(0.20, 0.75, 1)
                o.append(Item(shape: .tube, p: Self.mini - P3(0, 0.018, 0), s: P3(0.30, 0.016, 0.30), tint: SIMD4(0.03, 0.03, 0.07, 1), shadow: false)); o.append(Item(shape: .tube, p: Self.mini - P3(0, 0.002, 0), s: P3(0.29 * u, 0.002, 0.29 * u), tint: SIMD4(t, 1), ext: SIMD4(0, 0, 0.9, 0), shadow: false))
            }
            if d.steps[i].star { for k in 0..<10 { let a = Float(k) / 10 * 2 * .pi + time * 1.6; o.append(Item(shape: .glow, p: c + P3(cos(a) * 0.62, 1.0 + 0.7 * sin(a * 2 + time * 2), sin(a) * 0.62), s: P3(0.035, 0.035, 0.035), tint: SIMD4(1, 0.82, 0.25, 1), shadow: false)) } }
        }
        // as suas mãos, com a cor da luva que elas imitam
        if playing { for h in 0..<2 { if let p = judge.spot(h, at: now) { let q = eye + p, s: Float = 0.015 + 0.007 * praise; for k in 0..<8 { let a = Float(k) / 8 * 2 * .pi + time * 3; o.append(Item(shape: .glow, p: q + P3(cos(a) * 0.062, sin(a) * 0.062, 0), s: P3(s, s, s), tint: SIMD4(Self.glove[h], 1), shadow: false)) } } } }
        return o + smoke.items(eye: eye)
    }
    /// Para as fotos e os testes.
    func open(at t: Float) { start(); intro = t; still = true; events = []; flash = 0.6 }
    func skip(to b: Float) { deck = nil; if stage != .dance { start(); clock.set(bpm: song.bpm, one: 0); renew(200); stage = .dance }; period = 60 / speed; now = Double(b) * period; started = 0; last = now; beat = b; mark = Int(b / 2); text = "" }
}

/// Compara o que você faz com o dançarino do meio: mãos pela câmera, corpo pelo movimento da cabeça.
struct DanceJudge {
    struct Shot { var t: Double, p: P3, seen: Bool }
    private var hands: [[Shot]] = [[], []], eyes: [(t: Double, p: P3)] = [], last: [Double] = [-9, -9]
    /// Lugar da mão a partir do olho.
    func spot(_ h: Int, at t: Double) -> P3? { hands[h].last.flatMap { $0.seen && t - $0.t < 0.25 ? $0.p : nil } }
    mutating func see(_ g: [GameHand], eye: P3, at t: Double) {
        var mine: [GameHand?] = [nil, nil]
        for h in g.prefix(2) { let s = mine[h.side] == nil ? h.side : 1 - h.side; mine[s] = h }
        for i in 0..<2 {
            if let h = mine[i] { hands[i].append(Shot(t: t, p: h.position - eye, seen: true)) } else { hands[i].append(Shot(t: t, p: hands[i].last { $0.seen }?.p ?? P3(0, -0.9, -0.2), seen: false)) }
            hands[i].removeAll { t - $0.t > 3 }
        }
        eyes.append((t, eye)); eyes.removeAll { t - $0.t > 5 }
    }
    /// O que a câmera do iPhone enxerga na frente do rosto.
    static func visible(_ v: P3) -> Bool { v.z < -0.12 && abs(v.x / -v.z) < 0.62 && abs(v.y / -v.z) < 0.46 }
    /// Nota de 0 a 1 para o movimento que termina na batida b.
    func score(_ c: Choreo, beat b: Float, start: Double, period: Double) -> Float {
        var best: Float = 0
        // a pessoa sempre chega um pouco depois
        for lag in stride(from: 0.0, through: 0.42, by: 0.07) { best = max(best, at(c, b, start + Double(b) * period + lag, period)) }
        return best
    }
    private func at(_ c: Choreo, _ b: Float, _ t: Double, _ period: Double) -> Float {
        var sum: Float = 0, weight: Float = 0
        for h in 0..<2 { for back in [Float(0), 1] {
            let want = Self.fromEye(c.pose(b - back).hand[h]), when = t - Double(back) * period
            guard let s = hands[h].min(by: { abs($0.t - when) < abs($1.t - when) }), abs(s.t - when) < 0.2 else { continue }
            let w: Float = back == 0 ? 1 : 0.6; weight += w
            if s.seen {
                // vale mais a direção do que a distância: cada braço tem um tamanho
                let d = simd_length((s.p - want) * P3(1, 1, 0.45)); sum += w * max(0, min(1, 1.35 - d / 0.30))
            } else if !Self.visible(want) {
                // fora da câmera: vale se a mão saiu para o lado certo há pouco tempo
                guard let l = hands[h].last(where: { $0.seen && $0.t <= when + 0.05 }) else { sum += w * 0.22; continue }
                let a = unit(P3(l.p.x, l.p.y + 0.12, 0)), g = unit(P3(want.x, want.y + 0.12, 0)); sum += w * (0.30 + 0.60 * max(0, simd_dot(a, g)))
            }
        } }
        let hand = weight > 0 ? sum / weight : 0
        // o corpo: o quanto a cabeça andou de uma batida para a outra, comparado com a do dançarino
        func eye(_ q: Double) -> P3? { eyes.min { abs($0.t - q) < abs($1.t - q) }.flatMap { abs($0.t - q) < 0.2 ? $0.p : nil } }
        var body: Float = 0, bodyW: Float = 0
        for back in [Float(0), 1] {
            guard let e1 = eye(t - Double(back) * period), let e0 = eye(t - Double(back + 1) * period) else { continue }
            let p1 = c.pose(b - back).head, p0 = c.pose(b - back - 1).head, go = SIMD2(p1.x - p0.x, p1.y - p0.y), me = SIMD2(e1.x - e0.x, e1.y - e0.y), l = simd_length(go), m = simd_length(me)
            if l < 0.04 { continue }
            bodyW += 1; body += m < 0.012 ? 0 : max(0, simd_dot(go, me) / (l * m)) * min(1, m / (l * 0.45))
        }
        return bodyW > 0 ? hand * 0.72 + body / bodyW * 0.28 : hand
    }
    /// A mão do dançarino, vista como se fosse a sua: a partir do seu olho.
    static func fromEye(_ h: P3) -> P3 { P3(h.x, h.y - 0.22, -h.z - 0.06) }
}

