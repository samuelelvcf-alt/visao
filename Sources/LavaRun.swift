import Foundation
import simd

/// O chão é lava: lê a sala, põe lava só onde o chão está livre e faz uma pista com obstáculos.
final class LavaRunGame: SceneArena, Placeable, Buttoned {
    let id: Float = 36
    var floor: Float = 1.3 { didSet { guard stage == .scan else { return }; if abs(map.floorY + floor) > 0.06 { map.clearAll() }; map.floorY = -floor } }
    /// O ARKit já achou o chão.
    var floorSeen = false
    var wall: Float = 2.4, events: [String] = []
    private(set) var time: Float = 0
    enum Stage { case scan, model, start, finish, ready, run, won, lost }
    private(set) var stage = Stage.scan
    let map = RoomMap()
    /// O aparelho tem que ler a sala agora.
    var wantsScan: Bool { stage == .scan }
    var spot: P3?
    var needsSpot: Bool { stage == .start || stage == .finish || marking }
    private(set) var marking = false

    struct Stone { var p: P3, r: Float, seed: Float }
    enum Trap { case axe(P3, P3, Float), bar(P3, Float), jet(P3, Float) } // eixo de cima e lado; meio; lugar — e o tempo de cada um
    private(set) var stones: [Stone] = [], traps: [Trap] = []
    private(set) var begin: P3?, end: P3?
    private var hands = HandPair(), smoke = Smoke(), clock: Float = 0, shown: Float = 0, scanTime: Float = 0, off: Float = 0, hurt: Float = 0, safe: Float = 0, cool: Float = 0, count = 0
    private(set) var lives = 3, best = UserDefaults.standard.float(forKey: "lavarun.recorde")
    private var text = "", textTime: Float = 0, lavaVersion = 0, refreshAt: Float = 0, sizzle: Float = 0, away: Float = 0, sweep = 0
    private var bits: [Chunk] = []
    private(set) var balloon: (p: P3, v: P3)?
    var wantsBalloon = false
    private(set) var hits = 0
    static let need: Float = 2.2
    init() { map.floorY = -1.3 }

    private func say(_ s: String, _ t: Float = 2.5) { text = s; textTime = t }
    var progress: Float { min(1, min(map.area / 5, 1) * 0.55 + Float(map.sides) / 12 * 0.45) }

    var buttons: [ArenaButton] {
        switch stage {
        case .scan: return map.area > Self.need ? [ArenaButton(symbol: "checkmark", title: { "Pronto, já mostrei tudo" }, big: true) { [weak self] in self?.endScan() }] : []
        case .model: return []
        case .start, .finish: return [ArenaButton(symbol: "exclamationmark.triangle.fill", title: { [weak self] in self?.marking == true ? "Terminei de marcar" : "Marcar perigo" }) { [weak self] in self?.toggleMark() }, ArenaButton(symbol: "balloon.fill", title: { [weak self] in self?.wantsBalloon == true ? "Com balão" : "Sem balão" }) { [weak self] in self?.wantsBalloon.toggle() }, ArenaButton(symbol: "viewfinder", title: { "Ler de novo" }) { [weak self] in self?.rescan() }]
        case .ready: return [ArenaButton(symbol: "play.fill", title: { "COMEÇAR" }, big: true) { [weak self] in self?.go() }]
        case .run: return []
        case .won, .lost: return [ArenaButton(symbol: "play.fill", title: { "DE NOVO" }, big: true) { [weak self] in self?.go() }, ArenaButton(symbol: "mappin", title: { "Outra pista" }) { [weak self] in self?.pickAgain() }, ArenaButton(symbol: "viewfinder", title: { "Ler de novo" }) { [weak self] in self?.rescan() }]
        }
    }
    private func toggleMark() { marking.toggle(); say(marking ? "Clique em cada lugar onde você não pode pisar" : "", 5) }
    private func rescan() { stage = .scan; scanTime = 0; stones = []; traps = []; begin = nil; end = nil; lavaVersion += 1; marking = false; say("Mostre a sala de novo") }
    private func pickAgain() { stage = .start; begin = nil; end = nil; stones = []; traps = []; lavaVersion += 1; spot = nil; cool = 0; bits = []; balloon = nil }
    func endScan() { map.refresh(); guard map.area > Self.need else { say("Preciso ver mais chão livre", 4); return }; stage = .model; shown = 0; events += ["ponto", "portal"]; say("Sala lida! \(Int(map.area)) m² de chão livre", 4) }

