import UIKit
import simd

/// O jogo de futebol em cima da mesa, ou em volta da pessoa, como no estádio.
final class FootballGame: SceneArena, Placeable, Buttoned {
    /// Escolhido na lista.
    static var chosen: Match?
    static var onWatch: ((Match) -> Void)?, onList: (() -> Void)?
    let id: Float = 38
    var floor: Float = 1.3, wall: Float = 2.4, events: [String] = []
    private(set) var time: Float = 0
    private(set) var match: Match
    private(set) var detail3: MatchDetail?
    private(set) var sim = MatchSim()
    private(set) var needsSpot = true
    var spot: P3?
    private(set) var stadium = false
    private var table = Root(p: P3(0, -0.5, -0.9), yaw: 0, k: 0.0085)
    private var hands = HandPair(), smoke = Smoke(), bits: [Chunk] = []
    private var asked: Float = -99, asking = false, fails = 0, known = Set<String>(), first = true
    private(set) var shown = (0, 0)
    private var minute = "", text = "", textTime: Float = 0, joy: Float = 0, card: (P3, Float)?, born: Float = 0, page = 0, replayed = false
    private let live = 18 as Float

    init(_ m: Match? = nil) { match = m ?? FootballGame.chosen ?? FootballGame.sample().0; shown = match.state == .over ? (0, 0) : (match.home.score, match.away.score) }

    private func say(_ s: String, _ t: Float = 3) { text = s; textTime = t }
    var colors: (P3, P3) {
        let a = match.home.color; var b = match.away.color
        // cores parecidas: o de fora usa a outra camisa
        if simd_length(a - b) < 0.45 { b = match.away.other }
        if simd_length(a - b) < 0.45 { b = simd_length(a) > 0.9 ? P3(0.05, 0.05, 0.07) : P3(0.95, 0.95, 0.95) }
        return (a, b)
    }

    // MARK: dados

    private func ask() {
        guard !asking, match.id != "", match.id != "demo" else { return }
        asking = true; asked = time
        MatchFeed.get("summary?event=\(match.id)") { [weak self] d in
            guard let self else { return }
            self.asking = false
            guard let d, let x = MatchFeed.detail(d, self.match) else { self.fails += 1; if self.fails == 2 { self.say("Sem internet ou o site dos jogos não respondeu", 5) }; return }
            self.fails = 0; self.receive(x)
        }
        if match.state != .over { MatchFeed.get(Date().timeIntervalSince(match.date) > 0 ? "scoreboard?limit=400" : "scoreboard?limit=400&dates=\(MatchFeed.day(match.date))") { [weak self] d in
            guard let self, let d, let m = MatchFeed.matches(d).first(where: { $0.id == self.match.id }) else { return }
            let was = self.match.state; self.match = m
            if was == .live, m.state == .over { self.say("Fim de jogo!", 8); self.events.append("sino") }
        } }
    }
    func receive(_ x: MatchDetail) {
        if first {
            sim = MatchSim(x.teams)
            // ao vivo: só os lances novos. Jogo que já acabou: repete todos, em ordem
            if match.state == .live { known = Set(x.plays.map(\.id)); if let l = x.plays.last(where: { $0.at != nil }) { sim.add([l]) } } else if match.state == .over { replay(x) }
            if !x.hasPlaces, match.state != .soon { say("Deste jogo só chegam o placar e os gols", 6) }
        }
        first = false; detail3 = x; sim.possession = x.possession
        let new = x.plays.filter { !known.contains($0.id) }
        known.formUnion(new.map(\.id))
        if match.state == .live { sim.add(new) }
    }
    private func replay(_ x: MatchDetail) { known = Set(x.plays.map(\.id)); shown = (0, 0); replayed = true; sim.pause = 2.6; sim.add(x.plays.filter { $0.kind != .sub }) }
    private func goalsOnly() {
        guard let x = detail3 else { return }
        sim.clearQueue(); sim.reset(kick: 0); shown = (0, 0); sim.add(x.plays.filter { $0.kind == .goal }); say("Só os gols", 3)
    }

