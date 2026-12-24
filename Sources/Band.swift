import Foundation
import simd

/// Bateria e piano flutuando, tocados com os dedos.
final class BandGame: SceneArena, Buttoned {
    let id: Float = 35
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    private var hands = HandPair()
    enum Mode: Int { case drums, piano, both }
    private(set) var mode = Mode.both
    struct Pad { var name: String, shape: Shape, p: P3, r: Float, h: Float, tint: P3, tilt: Float = 0, hit: Float = 0, rest: Float = 0 }
    private(set) var pads: [Pad] = []
    struct Key { var note: Int, x: Float, black: Bool, down: Float = 0, rest: Float = 0, glow: Float = 0 }
    private(set) var keys: [Key] = []
    private var above: [[Bool]] = [[], []], pressed = [Int?](repeating: nil, count: 2)
    // gravação e música guiada
    private(set) var recording = false, playing = false
    private var tape: [(t: Float, s: String)] = [], tapeStart: Float = 0, tapeLength: Float = 0, head = 0, playStart: Float = 0
    private var song: Int?, step = 0, sparks = Smoke(), text = "", textTime: Float = 0
    static let songs: [(name: String, notes: [Int])] = [
        ("Bate o Sino", [64, 64, 64, 64, 64, 64, 64, 67, 60, 62, 64, 65, 65, 65, 65, 65, 64, 64, 64, 64, 62, 62, 64, 62, 67]),
        ("Ode à Alegria", [64, 64, 65, 67, 67, 65, 64, 62, 60, 60, 62, 64, 64, 62, 62, 64, 64, 65, 67, 67, 65, 64, 62, 60, 60, 62, 64, 62, 60, 60]),
        ("Brilha Brilha", [60, 60, 67, 67, 69, 69, 67, 65, 65, 64, 64, 62, 62, 60, 67, 67, 65, 65, 64, 64, 62, 67, 67, 65, 65, 64, 64, 62])]
    static let keyW: Float = 0.047, keyL: Float = 0.17