    func confirm(eye: P3) {
        guard let s = spot else { return }
        if marking { map.mark(s); events.append("clique"); say("Marcado. Aí não vai ter pedra", 2); return }
        guard let p = map.nearest(s, gap: 0.24) ?? map.nearest(s, gap: 0.18) else { say("Aí não dá: tem móvel perto ou eu não vi o chão", 3); events.append("dor"); return }
        if stage == .start { begin = p; stage = .finish; spot = nil; say("Agora clique onde vai ser o FINAL", 5); events.append("ponto") }
        else if stage == .finish, let b = begin {
            guard simd_length(p - b) > 1.0 else { say("O final tem que ficar a pelo menos 1 metro do começo", 3); events.append("dor"); return }
            if build(b, p) { end = p; stage = .ready; say("Vá até o começo e aperte COMEÇAR", 6); events += ["ponto", "fogo", "som:30"] } else { say("Não achei caminho livre entre os dois. Escolha outro final", 4); events.append("dor") }
        }
    }
    /// Pedras no caminho livre e obstáculos entre elas.
    func build(_ a: P3, _ b: P3) -> Bool {
        let gap: Float = map.path(a, b, gap: 0.24).isEmpty ? 0.17 : 0.24
        var road = map.path(a, b, gap: gap); guard road.count > 2 else { return false }
        func length(_ r: [P3]) -> Float { zip(r, r.dropFirst()).reduce(0) { $0 + simd_length($1.0 - $1.1) } }
        // pista curta: dá uma volta pela sala
        if length(road) < 4.5 {
            var top = road
            for _ in 0..<26 { let k = Int.random(in: 0..<map.clear.count); guard map.clear[k] >= gap else { continue }
                let c = RoomMap.center(k), m = P3(c.x, map.floorY, c.y), r1 = map.path(a, m, gap: gap), r2 = map.path(m, b, gap: gap); guard !r1.isEmpty, !r2.isEmpty else { continue }
                // a volta não pode passar por cima de si mesma
                let cross = r1.dropLast(8).contains { p in r2.dropFirst(8).contains { simd_length($0 - p) < 0.42 } }
                let r = r1 + r2.dropFirst(); if !cross, length(r) > length(top), length(r) < 9 { top = r } }
            road = top
        }
        stones = [Stone(p: a, r: min(0.34, max(0.2, map.room(a.x, a.z))), seed: 1)]
        var walked: Float = 0, last = a, i = 0
        let total = length(road), step = total / max(1, (total / 0.46).rounded())
        // uma pedra a cada passo certinho, inclusive o último
        for r in road.dropFirst() {
            let seg: Float = simd_length(r - last); guard seg > 1e-5 else { continue }
            while walked + seg >= step * Float(i + 1), Float(i + 1) * step < total - step * 0.5 {
                i += 1; let t: Float = (step * Float(i) - walked) / seg, p: P3 = last + (r - last) * t
                let c = map.room(p.x, p.z), s: Float = i % 2 == 0 ? 0.035 : -0.035, q: P3 = p + P3(s, 0, -s)
                stones.append(Stone(p: map.room(q.x, q.z) >= gap ? q : p, r: min(0.21, max(0.16, c)), seed: Float(i) + 2))
            }
            walked += seg; last = r
        }
        stones.append(Stone(p: b, r: min(0.34, max(0.2, map.room(b.x, b.z))), seed: 99))
        // obstáculos: um a cada três pedras, longe do começo e do fim
        traps = []
        var kind = Int.random(in: 0...2), k = 2
        while k < stones.count - 1 {
            let p = stones[k].p, q = stones[k - 1].p, f = simd_normalize(p - q + P3(1e-4, 0, 0)), side = P3(-f.z, 0, f.x), m = (p + q) * 0.5
            // machado e barra não alcançam quem está no começo ou no fim
            func far(_ c: P3, _ r: Float) -> Bool { [a, b].allSatisfy { simd_length(SIMD2($0.x - c.x, $0.z - c.z)) > r } }
            var s1 = side; if !far(m + side * 0.75, 1.6) { s1 = -side }
            var pick = kind % 3; if pick == 1, !far(m + s1 * 0.75, 1.6) { pick = 0 }; if pick == 0, !far(m, 0.55) || !far(m + side * 0.9, 0.5) || !far(m - side * 0.9, 0.5) { pick = 2 }
            switch pick {
            case 0: traps.append(.axe(P3(m.x, map.floorY + 2.35, m.z), side, uni(0, 6)))
            case 1: traps.append(.bar(m + s1 * 0.75 + P3(0, 1.15, 0), uni(0, 6)))
            default: traps.append(.jet(m, uni(0, 4)))
            }
            kind += 1; k += 3
        }
        lavaVersion += 1
        return true
    }
    func go() { guard end != nil else { return }; stage = .run; clock = -3.2; count = 4; lives = 3; hits = 0; hurt = 0; safe = 0; cool = 0; off = 0; bits = []; smoke = Smoke(); smoke.limit = 170; balloon = nil; say("Fique na primeira pedra", 2) }