    var buttons: [ArenaButton] {
        guard !needsSpot else { return [] }
        var o = [ArenaButton(symbol: "sportscourt.fill", title: { [weak self] in self?.stadium == true ? "Na mesa" : "Entrar no estádio" }) { [weak self] in self?.toggle() },
                 ArenaButton(symbol: "list.number", title: { [weak self] in ["Escalação", "Lances", "Números"][self?.page ?? 0] }) { [weak self] in guard let self else { return }; self.page = (self.page + 1) % 3 },
                 ArenaButton(symbol: "tv.fill", title: { "Onde assistir" }) { [weak self] in if let m = self?.match { Self.onWatch?(m) } },
                 ArenaButton(symbol: "rectangle.stack.fill", title: { "Outro jogo" }) { Self.onList?() }]
        if match.state == .over { o += [ArenaButton(symbol: "forward.end.fill", title: { "Próximo lance" }) { [weak self] in self?.sim.hurry() }, ArenaButton(symbol: "soccerball", title: { "Só os gols" }) { [weak self] in self?.goalsOnly() }] }
        o += [ArenaButton(symbol: "plus.magnifyingglass", title: { "Maior" }) { [weak self] in self?.resize(1.18) }, ArenaButton(symbol: "minus.magnifyingglass", title: { "Menor" }) { [weak self] in self?.resize(1 / 1.18) }]
        return o
    }
    var panelRows: Int { 2 }
    private func resize(_ k: Float) { table.k = max(0.004, min(0.03, table.k * k)) }
    func toggle() { stadium.toggle(); born = 0; events += stadium ? ["portal", "som:0"] : ["portal"]; say(stadium ? "Você está na arquibancada. Fique no lugar" : "De volta à mesa", 4) }
    func confirm(eye: P3) {
        guard let s = spot else { return }
        let d = eye - s; table.p = s + P3(0, 0.004, 0); table.yaw = atan2(d.x, d.z); needsSpot = false; born = 0; events += ["portal", "ponto"]
        say(match.state == .live ? "AO VIVO" : match.state == .soon ? "Ainda não começou" : "Repetindo o jogo, lance por lance", 5)
        ask()
    }
    var detail: String? {
        let d = detail3
        switch page {
        case 0:
            var s = (d?.stats ?? []).map { "\($0.0): \($0.1) x \($0.2)" }.joined(separator: "   ")
            if s.isEmpty { s = match.league }
            return s + "\nLances, placar e nomes são de verdade. O corre-corre entre um lance e outro é uma animação."
        case 1:
            guard let t = d?.teams, t[0].count == 11 || t[1].count == 11 else { return "A escalação ainda não chegou." }
            return zip([match.home.name, match.away.name], t).map { n, l in n + ": " + l.map { "\($0.number) \($0.name.split(separator: " ").last ?? "")" }.joined(separator: ", ") }.joined(separator: "\n")
        default:
            let l = (d?.plays ?? []).suffix(6).reversed().map { "\($0.minute) \($0.kind.name.capitalized) — \($0.who.isEmpty ? ($0.side == 0 ? match.home.name : match.away.name) : $0.who)" }
            return l.isEmpty ? "Nenhum lance ainda." : l.joined(separator: "\n")
        }
    }
    var score: (left: String, right: String, message: String) {
        if needsSpot { return (match.home.short + " x " + match.away.short, "", text.isEmpty ? "Aponte para a mesa e faça a pinça" : text) }
        let m = match.state == .live ? "● AO VIVO  \(match.clock)" : match.state == .over ? (sim.busy ? "Replay  \(minute)" : "Encerrado") : Self.hour(match.date)
        return ("\(match.home.name)  \(shown.0) x \(shown.1)  \(match.away.name)", m, text)
    }
    static func hour(_ d: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "pt_BR"); f.dateFormat = Calendar.current.isDateInToday(d) ? "'Hoje' HH:mm" : "dd/MM HH:mm"; return f.string(from: d) }

    // MARK: andar

    var root: Root {
        // na arquibancada: 5 metros acima do gramado, atrás da linha lateral
        stadium ? Root(p: P3(0, -Self.standY - floor, -Self.standZ), yaw: 0, k: 1) : table
    }
    static let standZ: Float = 45, standY: Float = 3.5
    /// Nome e lugar de quem está com a bola, para a plaquinha.
    var tag: (name: String, at: P3)? {
        guard !needsSpot, match.state != .soon, let i = sim.star, !sim.men[i].name.isEmpty else { return nil }
        let m = sim.men[i]
        return ((m.name.split(separator: " ").last.map(String.init) ?? m.name).uppercased(), root.out(P3(m.p.x, stadium ? 2.7 : 5.6, m.p.y)))
    }
    func update(dt: Float, eye: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt; if textTime < 0 { text = "" }
        hands.update(g, eye: eye, dt: dt); smoke.update(dt); joy = max(0, joy - dt * 0.14)
        if needsSpot { if hands.h.contains(where: { $0.began || $0.poked }) { confirm(eye: eye) }; return }
        born += dt
        if let c = card { card = c.1 > dt ? (c.0, c.1 - dt) : nil }
        for i in bits.indices { bits[i].life -= dt; bits[i].v.y -= 5 * dt; bits[i].v *= 1 - 0.9 * dt; bits[i].p += bits[i].v * dt; bits[i].q = spin(bits[i].q, bits[i].w, dt) }
        bits.removeAll { $0.life < 0 || $0.p.y < 0 }
        if time - asked > (match.state == .live ? live : match.state == .soon ? 60 : (detail3 == nil ? 12 : 1e9)) { ask() }
        guard match.state != .soon else { return }
        sim.update(dt)
        for p in sim.take() { happened(p) }
        // sem lance esperando, o placar é o do site
        if match.state == .live, !sim.busy { shown = (match.home.score, match.away.score) }
    }
    private func happened(_ p: Play) {
        minute = p.minute
        let n = p.who.split(separator: " ").last.map(String.init) ?? (p.side == 0 ? match.home.name : match.away.name)
        say(p.kind == .goal ? "GOOOOL! \(n) \(p.minute)" : "\(p.kind.name) · \(n) \(p.minute)", p.kind == .goal ? 7 : 3)
        switch p.kind {
        case .goal:
            shown = p.score ?? (shown.0 + (p.side == 0 ? 1 : 0), shown.1 + (p.side == 1 ? 1 : 0)); joy = 1; events += ["sino", "ponto", "portal"]
            let c = p.side == 0 ? colors.0 : colors.1, x: Float = p.side == 0 ? 46 : -46
            for _ in 0..<110 { bits.append(Chunk(p: P3(x + uni(-4, 4), 1, uni(-6, 6)), v: P3(uni(-6, 6), uni(9, 17), uni(-6, 6)), q: turnY(uni(0, 6)), w: rnd3(9), s: P3(0.5, 0.06, 0.8), tint: uni(0, 1) < 0.6 ? c : P3(1, 0.9, 0.4), life: uni(3, 5))) }
        case .saved, .post, .wide: events.append("soco"); joy = max(joy, 0.45)
        case .blocked, .corner: events.append("bola")
        case .yellow, .red: events.append("sino"); let q = p.at ?? .zero; card = (P3(q.x, 5, q.y), 2.6); cardRed = p.kind == .red
        case .foul, .offside: events.append("toque")
        default: break
        }
    }
    private var cardRed = false

    // MARK: desenho

    var look: SceneLook {
        var l = SceneLook()
        if stadium { l.kind = 4; l.sun = simd_normalize(P3(-0.3, 1, 0.35)); l.sunColor = P3(1.35, 1.40, 1.45); l.sky = P3(0.55, 0.60, 0.70); l.ground = P3(0.20, 0.28, 0.18); l.center = root.out(P3(0, 0, 8)); l.radius = 62; l.shadow = 0.5; l.exposure = 0.62; l.fogColor = P3(0.05, 0.07, 0.13); l.fog = 0.0012; return l }
        l.center = table.p + P3(0, 0.02, 0); l.radius = 64 * table.k; l.shadow = 0.6
        return l
    }
    private static func pitch() -> [SceneVertex] {
        var b = Build(); b.mat = 22; b.gloss = 0.06
        b.quad(P3(-58, 0, 39), P3(58, 0, 39), P3(58, 0, -39), P3(-58, 0, -39))
        b.paint(0.93, 0.94, 0.95, 0.4)
        for s in [Float(-1), 1] {
            let x = s * 52.5
            for z in [Float(-3.66), 3.66] { b.pipe(P3(x, 0, z), P3(x, 2.44, z), 0.10, 0.10, 8); b.pipe(P3(x + s * 2, 0, z), P3(x + s * 0.9, 2.44, z), 0.04, 0.04, 5); b.pipe(P3(x, 2.44, z), P3(x + s * 0.9, 2.44, z), 0.04, 0.04, 5) }
            b.pipe(P3(x, 2.44, -3.7), P3(x, 2.44, 3.7), 0.10, 0.10, 8); b.pipe(P3(x + s * 2, 0.02, -3.66), P3(x + s * 2, 0.02, 3.66), 0.04, 0.04, 5)
            // rede
            for i in 0...14 { let z = -3.66 + Float(i) * 7.32 / 14; b.pipe(P3(x + s * 0.9, 2.44, z), P3(x + s * 2, 0, z), 0.018, 0.018, 3, caps: false); b.pipe(P3(x, 2.44, z), P3(x + s * 0.9, 2.44, z), 0.018, 0.018, 3, caps: false) }
            for i in 1...5 { let t = Float(i) / 6; b.pipe(P3(x + s * (0.9 + 1.1 * t), 2.44 * (1 - t), -3.66), P3(x + s * (0.9 + 1.1 * t), 2.44 * (1 - t), 3.66), 0.018, 0.018, 3, caps: false) }
            for i in 0...5 { let t = Float(i) / 6, y = 2.44 * (1 - t); for z in [Float(-3.66), 3.66] { b.pipe(P3(x, y, z), P3(x + s * (0.9 + 1.1 * t), y, z), 0.018, 0.018, 3, caps: false) } }
            for z in [Float(-34), 34] { b.pipe(P3(x, 0, z), P3(x, 1.5, z), 0.03, 0.03, 5) }
        }
        return b.v
    }
    /// Base embaixo do campo, para parecer uma maquete.
    private static func base() -> [SceneVertex] { var b = Build(); b.paint(0.03, 0.05, 0.05, 0.5); b.soft(P3(0, -1.3, 0), P3(59.2, 1.28, 40.2), 1.1, 2); return b.v }
    /// Arquibancadas em volta, com torcida, e a cobertura.
    static func bowl() -> [SceneVertex] {
        var b = Build()
        // anel com cantos redondos: fileiras subindo para longe do campo
        func ring(_ out: Float, _ y: Float) -> [P3] {
            let hx: Float = 62, hz: Float = 41, r: Float = 14
            var o: [P3] = []
            for k in 0..<4 { let sx: Float = k == 0 || k == 3 ? 1 : -1, sz: Float = k < 2 ? 1 : -1
                for i in 0...8 { let a = (Float(k) + Float(i) / 8) * .pi / 2; o.append(P3(sx * (hx - r) + cos(a) * (r + out), y, sz * (hz - r) + sin(a) * (r + out))) }
                // retas divididas, para a luz e o desenho da torcida ficarem certos
                let nk = (k + 1) % 4, a = (Float(k) + 1) * .pi / 2, nx: Float = nk == 0 || nk == 3 ? 1 : -1, nz: Float = nk < 2 ? 1 : -1
                let p = o.last!, q = P3(nx * (hx - r) + cos(a) * (r + out), y, nz * (hz - r) + sin(a) * (r + out)); for i in 1..<8 { o.append(p + (q - p) * Float(i) / 8) } }
            return o
        }
        func tier(_ a: Float, _ ya: Float, _ c: Float, _ yc: Float, crowd: Bool, box: Bool) {
            let n = 7, rows = (0...n).map { i -> [P3] in let t = Float(i) / Float(n); return ring(a + (c - a) * t, ya + (yc - ya) * t) }
            for i in 0..<n { let m = rows[i].count; for j in 0..<m { let k = (j + 1) % m, p = rows[i][j], q = rows[i][k], u = rows[i + 1][k], w = rows[i + 1][j], mid = (p + u) * 0.5
                // onde a pessoa está fica livre, com uma mureta
                b.mat = crowd && !(box && mid.z > 0 && mid.z < 47.5 && abs(mid.x) < 11) ? 24 : 0
                b.color = crowd ? P3(0.10, 0.11, 0.14) : P3(0.30, 0.31, 0.34); b.gloss = 0.05; b.plain = true; b.quad(p, w, u, q) } }
        }
        tier(0, 0, 0.3, 1.1, crowd: false, box: false); tier(0.3, 1.1, 17, 11.5, crowd: true, box: true)
        tier(17, 11.5, 17.2, 15.5, crowd: false, box: false); tier(17.2, 15.5, 36, 32, crowd: true, box: false); tier(36, 32, 36.5, 38, crowd: false, box: false)
        // cobertura
        b.mat = 0; b.paint(0.16, 0.18, 0.22, 0.3); let r0 = ring(37, 38), r1 = ring(15, 41); for j in r0.indices { let k = (j + 1) % r0.count; b.quad(r0[j], r1[j], r1[k], r0[k]); b.quad(r0[k], r1[k], r1[j], r0[j]) }
        // chão de cimento em volta do gramado
        b.paint(0.24, 0.25, 0.27, 0.05); b.quad(P3(-64, -0.03, 43), P3(64, -0.03, 43), P3(64, -0.03, -43), P3(-64, -0.03, -43))
        return b.v
    }
    var solids: [Solid] {
        guard !needsSpot else { return [] }
        let k = 1 / max(1e-4, root.k)
        var o = [Solid(key: "campo", version: 1, vertices: { Self.pitch() }, tint: SIMD4(1, 1, 1, 1), ext: SIMD4(stadium ? 0.06 : 0.20, k, 0, 0))]
        if stadium { let c = colors; o.append(Solid(key: "estadio", version: 1, vertices: { Self.bowl() }, tint: SIMD4(c.0, 1), shadow: false, ext: SIMD4(c.1, joy))) } else { o.append(Solid(key: "basecampo", version: 1, vertices: { Self.base() })) }
        return o
    }
    func items(eye: P3) -> [Item] {
        var o: [Item] = []
        if needsSpot {
            guard let s = spot else { return o }
            // marca do tamanho do campo
            let r = Float(0.5)
            o.append(Item(shape: .holo, p: (s - root.p) / root.k, s: P3(r, 1, r * 0.7) / root.k, tint: SIMD4(0.3, 1, 0.5, 1), ext: SIMD4(1, 0, 0, 0), soft: true, shadow: false))
            return o
        }
        let c = colors, big: Float = stadium ? 1 : 2.1, up = smooth(min(1, born / 1.2)), one = P3(1, 1, 1)
        for (n, m) in sim.men.enumerated() {
            let p = P3(m.p.x, 0, m.p.y), q = turnY(m.face), h = 1.8 * big * up, run = min(1, simd_length(m.v) / 5)
            let shirt = m.keeper ? (m.side == 0 ? P3(0.95, 0.75, 0.05) : P3(0.05, 0.75, 0.45)) : (m.side == 0 ? c.0 : c.1), short: P3 = simd_length(shirt) > 1.2 ? shirt * 0.25 : shirt * 0.45 + P3(0.4, 0.4, 0.4)
            let skin = [P3(0.80, 0.58, 0.44), P3(0.42, 0.26, 0.17), P3(0.62, 0.42, 0.30)][n * 7 % 3], jump: Float = joy > 0.5 && m.side == lastGoal ? abs(sin(time * 7 + Float(n))) * 0.35 * big : 0
            func at(_ x: Float, _ y: Float, _ z: Float) -> P3 { p + q.act(P3(x, y, z) * h) + P3(0, jump, 0) }
            let lean = simd_quatf(angle: -0.16 * run, axis: P3(0, 0, 1))
            o.append(Item(shape: .soft, p: at(0.02 * run, 0.655, 0), q: q * lean, s: P3(0.13, 0.30, 0.25) * h, tint: SIMD4(shirt, 1)))
            o.append(Item(shape: .soft, p: at(0, 0.475, 0), q: q, s: P3(0.125, 0.13, 0.215) * h, tint: SIMD4(short, 1)))
            o.append(Item(shape: .ball, p: at(0.05 * run + 0.01, 0.905, 0), q: q, s: P3(0.125, 0.155, 0.125) * h, tint: SIMD4(skin, 1)))
            o.append(Item(shape: .ball, p: at(0.05 * run - 0.012, 0.935, 0), q: q, s: P3(0.135, 0.125, 0.135) * h, tint: SIMD4(0.05, 0.035, 0.03, 1)))
            for s in [Float(-1), 1] {
                let a = sin(m.stride * 1.5 + (s > 0 ? 0 : .pi)) * 0.85 * run
                o.append(Item(shape: .tube, p: at(0, 0.44, s * 0.055), q: q * simd_quatf(angle: .pi + a, axis: P3(0, 0, 1)), s: P3(0.075, 0.44, 0.075) * h, tint: SIMD4(skin * 0.9, 1)))
                o.append(Item(shape: .tube, p: at(0.02 * run, 0.77, s * 0.145), q: q * simd_quatf(angle: s * 0.14, axis: P3(1, 0, 0)) * simd_quatf(angle: .pi - a * 0.8 + (jump > 0 ? 2.6 : 0), axis: P3(0, 0, 1)), s: P3(0.05, 0.33, 0.05) * h, tint: SIMD4(skin, 1)))
            }
        }
        let bs: Float = stadium ? 0.24 : 0.85
        o.append(Item(shape: .ball, p: sim.ball + P3(0, bs * 0.5 - 0.11, 0), s: one * bs, tint: SIMD4(1, 1, 1, 1), ext: SIMD4(0, 0, 0.1, 0)))
        if let i = sim.star { let m = sim.men[i]; o.append(Item(shape: .holo, p: P3(m.p.x, 0.06, m.p.y), s: P3(1.1, 1, 1.1) * big, tint: SIMD4(1, 1, 1, 0.9), ext: SIMD4(1, 0, 0, 0), soft: true, shadow: false)) }
        if let k = card { o.append(Item(shape: .box, p: k.0 + P3(0, big, 0), q: turnY(time * 2), s: P3(1.4, 2, 0.1) * (big * 0.6), tint: cardRed ? SIMD4(0.9, 0.02, 0.02, 1) : SIMD4(1, 0.85, 0.02, 1), ext: SIMD4(0, 0, 0.4, 0), shadow: false)) }
        if stadium { for x in [Float(-70), 70] { for z in [Float(-52), 52] { for i in 0..<4 { o.append(Item(shape: .glow, p: P3(x + Float(i) * 3 - 4.5, 39.5, z), s: P3(2.4, 1.6, 2.4), tint: SIMD4(1, 1, 1, 1), ext: SIMD4(0, 0, 3, 0), shadow: false)) } } } }
        for b in bits { o.append(Item(shape: .box, p: b.p, q: b.q, s: b.s * (stadium ? 0.25 : 0.7), tint: SIMD4(b.tint, 1), ext: SIMD4(0, 0, 0.3, 0), shadow: false)) }
        return o
    }
    private var lastGoal: Int { if case .after(let p, _) = sim.phase, p.kind == .goal { return p.side }; return -1 }

    /// Partida de mentira, para fotos e testes.
    static func sample() -> (Match, MatchDetail) {
        var m = Match(); m.id = "demo"; m.league = "Exemplo"; m.state = .over; m.home = .init(id: "1", name: "Azul", short: "AZU", score: 2, color: P3(0.10, 0.45, 0.85), other: P3(1, 1, 1)); m.away = .init(id: "2", name: "Vermelho", short: "VER", score: 1, color: P3(0.80, 0.06, 0.08), other: P3(1, 1, 1))
        var d = MatchDetail(); d.hasPlaces = true; d.possession = 0.56
        let names = ["Lima", "Souza", "Castro", "Prado", "Nunes", "Rocha", "Teles", "Moraes", "Dias", "Vidal", "Campos"]
        d.teams = (0..<2).map { s in MatchSim.basic.enumerated().map { Starter(name: names[($0 + s * 4) % 11] + (s == 0 ? "" : " Jr"), number: "\($0 + 1)", role: $1) } }
        d.stats = [("Posse %", "56", "44"), ("Chutes", "11", "8"), ("No gol", "5", "3")]
        d.plays = [Play(id: "a", kind: .foul, minute: "4'", clock: 223, side: 1, who: "Vidal Jr", at: SIMD2(-19, -12), to: nil, height: 1, score: nil), Play(id: "b", kind: .saved, minute: "8'", clock: 460, side: 0, who: "Dias", at: SIMD2(34, 9), to: SIMD2(50.5, -1), height: 1, score: nil),
                   Play(id: "c", kind: .goal, minute: "16'", clock: 915, side: 0, who: "Vidal", at: SIMD2(38, -6), to: SIMD2(52.5, 2), height: 1, score: (1, 0)), Play(id: "d", kind: .corner, minute: "29'", clock: 1700, side: 1, who: "", at: SIMD2(-51, 20), to: nil, height: 1, score: nil)]
        return (m, d)
    }
    func demo(_ at: P3, inside: Bool) { spot = at; confirm(eye: P3(0, 0, 0)); receive(Self.sample().1); if inside { toggle() } }
}