    init() { layout() }
    private func layout() {
        let d: Float = mode == .both ? -0.80 : -0.62, y: Float = mode == .both ? -0.13 : -0.24
        pads = mode == .piano ? [] : [
            Pad(name: "caixa", shape: .drum, p: P3(-0.13, y, d + 0.02), r: 0.095, h: 0.075, tint: P3(0.85, 0.08, 0.07)), Pad(name: "tom1", shape: .drum, p: P3(0.10, y + 0.05, d - 0.06), r: 0.080, h: 0.085, tint: P3(0.85, 0.08, 0.07), tilt: 0.12), Pad(name: "tom2", shape: .drum, p: P3(0.31, y + 0.01, d), r: 0.095, h: 0.10, tint: P3(0.85, 0.08, 0.07), tilt: 0.1), Pad(name: "bumbo", shape: .drum, p: P3(-0.02, y - 0.13, d + 0.05), r: 0.105, h: 0.10, tint: P3(0.12, 0.12, 0.14)),
            Pad(name: "chimbal", shape: .cymbal, p: P3(-0.36, y + 0.06, d), r: 0.095, h: 0.02, tint: P3(1, 1, 1), tilt: 0.05), Pad(name: "prato", shape: .cymbal, p: P3(-0.20, y + 0.21, d - 0.14), r: 0.115, h: 0.02, tint: P3(1, 1, 1), tilt: 0.22), Pad(name: "conducao", shape: .cymbal, p: P3(0.42, y + 0.17, d - 0.10), r: 0.125, h: 0.02, tint: P3(1, 1, 1), tilt: 0.2)]
        if mode == .both { for i in pads.indices where pads[i].name == "bumbo" { pads[i].p = P3(0.52, y - 0.04, d + 0.06) } }
        keys = []
        if mode != .drums {
            let white = [60, 62, 64, 65, 67, 69, 71, 72, 74, 76], w = Self.keyW
            for (i, n) in white.enumerated() { keys.append(Key(note: n, x: (Float(i) - 4.5) * w, black: false)) }
            for (n, i) in [(61, 0), (63, 1), (66, 3), (68, 4), (70, 5), (73, 7), (75, 8)] { keys.append(Key(note: n, x: (Float(i) - 4) * w, black: true)) }
        }
        above = [[Bool](repeating: false, count: pads.count), [Bool](repeating: false, count: pads.count)]; pressed = [nil, nil]
    }
    private var desk: P3 { P3(0, mode == .both ? -0.36 : -0.27, mode == .both ? -0.52 : -0.54) }
    private func say(_ s: String, _ t: Float = 3) { text = s; textTime = t }
    var buttons: [ArenaButton] {
        [ArenaButton(symbol: "music.note.list", title: { [weak self] in ["Bateria", "Piano", "Os dois"][self?.mode.rawValue ?? 0] }) { [weak self] in if let g = self { g.mode = Mode(rawValue: (g.mode.rawValue + 1) % 3)!; if g.mode == .drums { g.song = nil }; g.layout() } },
         ArenaButton(symbol: "record.circle", title: { [weak self] in self?.recording == true ? "Parar" : "Gravar" }) { [weak self] in self?.record() },
         ArenaButton(symbol: "repeat", title: { [weak self] in self?.playing == true ? "Parar repetição" : "Repetir" }) { [weak self] in self?.play() },
         ArenaButton(symbol: "star.fill", title: { [weak self] in self?.song.map { Self.songs[$0].name } ?? "Me ensina" }) { [weak self] in self?.teach() }]
    }
    func record() {
        if recording { recording = false; tapeLength = max(0.5, time - tapeStart); say(tape.isEmpty ? "Você não tocou nada" : "Gravado! Aperte Repetir e toque por cima", 4) } else { recording = true; playing = false; tape = []; tapeStart = time; say("Gravando… toque!", 60) }
    }
    func play() { if playing { playing = false; return }; if recording { record() }; guard !tape.isEmpty else { say("Grave alguma coisa antes"); return }; playing = true; playStart = time; head = 0 }
    func teach() {
        if mode == .drums { mode = .piano; layout() }
        song = song.map { $0 + 1 } ?? 0; if song! >= Self.songs.count { song = nil; say("Toque livre"); return }
        step = 0; say("\(Self.songs[song!].name): siga a tecla acesa", 4)
    }
    private func sound(_ s: String) { events.append("musica:" + s); if recording { tape.append((time - tapeStart, s)) } }
    private func strike(_ i: Int, _ v: Float) { pads[i].hit = 1; pads[i].rest = 0.09; sound("\(pads[i].name):\(Int(max(35, min(100, 40 + v * 45))))"); sparks.burst(pads[i].p + P3(0, 0.01, 0), 3, speed: 0.15, size: 0.02, life: 0.3, tint: P3(1, 0.85, 0.5), alpha: 0.5) }
    func press(_ i: Int) {
        keys[i].down = 1; keys[i].rest = 0.12; sound("n\(keys[i].note):80")
        if let s = song, keys[i].note == Self.songs[s].notes[step] { step += 1; keys[i].glow = 1; if step >= Self.songs[s].notes.count { step = 0; say("Você tocou \(Self.songs[s].name)! 🎉", 5); events.append("sino") } }
    }
    func update(dt: Float, eye: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt; hands.update(g, eye: eye, dt: dt); sparks.update(dt)
        if textTime < 0 { text = "" }
        for i in pads.indices { pads[i].hit = max(0, pads[i].hit - dt * 5); pads[i].rest -= dt }
        for i in keys.indices { keys[i].rest -= dt; keys[i].glow = max(0, keys[i].glow - dt * 2); if !pressed.contains(i) { keys[i].down = max(0, keys[i].down - dt * 9) } }
        for (n, h) in hands.h.enumerated() {
            guard h.on else { pressed[n] = nil; for i in pads.indices { above[n][i] = false }; continue }
            guard h.fresh else { continue }
            let down = -h.tipV.y
            // o tambor sente a ponta do dedo descendo por dentro da pele; a distância pode errar um pouco
            for i in pads.indices {
                let p = pads[i], v = h.tip - eye, k = (p.p.z - eye.z) / min(-0.05, v.z), q = eye + v * k, x = (q.x - p.p.x) / p.r, y = q.y - p.p.y
                let inside = abs(x) < 1.12 && abs(h.tip.z - p.p.z) < 0.24
                if inside, above[n][i], y < 0.012, y > -0.14, down > 0.18, p.rest <= 0 { strike(i, down) }
                above[n][i] = inside ? (y > 0.018 ? true : (y < 0.006 ? false : above[n][i])) : y > 0
            }
            guard !keys.isEmpty else { continue }
            let c = desk, v = h.tip - eye, k = (c.z - eye.z) / min(-0.05, v.z), q = eye + v * k - c, on = q.y < 0.004 && q.y > -0.12 && abs(h.tip.z - c.z) < 0.22
            if on {
                let hit: Int?
                if let b = keys.indices.first(where: { keys[$0].black && abs(q.x - keys[$0].x) < Self.keyW * 0.27 }), h.tip.z < c.z - 0.015, pressed[n] == nil || keys[pressed[n]!].black { hit = b } else { hit = keys.indices.first { !keys[$0].black && abs(q.x - keys[$0].x) < Self.keyW * 0.5 } }
                if let i = hit, pressed[n] != i { if pressed[n] != nil || down > 0.05 { press(i) }; pressed[n] = i }
            } else if q.y > 0.012 { pressed[n] = nil }
        }
        if playing { let t = (time - playStart).truncatingRemainder(dividingBy: tapeLength); if t < tapeLength, head < tape.count, tape[head].t <= t { while head < tape.count, tape[head].t <= t { events.append("musica:" + tape[head].s); light(tape[head].s); head += 1 } } else if head >= tape.count, t < tape[0].t || t < dt * 1.5 { head = 0 } }
    }
    private func light(_ s: String) { let n = s.split(separator: ":")[0]; if let i = pads.firstIndex(where: { $0.name == n }) { pads[i].hit = 1 } else if let i = keys.firstIndex(where: { "n\($0.note)" == n }) { keys[i].down = 1 } }
    var score: (left: String, right: String, message: String) { (recording ? "● Gravando" : (playing ? "Repetindo" : ""), song.map { "\(step)/\(Self.songs[$0].notes.count)" } ?? "", text) }
    var look: SceneLook { var l = SceneLook(); l.center = P3(0, -0.2, -0.7); l.radius = 0.75; l.shadow = 0.5; return l }
    func items(eye: P3) -> [Item] {
        var o: [Item] = []
        for p in pads {
            let tilt = simd_quatf(angle: p.tilt + (p.shape == .cymbal ? 0.22 * p.hit * sin(time * 26) : 0), axis: P3(1, 0, 0)), k = 1 + 0.03 * p.hit, float = P3(0, 0.004 * sin(time * 1.3 + p.p.x * 9) - (p.shape == .drum ? 0.006 * p.hit : 0), 0)
            if p.shape == .drum { o.append(Item(shape: .drum, p: p.p + float - tilt.act(P3(0, p.h, 0)), q: tilt, s: P3(p.r * k, p.h, p.r * k), tint: SIMD4(p.tint, 1), ext: SIMD4(0, 0, 0.35 * p.hit, 0))) }
            else { o.append(Item(shape: .cymbal, p: p.p + float, q: tilt, s: P3(p.r, p.r, p.r), ext: SIMD4(0, 0, 0.3 * p.hit, 0))); o.append(Item(shape: .stand, p: p.p + float - P3(0, 0.16, 0), s: P3(0.008, 0.16, 0.008))) }
        }
        if !keys.isEmpty {
            let c = desk, w = Self.keyW, W = w * 10, f = P3(0, 0.003 * sin(time * 1.1), 0), want = song.map { Self.songs[$0].notes[step] }
            o.append(Item(shape: .soft, p: c + f + P3(0, -0.030, -0.005), s: P3(W + 0.045, 0.026, Self.keyL + 0.05), tint: SIMD4(0.03, 0.03, 0.035, 1)))
            o.append(Item(shape: .soft, p: c + f + P3(0, 0.006, -Self.keyL / 2 - 0.028), s: P3(W + 0.045, 0.055, 0.045), tint: SIMD4(0.03, 0.03, 0.035, 1)))
            for x in [Float(-1), 1] { o.append(Item(shape: .soft, p: c + f + P3(x * (W / 2 + 0.013), -0.006, 0), s: P3(0.02, 0.032, Self.keyL + 0.04), tint: SIMD4(0.03, 0.03, 0.035, 1))) }
            for k in keys {
                let next = want == k.note, g: Float = next ? 0.55 + 0.35 * sin(time * 6) : k.glow, col = next || k.glow > 0.05 ? SIMD4<Float>(0.25 + 0.6 * (1 - g), 0.95, 0.55, 1) : SIMD4<Float>(1, 1, 1, 1)
                if k.black { o.append(Item(shape: .black, p: c + f + P3(k.x, -0.004 - 0.007 * k.down, -Self.keyL * 0.19), s: P3(w * 0.56, 0.016, Self.keyL * 0.62), tint: next ? SIMD4(3, 26, 12, 1) : col, ext: SIMD4(0, 0, next ? 0.4 * g : 0, 0))) }
                else { o.append(Item(shape: .white, p: c + f + P3(k.x, -0.010 * k.down, 0), q: simd_quatf(angle: 0.04 * k.down, axis: P3(1, 0, 0)), s: P3(w, 0.020, Self.keyL), tint: col, ext: SIMD4(0, 0, next ? 0.25 * g : 0, 0))) }
            }
        }
        for h in hands.h where h.on { o.append(Item(shape: .glow, p: h.tip, s: P3(1, 1, 1) * 0.009, tint: SIMD4(1, 0.8, 0.3, 1), ext: SIMD4(0, 0, 0.6, 0), shadow: false)) }
        return o + sparks.items(eye: eye)
    }
    func set(_ m: Mode) { mode = m; layout() }
}
