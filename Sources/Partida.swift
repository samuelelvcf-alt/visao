import Foundation
import simd

/// Um jogo de futebol da lista.
struct Match {
    struct Team { var id = "", name = "", short = "", score = 0, color = P3(0.8, 0.1, 0.1), other = P3(1, 1, 1), logo: String? }
    enum State: Int { case live, soon, over }
    var id = "", league = "", date = Date.distantPast, state = State.soon, clock = "", home = Team(), away = Team(), rich = false
    var title: String { "\(home.name) x \(away.name)" }
}
/// Lance de verdade. Lugar em metros, com o time da casa atacando para +x.
struct Play {
    enum Kind { case goal, saved, wide, blocked, post, foul, corner, offside, yellow, red, sub, other
        var name: String {
            switch self {
            case .goal: return "GOOOL!"
            case .saved: return "Defendeu!"
            case .wide: return "Pra fora"
            case .blocked: return "Bloqueado"
            case .post: return "NA TRAVE!"
            case .foul: return "Falta"
            case .corner: return "Escanteio"
            case .offside: return "Impedimento"
            case .yellow: return "Cartão amarelo"
            case .red: return "CARTÃO VERMELHO"
            case .sub: return "Substituição"
            case .other: return ""
            }
        }
        var shot: Bool { [.goal, .saved, .wide, .blocked, .post].contains(self) }
    }
    var id: String, kind: Kind, minute: String, clock: Double, side: Int, who: String, at: SIMD2<Float>?, to: SIMD2<Float>?, height: Float, score: (Int, Int)?, penalty = false
}
struct Starter { var name: String, number: String, role: String }
struct MatchDetail { var plays: [Play] = [], teams: [[Starter]] = [[], []], possession: Float = 0.5, stats: [(String, String, String)] = [], hasPlaces = false }