/// Plaquinha com o nome de quem está com a bola.
final class TagPanel: Panel {
    override var isChromeless: Bool { true }
    private let l = UILabel()
    init() {
        super.init(appID: "recado", title: "", size: CGSize(width: 420, height: 90), width: 0.09)
        l.frame = bounds; l.textAlignment = .center; l.textColor = .white; l.font = Style.font(58, .heavy); l.adjustsFontSizeToFitWidth = true
        l.layer.shadowOpacity = 0.9; l.layer.shadowRadius = 5; l.layer.shadowOffset = .zero
        content.addSubview(l)
    }
    required init?(coder: NSCoder) { fatalError() }
    func show(_ s: String) { if l.text != s { l.text = s } }
}

/// Lista dos jogos. Procura sozinha toda vez que abre e de meio em meio minuto.
final class FootballPanel: Panel {
    private let pick: (Match) -> Void
    private var all: [Match] = [], tab = Match.State.live, at = 0, timer: Timer?, rows: [UIView] = [], tabs: [VButton] = []
    private let empty = UILabel(), foot = UILabel()
    private static var logos: [String: UIImage] = [:]
    private var up: VButton!, down: VButton!
    static let size = 5
    init(search: Bool = true, _ pick: @escaping (Match) -> Void) {
        self.pick = pick
        super.init(appID: "futebol", title: "Futebol", size: CGSize(width: 980, height: 760), width: 0.62)
        let w = content.bounds.width, h = content.bounds.height
        for (i, n) in ["Ao vivo", "Mais tarde", "Já acabaram"].enumerated() {
            let b = VButton(text: n, size: 27) { [weak self] in self?.tab = Match.State(rawValue: i)!; self?.at = 0; self?.draw() }
            b.frame = CGRect(x: 8 + CGFloat(i) * ((w - 36) / 3 + 10), y: 0, width: (w - 36) / 3, height: 64); content.addSubview(b); tabs.append(b)
        }
        empty.frame = CGRect(x: 40, y: 190, width: w - 80, height: 200); empty.numberOfLines = 0; empty.textAlignment = .center; empty.textColor = .white; empty.font = Style.font(32, .semibold); content.addSubview(empty)
        up = VButton(symbol: "chevron.up", size: 28) { [weak self] in self?.move(-1) }; down = VButton(symbol: "chevron.down", size: 28) { [weak self] in self?.move(1) }
        up.accessibilityLabel = "Anteriores"; down.accessibilityLabel = "Próximos"
        up.frame = CGRect(x: w - 180, y: h - 66, width: 80, height: 60); down.frame = CGRect(x: w - 90, y: h - 66, width: 80, height: 60)
        content.addSubview(up); content.addSubview(down)
        foot.frame = CGRect(x: 14, y: h - 64, width: w - 220, height: 56); foot.textColor = UIColor(white: 1, alpha: 0.6); foot.font = Style.font(21, .medium); foot.numberOfLines = 2; content.addSubview(foot)
        empty.text = "Procurando os jogos…"
        if search { load(); timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.load() } }
        draw()
    }
    required init?(coder: NSCoder) { fatalError() }
    override func willClose() { timer?.invalidate(); timer = nil }
    override func swipe(_ dx: CGFloat) { move(dx < 0 ? 1 : -1) }
    override func scroll(by dy: CGFloat, at p: CGPoint) { roll += dy; if abs(roll) > 130 { move(roll < 0 ? 1 : -1); roll = 0 } }
    private var roll: CGFloat = 0
    private func load() {
        // a rodada de agora e a do dia daqui: perto da meia-noite são duas
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd"
        var got: [Match] = [], left = 2
        for q in ["scoreboard?limit=400", "scoreboard?limit=400&dates=\(f.string(from: Date()))"] { MatchFeed.get(q) { [weak self] d in
            got += d.map(MatchFeed.matches) ?? []; left -= 1
            guard let self, left == 0 else { return }
            guard !got.isEmpty else { if self.all.isEmpty { self.empty.text = "Não consegui buscar os jogos. Veja se o iPhone está com internet. Vou tentar de novo sozinho." }; return }
            self.show(MatchFeed.merge(got))
        } }
    }
    func show(_ m: [Match]) {
        let begin = all.isEmpty
        all = m
        // sem nenhum ao vivo agora: já abre nos que vêm
        if begin, tab == .live, !m.contains(where: { $0.state == .live }) { tab = m.contains { $0.state == .soon } ? .soon : .over }
        draw()
    }
    private var list: [Match] { all.filter { $0.state == tab } }
    private func move(_ d: Int) { let n = max(0, (list.count - 1) / Self.size); let k = max(0, min(n, at + d)); if k != at { at = k; draw() } }
    private func draw() {
        rows.forEach { $0.removeFromSuperview() }; rows = []
        let l = list, w = content.bounds.width
        at = min(at, max(0, (l.count - 1) / Self.size))
        for (i, b) in tabs.enumerated() { b.alpha = i == tab.rawValue ? 1 : 0.55; let n = all.filter { $0.state.rawValue == i }.count; b.label.text = ["Ao vivo", "Mais tarde", "Já acabaram"][i] + (n > 0 ? " (\(n))" : "") }
        empty.isHidden = !l.isEmpty
        if !all.isEmpty { empty.text = ["Nenhum jogo ao vivo agora.", "Nenhum jogo marcado para hoje.", "Nenhum jogo acabou ainda hoje."][tab.rawValue] }
        up.isHidden = at == 0; down.isHidden = (at + 1) * Self.size >= l.count
        foot.text = tab == .live ? "Bolinha verde: chega lance por lance. Sem ela, só placar e gols." : tab == .over ? "Repete o jogo na mesa, lance por lance." : "Abre com a escalação, quando sair."
        for (i, m) in l.dropFirst(at * Self.size).prefix(Self.size).enumerated() {
            let b = VButton { [weak self] in self?.pick(m) }
            b.accessibilityLabel = m.title
            b.frame = CGRect(x: 8, y: 80 + CGFloat(i) * 96, width: w - 16, height: 88)
            func text(_ s: String, _ r: CGRect, _ f: CGFloat, _ wt: UIFont.Weight, _ a: NSTextAlignment, _ c: UIColor = .white) { let t = UILabel(frame: r); t.text = s; t.font = Style.font(f, wt); t.textColor = c; t.textAlignment = a; t.adjustsFontSizeToFitWidth = true; t.minimumScaleFactor = 0.6; t.isUserInteractionEnabled = false; b.addSubview(t) }
            let W = b.bounds.width, mid = W / 2
            text(m.home.name, CGRect(x: 90, y: 6, width: mid - 180, height: 48), 28, .semibold, .right); text(m.away.name, CGRect(x: mid + 90, y: 6, width: mid - 180, height: 48), 28, .semibold, .left)
            text(m.state == .soon ? "x" : "\(m.home.score) x \(m.away.score)", CGRect(x: mid - 80, y: 6, width: 160, height: 48), 36, .bold, .center)
            text(m.state == .live ? "\(m.clock)" : m.state == .soon ? FootballGame.hour(m.date) : "Encerrado", CGRect(x: mid - 110, y: 54, width: 220, height: 28), 21, .bold, .center, m.state == .live ? .systemRed : UIColor(white: 1, alpha: 0.65))
            text(m.league, CGRect(x: mid + 120, y: 54, width: mid - 210, height: 26), 18, .medium, .left, UIColor(white: 1, alpha: 0.55))
            if m.rich { let d = UIView(frame: CGRect(x: mid - 128, y: 62, width: 13, height: 13)); d.backgroundColor = .systemGreen; d.layer.cornerRadius = 6.5; d.isUserInteractionEnabled = false; b.addSubview(d) }
            for (t, x) in [(m.home, CGFloat(18)), (m.away, W - 78)] { let v = UIImageView(frame: CGRect(x: x, y: 14, width: 60, height: 60)); v.contentMode = .scaleAspectFit; b.addSubview(v); Self.logo(t.logo) { v.image = $0 } }
            content.addSubview(b); rows.append(b)
        }
    }
    private static func logo(_ s: String?, _ done: @escaping (UIImage) -> Void) {
        guard let s, let u = URL(string: s) else { return }
        if let i = logos[s] { done(i); return }
        URLSession.shared.dataTask(with: u) { d, _, _ in guard let i = d.flatMap(UIImage.init) else { return }; DispatchQueue.main.async { logos[s] = i; done(i) } }.resume()
    }
}