    /// Ponta do machado agora.
    static func blade(_ top: P3, _ side: P3, _ t: Float) -> (P3, Float) { let a = 0.95 * sin(t * 2 * .pi / 3.2); return (top + side * (sin(a) * 1.35) - P3(0, cos(a) * 1.35, 0), a) }
    static func jetOn(_ t: Float) -> Float { let k = t.truncatingRemainder(dividingBy: 4.4); return k < 2.4 ? 0 : (k < 2.9 ? 0.25 : 1) }
    /// Direção da barra de fogo.
    static func bar(_ t: Float) -> P3 { let a = t * 2 * .pi / 6.5; return P3(cos(a), 0, sin(a)) }
    static let barLength: Float = 1.15

    func onStone(_ x: Float, _ z: Float) -> Bool { stones.contains { simd_length(SIMD2($0.p.x - x, $0.p.z - z)) < $0.r + 0.13 } }

    func update(dt: Float, eye: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt; hands.update(g, eye: eye, dt: dt); smoke.update(dt); hurt = max(0, hurt - dt * 1.7); safe -= dt
        if textTime < 0 { text = "" }
        for i in bits.indices { bits[i].life -= dt; bits[i].v.y -= 2.2 * dt; bits[i].v *= 1 - 0.8 * dt; bits[i].p += bits[i].v * dt; bits[i].q = spin(bits[i].q, bits[i].w, dt) }
        bits.removeAll { $0.life < 0 || $0.p.y < -floor }
        switch stage {
        case .scan:
            scanTime += dt; map.walk(eye); refreshAt -= dt
            if refreshAt <= 0 { refreshAt = 0.6; map.refresh() }
            if Int(scanTime / 1.7) != sweep { sweep = Int(scanTime / 1.7); events.append("toque") }
            if textTime < 0 { text = !floorSeen ? "Aponte para o chão para eu achar a altura" : map.area < 0.6 ? "Aponte para o chão e ande devagar" : (map.sides < 9 ? "Vire e dê uns passos: mostre chão, móveis e paredes" : "Quase! Mostre os cantos que faltam"); textTime = 0.3 }
            if progress >= 1, scanTime > 10 { endScan() }
        case .model:
            shown += dt; if shown > 6 { stage = .start; spot = nil; say("Clique no chão onde vai ser o COMEÇO", 6) }
        case .start, .finish:
            if textTime < 0 { text = marking ? "Clique onde não pode pisar" : (stage == .start ? "Clique no chão: COMEÇO" : "Clique no chão: FINAL") }
            if hands.h.contains(where: { $0.began || $0.poked }) { confirm(eye: eye) }
        case .ready:
            if let b = begin, textTime < 0 { text = simd_length(SIMD2(b.x - eye.x, b.z - eye.z)) < 0.55 ? "Aperte COMEÇAR" : "Vá até a pedra verde" }
        case .run: race(dt, eye)
        case .won: cool += dt * 1.6
        case .lost: break
        }
        warn(eye)
    }
    /// Móvel ou parede perto: avisa antes de qualquer coisa do jogo.
    private func warn(_ eye: P3) {
        guard stage == .run || stage == .ready else { return }
        away = map.room(eye.x, eye.z)
        if away < 0.10 { text = "CUIDADO! Móvel ou parede perto"; textTime = 0.3 }
    }
    private func damage(_ s: String, _ e: [String]) {
        guard safe <= 0 else { return }
        lives -= 1; hits += 1; hurt = 1; safe = 2.4; say(s, 2); events += e
        if lives <= 0 { stage = .lost; say("A lava ganhou! Aperte DE NOVO", 9); events.append("sino") }
    }
    private func race(_ dt: Float, _ eye: P3) {
        clock += dt
        if clock < 0 { let n = Int((-clock).rounded(.up)); if n < count, n <= 3 { count = n; say("\(n)", 1); events.append("bola") }; return }
        if count > 0 { count = 0; say("JÁ! Devagar, um passo de cada vez", 3); events.append("sino"); if wantsBalloon { balloon = (eye + P3(0, 0.25, 0) + simd_normalize(P3((end ?? eye).x - eye.x, 0, (end ?? eye).z - eye.z) + P3(1e-4, 0, 0)) * 0.55, P3(0, 0.1, 0)) } }
        let body = SIMD2(eye.x, eye.z)
        // pé na lava
        if onStone(eye.x, eye.z) { off = 0 } else { off += dt; sizzle -= dt; if sizzle < 0 { sizzle = 0.4; events.append("sopro") }; if textTime < 0.4 { say("Saiu da pedra! Volte!", 0.4) }; if off > 1.1 { off = 0; damage("Queimou o pé!", ["dor", "fogo"]) } }
        for t in traps {
            switch t {
            case .axe(let top, let side, let o):
                let (p, a) = Self.blade(top, side, clock + o)
                if simd_length(SIMD2(p.x, p.z) - body) < 0.24, abs(a) < 0.75 { damage("O machado pegou você!", ["corte", "dor"]) }
            case .bar(let c, let o):
                let d = Self.bar(clock + o), v = body - SIMD2(c.x, c.z), k = max(0, min(Self.barLength, v.x * d.x + v.y * d.z)), q = SIMD2(c.x + d.x * k, c.z + d.z * k)
                // abaixado passa por baixo
                if simd_length(q - body) < 0.17, eye.y > c.y - 0.12 { damage("A barra de fogo queimou!", ["dor", "fogo"]) }
            case .jet(let p, let o):
                if Self.jetOn(clock + o) >= 1 {
                    if uni(0, 1) < dt * 30 { smoke.add(p + rnd3(0.05), P3(uni(-0.1, 0.1), 2.4, uni(-0.1, 0.1)), size: 0.16, grow: 0.32, life: 0.75, heat: 1, tint: P3(0.25, 0.2, 0.18), alpha: 0.9) }
                    if simd_length(SIMD2(p.x, p.z) - body) < 0.2 { damage("Pegou fogo!", ["dor", "fogo"]) }
                } else if Self.jetOn(clock + o) > 0, uni(0, 1) < dt * 14 { smoke.add(p, P3(0, 0.5, 0), size: 0.06, grow: 0.08, life: 0.35, heat: 1, tint: P3(0.25, 0.2, 0.18), alpha: 0.8); if uni(0, 1) < 0.2 { events.append("sopro") } }
            }
        }
        if var b = balloon {
            b.v.y -= 0.32 * dt; b.v *= 1 - 1.4 * dt
            for h in hands.h where h.on { let a = aside(b.p, eye: eye, hand: h.palm); if a.off < 0.19, abs(a.along) < 0.35, simd_length(h.palmV) > 0.15 || a.off < 0.12 { var d = b.p - h.palm; d.y = abs(d.y) + 0.12; b.v = simd_normalize(d) * max(0.55, min(1.5, simd_length(h.palmV) * 0.8)); events.append("bola") } }
            b.p += b.v * dt; if b.p.y < -floor + 0.16 { events.append("explode"); smoke.burst(b.p, 8, speed: 0.6, size: 0.12, life: 0.5, heat: 1); balloon = (eye + P3(0, 0.3, 0) + P3(0, 0, -0.5), P3(0, 0, 0)); damage("O balão estourou na lava!", ["dor"]) } else { balloon = b }
        }
        // o botão do fim
        if let e = end, stage == .run {
            let k = e + P3(0, 1.02, 0), near = simd_length(SIMD2(e.x, e.z) - body) < 0.85
            if near, hands.h.contains(where: { h in h.on && [h.tip, h.palm].contains { let a = aside(k, eye: eye, hand: $0); return a.off < 0.10 && abs(a.along) < 0.22 } }) { win() }
            else if near, textTime < 0 { text = "Toque no botão dourado!" }
        }
    }
    func win() {
        stage = .won; cool = 0; let r = best <= 0 || clock < best; if r { best = clock; UserDefaults.standard.set(clock, forKey: "lavarun.recorde") }
        say(r ? "VOCÊ CONSEGUIU! Recorde novo!" : "VOCÊ CONSEGUIU!", 12); events += ["sino", "ponto", "portal", "som:0"]; balloon = nil; smoke = Smoke()
        guard let e = end else { return }
        for _ in 0..<150 { bits.append(Chunk(p: e + P3(0, 1.1, 0), v: P3(uni(-1.5, 1.5), uni(1.6, 3.6), uni(-1.5, 1.5)), q: turnY(uni(0, 6)), w: rnd3(9), s: P3(0.022, 0.003, 0.034), tint: [P3(1, 0.75, 0.1), P3(0.95, 0.2, 0.2), P3(0.2, 0.7, 1), P3(0.4, 0.95, 0.4), P3(0.9, 0.4, 1)].randomElement()!, life: uni(4, 7))) }
    }
    /// Sala de mentira, para fotos e testes.
    func demo(_ t: Float) {
        for f in 0..<60 { let a = Float(f) * 0.21, e = P3(sin(a * 0.5) * 0.7, 0, cos(a * 0.5) * 0.9); map.walk(e)
            for _ in 0..<900 { let y = a + uni(-0.6, 0.6), p = uni(-1.1, 0.1), d = P3(sin(y) * cos(p), sin(p), -cos(y) * cos(p)); var k: Float = 9
                for (i, l) in [(0, Float(2)), (2, 2.4)] where abs(d[i]) > 0.01 { k = min(k, (l - (d[i] > 0 ? e[i] : -e[i])) / abs(d[i])) }; if d.y < -0.01 { k = min(k, -floor / d.y) }
                let q = e + d * k * uni(0.98, 1.02), sofa = q.x < -1.2 && q.y < -0.6; map.add(sofa ? e + (q - e) * ((-1.2 - e.x) / (q.x - e.x)) : q, eye: e, color: sofa ? P3(0.3, 0.35, 0.5) : (q.y < -floor + 0.1 ? P3(0.45, 0.34, 0.25) : P3(0.7, 0.66, 0.6))) } }
        map.refresh(); if t == 3 { endScan() }; if t < 5 { return }
        endScan(); if t < 9 { return }; stage = .start; spot = P3(0, -floor, 0.2); confirm(eye: P3(0, 0, 0)); spot = P3(0.9, -floor, -1.7); confirm(eye: P3(0, 0, 0)); go()
    }
    private func clockText(_ t: Float) -> String { String(format: "%.1f s", max(0, t)).replacingOccurrences(of: ".", with: ",") }
    var score: (left: String, right: String, message: String) {
        switch stage {
        case .scan: return ("Lendo a sala \(Int(progress * 100))%", "Chão livre \(String(format: "%.1f", map.area).replacingOccurrences(of: ".", with: ",")) m²", text)
        case .run, .won, .lost: return (String(repeating: "♥︎ ", count: max(0, lives)), clockText(clock) + (best > 0 ? "  ·  recorde " + clockText(best) : ""), text)
        default: return ("", "", text)
        }
    }
    var look: SceneLook {
        var l = SceneLook(); l.center = P3(0, -floor + 0.5, 0); l.radius = 2.6; l.shadow = 0.55
        if stage == .run || stage == .ready || stage == .lost { l.ground = P3(0.75, 0.32, 0.12); l.sky *= 0.8 }
        l.night = hurt; l.wet = stage == .won ? cool : 0; if let e = end { l.lamp = SIMD4(e.x, e.y, e.z, 0) }
        if stage == .run { l.torch = 0 }
        return l
    }
    /// Lava em todo chão livre, com buraco nas pedras.
    private func lava() -> [SceneVertex] {
        var o: [SceneVertex] = []; let c = RoomMap.cell, h = c / 2, y = map.floorY + 0.004
        func edge(_ x: Float, _ z: Float) -> SIMD4<Float> {
            var d: Float = 1; for s in stones { let v = SIMD2(x - s.p.x, z - s.p.z), a = atan2(v.y, v.x), r = s.r * (1 + 0.09 * sin(a * 3 + s.seed) + 0.05 * sin(a * 7 + s.seed * 2)); d = min(d, simd_length(v) - r) }
            // beira suave: média das casas em volta
            var b: Float = 0; for (i, j) in [(-h, -h), (h, -h), (-h, h), (h, h)] as [(Float, Float)] { b += map.room(x + i, z + j) }
            return SIMD4(d, b * 0.25 - c * 0.5, 0, 0)
        }
        for k in map.free.indices where map.free[k] { let m = RoomMap.center(k)
            for (i, j) in [(-1, -1), (0, -1), (-1, 0), (0, 0)] as [(Float, Float)] { let x = m.x + i * h, z = m.y + j * h, q = [P3(x, y, z + h), P3(x + h, y, z + h), P3(x + h, y, z), P3(x, y, z)], e = q.map { edge($0.x, $0.z) }
                if e.allSatisfy({ $0.x < -0.03 }) { continue }
                for a in [0, 1, 2, 0, 2, 3] { o.append(SceneVertex(p: SIMD4(q[a], 1), n: SIMD4(0, 1, 0, 0), c: e[a], u: SIMD4(0, 0, 19, 1))) } } }
        return o
    }
    var solids: [Solid] {
        var o: [Solid] = []
        let r = Root(p: P3(0, map.floorY, 0)), v = map.version
        switch stage {
        case .scan: o.append(Solid(key: "sala", version: v, vertices: { [map] in map.mesh() }, tint: SIMD4(0.2, 0.9, 1, 1), shadow: false, place: r, ext: SIMD4(0, 1.7, 0, 0), soft: true))
        case .model:
            o.append(Solid(key: "sala", version: v, vertices: { [map] in map.mesh() }, tint: SIMD4(0.2, 0.9, 1, max(0, 1 - shown)), shadow: false, place: r, ext: SIMD4(0, 1.7, 0, 0), soft: true))
            let k = smooth(shown / 1.1) * smooth((6 - shown) / 0.8); o.append(Solid(key: "sala", version: v, vertices: { [map] in map.mesh() }, tint: SIMD4(1, 1, 1, 1), shadow: false, place: Root(p: P3(0, -0.28, -0.85), yaw: shown * 0.7, k: 0.115 * max(0.01, k)), ext: SIMD4(1, 0, 0, 0)))
        default:
            // os móveis de verdade escondem o que fica atrás deles
            o.append(Solid(key: "moveis", version: v, vertices: { [map] in map.mesh(minimum: 6, floor: false) }, shadow: false, place: r, hide: true))
            if stage != .start, stage != .finish { o.append(Solid(key: "lava", version: lavaVersion, vertices: { [weak self] in self?.lava() ?? [] }, shadow: false)) }
        }
        return o
    }
    func items(eye: P3) -> [Item] {
        var o: [Item] = []; let one = P3(1, 1, 1)
        func ring(_ p: P3, _ r: Float, _ c: SIMD4<Float>) { o.append(Item(shape: .holo, p: p + P3(0, 0.012, 0), s: P3(r, 1, r), tint: c, ext: SIMD4(1, 0, 0, 0), soft: true, shadow: false)) }
        if needsSpot, let s = spot { let ok = marking || map.nearest(s, gap: 0.18) != nil; let p = marking ? s : (map.nearest(s, gap: 0.24) ?? map.nearest(s, gap: 0.18) ?? s); ring(p, 0.32, marking || !ok ? SIMD4(1, 0.2, 0.15, 1) : (stage == .start ? SIMD4(0.25, 1, 0.4, 1) : SIMD4(1, 0.8, 0.2, 1))) }
        if let b = begin, stage != .run || clock < 1 { ring(b, 0.32, SIMD4(0.25, 1, 0.4, 0.9)) }
        guard stage == .ready || stage == .run || stage == .won || stage == .lost, let e = end else { return o }
        // pedestal com o botão do fim
        let press: Float = stage == .won ? 0.02 : 0
        o.append(Item(shape: .button, p: e, q: turnY(atan2(eye.x - e.x, eye.z - e.z)), s: one)); o.append(Item(shape: .ball, p: e + P3(0, 1.0 - press, 0), s: P3(0.13, 0.075, 0.13), tint: SIMD4(1, 0.62, 0.06, 1), ext: SIMD4(0, 0, 0.35 + 0.25 * sin(time * 4), 0)))
        ring(e, 0.32, SIMD4(1, 0.8, 0.2, 0.9))
        if stage != .won { for t in traps {
            let c = max(0, clock)
            switch t {
            case .axe(let top, let side, let ph): let (_, a) = Self.blade(top, side, c + ph), f = simd_cross(side, P3(0, 1, 0)); o.append(Item(shape: .axe, p: top, q: simd_quatf(angle: a, axis: f) * simd_quatf(simd_float3x3(side, P3(0, 1, 0), f)).normalized, s: one))
            case .bar(let p, let ph): let d = Self.bar(c + ph)
                o.append(Item(shape: .tube, p: P3(p.x, -floor, p.z), s: P3(0.05, p.y + floor, 0.05), tint: SIMD4(0.12, 0.12, 0.14, 1))); o.append(Item(shape: .ball, p: p, s: one * 0.17, tint: SIMD4(0.10, 0.10, 0.12, 1)))
                for i in 0..<10 { let k = 0.14 + Float(i) / 9 * (Self.barLength - 0.14), w = p + d * k, v = simd_normalize(eye - w), r = simd_normalize(simd_cross(P3(0, 1, 0), v) + P3(1e-5, 0, 0)); o.append(Item(shape: .puff, p: w, q: simd_quatf(simd_float3x3(r, simd_cross(v, r), v)), s: one * (0.17 + 0.03 * sin(time * 13 + Float(i) * 2)), tint: SIMD4(0.3, 0.2, 0.15, 0.95), ext: SIMD4(1, Float(i) + (time * 6).rounded(.down) * 0.37, 0, 0), soft: true, shadow: false)) }
            case .jet(let p, let ph): o.append(Item(shape: .tube, p: p + P3(0, 0.002, 0), s: P3(0.13, 0.03, 0.13), tint: SIMD4(0.10, 0.10, 0.11, 1), ext: SIMD4(0, 0, Self.jetOn(c + ph) * 0.4, 0)))
            }
        } }
        if let b = balloon { o.append(Item(shape: .balloon, p: b.p, s: one * 0.3, tint: SIMD4(0.95, 0.03, 0.05, 1))) }
        for b in bits { o.append(Item(shape: .box, p: b.p, q: b.q, s: b.s, tint: SIMD4(b.tint, 1), ext: SIMD4(0, 0, 0.3, 0), shadow: false)) }
        return o + smoke.items(eye: eye)
    }
}