/// Lê os jogos do mundo todo. A fonte é aberta e não pede senha, mas não é oficial: se faltar algo, o app segue com o que veio.
enum MatchFeed {
    static let base = "https://site.api.espn.com/apis/site/v2/sports/soccer/all/"
    typealias J = [String: Any]
    static func color(_ s: Any?) -> P3? {
        guard let h = s as? String, h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        return P3(Float(v >> 16 & 255), Float(v >> 8 & 255), Float(v & 255)) / 255
    }
    private static func num(_ a: Any?) -> Double? { (a as? NSNumber)?.doubleValue ?? (a as? String).flatMap(Double.init) }
    static func matches(_ d: Data) -> [Match] {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? J, let e = j["events"] as? [J] else { return [] }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC")
        return e.compactMap { e in
            guard let id = e["id"] as? String, let c = (e["competitions"] as? [J])?.first, let t = c["competitors"] as? [J], t.count == 2 else { return nil }
            var m = Match(); m.id = id
            m.league = c["altGameNote"] as? String ?? ""
            m.rich = c["playByPlayAvailable"] as? Bool ?? false
            let s = e["date"] as? String ?? ""
            for p in ["yyyy-MM-dd'T'HH:mm'Z'", "yyyy-MM-dd'T'HH:mm:ss'Z'"] { f.dateFormat = p; if let x = f.date(from: s) { m.date = x; break } }
            let st = (e["status"] ?? c["status"]) as? J, ty = st?["type"] as? J
            m.state = ty?["state"] as? String == "in" ? .live : (ty?["state"] as? String == "post" ? .over : .soon)
            m.clock = ty?["name"] as? String == "STATUS_HALFTIME" ? "Intervalo" : (st?["displayClock"] as? String ?? "")
            for q in t {
                let w = q["team"] as? J ?? [:]
                var x = Match.Team()
                x.id = w["id"] as? String ?? ""; x.name = w["displayName"] as? String ?? w["name"] as? String ?? "?"; x.short = w["abbreviation"] as? String ?? String(x.name.prefix(3)).uppercased()
                x.score = Int(num(q["score"]) ?? 0); x.color = color(w["color"]) ?? P3(0.75, 0.1, 0.1); x.other = color(w["alternateColor"]) ?? P3(1, 1, 1); x.logo = w["logo"] as? String
                if q["homeAway"] as? String == "away" { m.away = x } else { m.home = x }
            }
            return m
        }
        .sorted(by: order)
    }
    /// Junta duas buscas sem repetir jogo.
    static func merge(_ m: [Match]) -> [Match] { var s = Set<String>(); return m.filter { s.insert($0.id).inserted }.sorted(by: order) }
    /// Campeonatos que quase todo mundo procura vêm antes.
    static func rank(_ m: Match) -> Int {
        let big = ["fifa world cup", "brazil", "libertadores", "champions league", "sudamericana", "copa america", "euro", "club world cup", "english premier league", "laliga", "italian serie a", "bundesliga", "ligue 1", "europa league", "portugu", "argentin"], l = m.league.lowercased()
        return big.firstIndex { l.contains($0) } ?? big.count
    }
    /// Dia do jogo, como o site usa.
    static func day(_ d: Date) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "America/New_York"); f.dateFormat = "yyyyMMdd"; return f.string(from: d) }
    /// Ao vivo primeiro (os que mandam lances na frente), depois os próximos, depois os que acabaram há menos tempo.
    private static func order(_ a: Match, _ b: Match) -> Bool {
            if a.state != b.state { return a.state.rawValue < b.state.rawValue }
            if a.rich != b.rich, a.state != .soon { return a.rich }
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            return a.state == .over ? a.date > b.date : a.date < b.date
    }
    static func kind(_ s: String) -> Play.Kind {
        let t = s.lowercased()
        if t.contains("penalty"), t.contains("scored") { return .goal }
        if t.contains("penalty"), t.contains("saved") { return .saved }
        if t.contains("penalty"), t.contains("miss") { return .wide }
        if t.contains("goal kick") { return .other }
        if t.contains("goal") { return .goal }
        if t.contains("woodwork") || t.contains("post") { return .post }
        if t.contains("on target") || t.contains("save") { return .saved }
        if t.contains("off target") { return .wide }
        if t.contains("blocked") { return .blocked }
        if t.contains("corner") { return .corner }
        if t.contains("offside") { return .offside }
        if t.contains("red card") { return .red }
        if t.contains("yellow") { return .yellow }
        if t.contains("substitution") { return .sub }
        if t.contains("foul") { return .foul }
        return .other
    }
    /// De "0 a 100, atacando" para metros no campo.
    static func place(_ x: Any?, _ y: Any?, side: Int) -> SIMD2<Float>? {
        guard let a = num(x), let b = num(y), a > 0 || b > 0 else { return nil }
        let p = SIMD2<Float>(Float(a) / 100 * 105 - 52.5, 34 - Float(b) / 100 * 68)
        return side == 0 ? p : -p
    }
    static func score(_ s: String, _ m: Match) -> (Int, Int)? {
        func after(_ n: String) -> Int? { guard let r = s.range(of: n + " ", options: .backwards) else { return nil }; return Int(s[r.upperBound...].prefix { $0.isNumber }) }
        guard let a = after(m.home.name), let b = after(m.away.name) else { return nil }
        return (a, b)
    }
    static func detail(_ d: Data, _ m: Match) -> MatchDetail? {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? J else { return nil }
        var o = MatchDetail(), seen = Set<String>()
        var raw = (j["commentary"] as? [J] ?? []).compactMap { c -> (J, String)? in (c["play"] as? J).map { ($0, c["text"] as? String ?? "") } }
        raw += (j["keyEvents"] as? [J] ?? []).map { ($0, $0["text"] as? String ?? "") }
        for (p, line) in raw {
            guard let id = (p["id"] as? String) ?? num(p["id"]).map({ "\($0)" }), seen.insert(id).inserted else { continue }
            let k = kind((p["type"] as? J)?["text"] as? String ?? ""), t = p["team"] as? J
            guard k != .other else { continue }
            let name = t?["displayName"] as? String ?? "", tid = t?["id"] as? String ?? ""
            let side = tid == m.away.id && !tid.isEmpty || name == m.away.name ? 1 : 0
            let c = p["clock"] as? J, text = (p["text"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? line
            let who = (((p["participants"] as? [J])?.first)?["athlete"] as? J)?["displayName"] as? String ?? ""
            let at = place(p["fieldPositionX"], p["fieldPositionY"], side: side), to = place(p["fieldPosition2X"], p["fieldPosition2Y"], side: side)
            if at != nil { o.hasPlaces = true }
            o.plays.append(Play(id: id, kind: k, minute: c?["displayValue"] as? String ?? "", clock: num(c?["value"]) ?? 0, side: side, who: who, at: at, to: to, height: k == .post ? 2.4 : 0.9, score: k == .goal ? score(text, m) : nil,
                                penalty: ((p["type"] as? J)?["text"] as? String ?? "").lowercased().contains("penalty")))
        }
        o.plays.sort { $0.clock < $1.clock }
        for r in j["rosters"] as? [J] ?? [] {
            let s = r["homeAway"] as? String == "away" ? 1 : 0
            o.teams[s] = (r["roster"] as? [J] ?? []).filter { $0["starter"] as? Bool == true }.map {
                let a = $0["athlete"] as? J
                return Starter(name: a?["displayName"] as? String ?? "", number: $0["jersey"] as? String ?? "", role: ($0["position"] as? J)?["abbreviation"] as? String ?? "")
            }
        }
        var by: [[String: String]] = [[:], [:]]
        for t in (j["boxscore"] as? J)?["teams"] as? [J] ?? [] {
            let away = t["homeAway"] as? String == "away" || (t["team"] as? J)?["id"] as? String == m.away.id
            for s in t["statistics"] as? [J] ?? [] { if let n = s["name"] as? String { by[away ? 1 : 0][n] = s["displayValue"] as? String ?? "" } }
        }
        if let a = by[0]["possessionPct"].flatMap(Float.init), let b = by[1]["possessionPct"].flatMap(Float.init), a + b > 1 { o.possession = a / (a + b) }
        for (n, k) in [("Posse %", "possessionPct"), ("Chutes", "totalShots"), ("No gol", "shotsOnTarget"), ("Escanteios", "wonCorners"), ("Faltas", "foulsCommitted"), ("Amarelos", "yellowCards")] { if let a = by[0][k], let b = by[1][k] { o.stats.append((n, a, b)) } }
        return o
    }
    /// Busca pela internet. Volta na fila principal.
    static func get(_ path: String, _ done: @escaping (Data?) -> Void) {
        guard let u = URL(string: base + path) else { done(nil); return }
        var r = URLRequest(url: u); r.cachePolicy = .reloadIgnoringLocalCacheData; r.timeoutInterval = 15
        URLSession.shared.dataTask(with: r) { d, a, _ in
            let ok = (a as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async { done(ok ? d : nil) }
        }.resume()
    }
}

/// A partida em cima da mesa. Os lances são os de verdade; entre um e outro, os times trocam passes.
/// Nunca inventa chute, falta nem gol.
struct MatchSim {
    struct Man { var name: String, number: String, side: Int, keeper: Bool, base: SIMD2<Float>, p: SIMD2<Float>, v = SIMD2<Float>(0, 0), face: Float = 0, stride: Float = 0 }
    private(set) var men: [Man] = []
    private(set) var ball = P3(0, 0.11, 0)
    private(set) var holder: Int?
    private var flight: (from: P3, to: P3, t: Float, time: Float, arc: Float, who: Int?)?
    private var wait: Float = 1.2
    var possession: Float = 0.5
    enum Phase { case open, build(Play, Float), act(Play, Float), after(Play, Float) }
    private(set) var phase = Phase.open
    private(set) var queue: [Play] = []
    private(set) var events: [Play] = []
    private var gap: Float = 0, turn = 0
    private var rng: UInt64 = 88172645463325252
    /// Tempo entre um lance e outro quando há fila.
    var pause: Float = 3.5

    init(_ teams: [[Starter]] = [[], []]) { for s in 0..<2 { men += Self.line(teams.count > s ? teams[s] : [], side: s) }; reset(kick: 0) }

    private mutating func r(_ a: Float, _ b: Float) -> Float { rng ^= rng << 13; rng ^= rng >> 7; rng ^= rng << 17; return a + (b - a) * Float(rng >> 40) / Float(1 << 24) }
    /// Posição na escalação ("CD-L", "RB", "CM") para o lugar no campo: fundo (0 a 1) e lado (-1 esquerda, 1 direita).
    static func spot(_ role: String) -> SIMD2<Float> {
        let r = role.uppercased(), left = r.hasPrefix("L") || r.hasSuffix("-L"), right = r.hasPrefix("R") || r.hasSuffix("-R"), wide = r.hasPrefix("L") || r.hasPrefix("R")
        let core = r.replacingOccurrences(of: "-L", with: "").replacingOccurrences(of: "-R", with: "")
        var x: Float = 0.50
        switch core {
        case "G", "GK": return SIMD2(0.03, 0)
        case "RB", "LB", "CB", "CD", "D", "SW": x = 0.22
        case "RWB", "LWB", "WB": x = 0.34
        case "DM", "LDM", "RDM", "CDM": x = 0.38
        case "AM", "CAM", "LAM", "RAM": x = 0.64
        case "RF", "LF", "RW", "LW": x = 0.74
        case "F", "CF", "ST", "S": x = 0.80
        default: x = 0.50
        }
        return SIMD2(x, (left ? -1 : right ? 1 : 0) * (wide ? 0.74 : 0.30))
    }
    static let basic: [String] = ["G", "RB", "CD-R", "CD-L", "LB", "CM-R", "CM", "CM-L", "RF", "F", "LF"]
    private static func line(_ t: [Starter], side: Int) -> [Man] {
        var l = t.count == 11 ? t : basic.enumerated().map { Starter(name: "", number: "\($0 + 1)", role: $1) }
        if !l.contains(where: { ["G", "GK"].contains($0.role.uppercased()) }) { l[0].role = "G" }
        var used: [SIMD2<Float>] = []
        return l.map { s in
            var q = spot(s.role), n = 0
            // dois na mesma posição: abre um para cada lado
            while used.contains(where: { simd_length(($0 - q) * SIMD2(1, 0.6)) < 0.09 }), n < 8 { n += 1; q.y += (n % 2 == 0 ? 1 : -1) * 0.24 * Float(n); q.y = max(-0.9, min(0.9, q.y)) }
            used.append(q)
            // o lado direito de quem ataca para +x é +z
            let p = SIMD2(q.x * 105 - 52.5, q.y * 34), w = side == 0 ? p : -p
            return Man(name: s.name, number: s.number, side: side, keeper: q.x < 0.1, base: w, p: w)
        }
    }
    mutating func reset(kick side: Int) {
        for i in men.indices { let k: Float = men[i].side == 0 ? 1 : -1; var b = men[i].base; if b.x * k > -1 { b.x = -k * (2 + abs(b.x) * 0.12) }; men[i].p = b; men[i].v = .zero; men[i].face = k > 0 ? 0 : .pi }
        turn = side
        let f = men.indices.filter { men[$0].side == side && !men[$0].keeper }.max { men[$0].base.x * (side == 0 ? 1 : -1) < men[$1].base.x * (side == 0 ? 1 : -1) } ?? 0
        men[f].p = SIMD2(side == 0 ? -0.6 : 0.6, 0); ball = P3(0, 0.11, 0); holder = f; flight = nil; wait = 1.5; phase = .open
    }
    mutating func add(_ p: [Play]) { queue += p }
    mutating func clearQueue() { queue = []; phase = .open; gap = 99 }
    mutating func hurry() { gap = 99; if case .after(let p, _) = phase { phase = .after(p, 99) } }
    var busy: Bool { if case .open = phase { return !queue.isEmpty }; return true }
    /// Quem está com a bola (ou vai receber).
    var star: Int? { holder ?? flight?.who }

    private func near(_ q: SIMD2<Float>, side: Int?, keeper: Bool = false, but: Int? = nil) -> Int? {
        men.indices.filter { (side == nil || men[$0].side == side) && (keeper || !men[$0].keeper) && $0 != but }.min { simd_length_squared(men[$0].p - q) < simd_length_squared(men[$1].p - q) }
    }
    static func same(_ a: String, _ b: String) -> Bool { !a.isEmpty && (a == b || a.split(separator: " ").last.map(String.init) == b.split(separator: " ").last.map(String.init)) }
    private mutating func kick(_ to: P3, speed: Float, arc: Float, who: Int?) {
        let d = simd_length(P3(to.x - ball.x, 0, to.z - ball.z))
        flight = (ball, to, 0, max(0.18, d / speed), arc, who); holder = nil
    }
    private mutating func pass() {
        guard let h = holder else { return }
        let me = men[h], s = me.side, k: Float = s == 0 ? 1 : -1
        // perde a bola de vez em quando; quem tem mais posse perde menos
        let mine = s == 0 ? possession : 1 - possession
        if r(0, 1) < 0.26 * (1 - mine) * 2, let o = near(me.p + SIMD2(k * 9, r(-8, 8)), side: 1 - s) { turn = 1 - s; let q = men[o].p; kick(P3(q.x, 0.11, q.y), speed: 15, arc: 0.4, who: o); return }
        var best: (Int, Float)?
        for i in men.indices where men[i].side == s && i != h && !(men[i].keeper && me.p.x * k > -20) {
            let d = simd_length(men[i].p - me.p); guard d > 4, d < 38 else { continue }
            // longe do gol dos outros: chute só quando for de verdade
            let ahead = (men[i].p.x - me.p.x) * k, deep: Float = men[i].p.x * k > 34 ? 14 : 0, free = men.filter { $0.side != s }.map { simd_length($0.p - men[i].p) }.min() ?? 9
            let v = ahead * 0.35 + min(free, 8) * 1.1 - abs(d - 14) * 0.35 - deep + r(0, 13)
            if v > best?.1 ?? -.infinity { best = (i, v) }
        }
        guard let (i, _) = best else { wait = 0.8; return }
        let d = simd_length(men[i].p - me.p), q = men[i].p + men[i].v * min(1, d / 15)
        kick(P3(q.x, 0.11, q.y), speed: d > 24 ? 19 : 14, arc: d > 24 ? 4.5 : 0.15, who: i)
    }

    mutating func update(_ dt: Float) {
        var goal: [Int: SIMD2<Float>] = [:]
        gap += dt
        switch phase {
        case .open:
            if !queue.isEmpty, gap > pause {
                let p = queue.removeFirst(); phase = .build(p, 0); turn = p.side
                if p.kind == .sub || (p.at == nil && !p.kind.shot && p.kind != .corner) { events.append(p); phase = .after(p, 1.6) }
            }
        case .build(let p, let t):
            let k: Float = p.side == 0 ? 1 : -1
            var at = p.at ?? SIMD2(k * 38, 0)
            if p.kind == .corner { at = SIMD2(k * 52, (p.at?.y ?? 1) >= 0 ? 33.6 : -33.6) }
            if p.penalty { at = SIMD2(k * 41.5, 0) }
            let who = men.firstIndex { $0.side == p.side && Self.same($0.name, p.who) } ?? near(at, side: p.side) ?? 0
            goal[who] = at
            phase = .build(p, t + dt)
            // corre até o lugar de verdade; se for longe, aparece perto
            let far = simd_length(men[who].p - at)
            if far > 26 { let d = simd_normalize(men[who].p - at); men[who].p = at + d * 26 }
            if holder != who, flight?.who != who, far < 12 || t > 1.6 { kick(P3(at.x, 0.11, at.y), speed: 20, arc: 1.5, who: who) }
            if (holder == who && far < 1.2) || t > 6 {
                men[who].p = at; ball = P3(at.x, 0.11, at.y); holder = who; flight = nil
                events.append(p); phase = .act(p, 0)
                if p.kind.shot {
                    let end = p.to ?? SIMD2(k * 52.5, 0), miss = p.kind == .wide
                    var e = P3(p.kind == .goal ? k * 53.6 : end.x, p.kind == .blocked ? 0.5 : p.height, end.y)
                    if p.kind == .goal { e.z = max(-3.3, min(3.3, e.z)) }
                    if p.kind == .post { e = P3(k * 52.5, 1.6, (end.y >= 0 ? 3.66 : -3.66)) }
                    if miss { e = P3(k * 56, 1.8, abs(end.y) < 4.4 ? (end.y >= 0 ? 5 : -5) : end.y) }
                    kick(e, speed: 25, arc: miss ? 1.6 : 0.6, who: nil)
                } else if p.kind == .corner { kick(P3(k * 44, 1.7, r(-5, 5)), speed: 19, arc: 5, who: nil) }
            }
        case .act(let p, let t):
            phase = .act(p, t + dt)
            if flight == nil || t > 3 { phase = .after(p, 0) }
        case .after(let p, let t):
            let k: Float = p.side == 0 ? 1 : -1
            phase = .after(p, t + dt)
            if p.kind == .goal { // comemoração no canto
                let c = SIMD2<Float>(k * 46, ball.z >= 0 ? 29 : -29)
                for (n, i) in men.indices.filter({ men[$0].side == p.side && !men[$0].keeper }).enumerated() { let a = Float(n) * 0.63; goal[i] = c + SIMD2(cos(a), sin(a)) * (1.2 + Float(n % 3)) }
            }
            if t > (p.kind == .goal ? 6 : p.kind == .foul || p.kind == .yellow || p.kind == .red ? 1.8 : 1.0) {
                gap = 0
                if p.kind == .goal { reset(kick: 1 - p.side); return }
                phase = .open
                // quem fica com a bola depois do lance
                switch p.kind {
                case .saved, .wide, .post: turn = 1 - p.side; if let g = men.firstIndex(where: { $0.side == turn && $0.keeper }) { holder = g; flight = nil; wait = 1.4 }
                case .foul, .offside: turn = 1 - p.side; holder = near(SIMD2(ball.x, ball.z), side: turn); flight = nil; wait = 1.2
                default: if holder == nil { holder = near(SIMD2(ball.x, ball.z), side: p.kind == .corner || p.kind == .blocked ? 1 - p.side : p.side); if let h = holder { turn = men[h].side }; flight = nil; wait = 0.8 }
                }
            }
        }
        // a bola
        if var f = flight {
            f.t += dt; let k = min(1, f.t / f.time)
            if let w = f.who { f.to.x += (men[w].p.x - f.to.x) * min(1, dt * 4); f.to.z += (men[w].p.y - f.to.z) * min(1, dt * 4) }
            ball = f.from + (f.to - f.from) * k; ball.y += f.arc * 4 * k * (1 - k)
            if k >= 1 { flight = nil; if let w = f.who { holder = w; turn = men[w].side; wait = r(0.7, 2.2) } } else { flight = f }
        } else if let h = holder {
            let d = SIMD2(cos(men[h].face), -sin(men[h].face)), q = men[h].p + d * 0.55
            ball += (P3(q.x, 0.11, q.y) - ball) * min(1, dt * 12)
        } else { ball.y += (0.11 - ball.y) * min(1, dt * 5) }
        if case .open = phase, holder != nil { wait -= dt; if wait < 0 { pass() } } else if case .open = phase, flight == nil { holder = near(SIMD2(ball.x, ball.z), side: nil); wait = 0.8 }
        // os times
        let b = SIMD2(ball.x, ball.z)
        var hunt: [Int] = []
        if let h = star { let s = men[h].side; hunt = Array(men.indices.filter { men[$0].side != s && !men[$0].keeper }.sorted { simd_length_squared(men[$0].p - b) < simd_length_squared(men[$1].p - b) }.prefix(1)) }
        for i in men.indices {
            let m = men[i], k: Float = m.side == 0 ? 1 : -1, attack = turn == m.side
            var to: SIMD2<Float>
            if let g = goal[i] { to = g }
            else if m.keeper { to = SIMD2(-k * (50.5 - max(0, min(1, (b.x * k + 52.5) / 105)) * 9), max(-3, min(3, b.y * 0.12))) }
            else if i == holder, case .open = phase { to = m.p + SIMD2(k * (m.p.x * k > 30 ? -2 : 6), m.p.y > 0 ? -1.2 : 1.2) }
            else if flight?.who == i { to = SIMD2(flight!.to.x, flight!.to.z) }
            else if hunt.contains(i) { to = b + SIMD2(-k * 1.1, 0) }
            else {
                // o time inteiro acompanha a bola, junto
                to = SIMD2(m.base.x * 0.62 + b.x * 0.50 + k * (attack ? 5 : -4), m.base.y * (attack ? 0.95 : 0.72) + b.y * 0.30)
                to += SIMD2(sin(ball.x * 0.11 + Float(i) * 1.7), cos(ball.z * 0.13 + Float(i) * 2.3)) * 1.6
            }
            to = simd_clamp(to, SIMD2(-52, -33.5), SIMD2(52, 33.5))
            let d = to - m.p, l = simd_length(d), sprint = goal[i] != nil || hunt.contains(i) || flight?.who == i
            var top: Float = i == holder && goal[i] == nil ? 3.6 : sprint ? 7.6 : min(5.4, 1.0 + l * 0.55); if l < 0.4 { top = 0 }
            let want = l > 1e-3 ? d / l * min(top, l * 2.5) : .zero
            men[i].v += (want - m.v) * min(1, dt * 3.5)
            men[i].p += men[i].v * dt
            let s = simd_length(men[i].v)
            men[i].stride += s * dt * 2.1
            let look = s > 0.7 ? men[i].v : b - m.p
            if simd_length(look) > 0.3 { var a = atan2(-look.y, look.x) - men[i].face; a -= 2 * .pi * (a / (2 * .pi)).rounded(); men[i].face += a * min(1, dt * 7) }
        }
        // ninguém em cima de ninguém
        for i in men.indices { for j in (i + 1)..<max(i + 1, men.count) { let d = men[i].p - men[j].p, l = simd_length(d); if l < 0.8, l > 1e-4 { let q = d / l * (0.8 - l) * 0.5; men[i].p += q; men[j].p -= q } } }
    }
    mutating func take() -> [Play] { defer { events = [] }; return events }
}
