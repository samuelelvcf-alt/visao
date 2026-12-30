import QuartzCore
import UIKit
import simd

/// Uma experiência no quarto: desenhada por Arena.txt, em metros, com a origem na cabeça de quem começou.
protocol Arena: Game {
    /// Distância até o chão e até a parede da frente.
    var floor: Float { get set }
    var wall: Float { get set }
    var time: Float { get }
    /// Riscos de luz (portal, lâmina da mão).
    var trails: [Trail] { get }
}
extension Arena { var trails: [Trail] { [] } }

struct Trail { var points: [SIMD3<Float>]; var color: SIMD4<Float>; var width: Float }

struct Experience {
    var id: Int
    var name: String
    var symbol: String
    var top: UInt32
    var bottom: UInt32
    var help: String

    static let room = [
        Experience(id: 10, name: "Bolas de fogo", symbol: "flame.circle.fill", top: 0xD9481A, bottom: 0x3A0A05, help: "Fique na sua pedra. Desvie a cabeça das bolas de fogo ou rebata com a mão"),
        Experience(id: 11, name: "Quarto inundado", symbol: "water.waves", top: 0x1FA3B8, bottom: 0x062B40, help: "A água vai subir. Encoste nos peixes, e soque o tubarão se ele vier"),
        Experience(id: 12, name: "Portal", symbol: "circle.dashed", top: 0xFF9A2E, bottom: 0x2B1A6B, help: "Aponte o dedo e desenhe um círculo no ar. Depois atravesse"),
        Experience(id: 13, name: "Gravidade zero", symbol: "moon.stars.fill", top: 0x5B4BD6, bottom: 0x0B0D26, help: "Empurre as coisas com a mão, ou segure com uma pinça")
    ]
    static let hands = [
        Experience(id: 14, name: "Fatiador", symbol: "scissors", top: 0xE8344E, bottom: 0x4E7A12, help: "Passe a mão rápido por cima das frutas. Cuidado com as bombas"),
        Experience(id: 15, name: "Escultor", symbol: "scribble.variable", top: 0x18B7D9, bottom: 0x7A2BD0, help: "Faça uma pinça e mexa a mão para desenhar no ar. Ande em volta do desenho")
    ]
    static let beasts = [
        Experience(id: 16, name: "Invasão", symbol: "bolt.fill", top: 0xD92B2B, bottom: 0x1A0A12, help: "Aponte o dedo para os robôs: ele atira sozinho. Desvie das bolas vermelhas"),
        Experience(id: 17, name: "Dragão de estimação", symbol: "lizard.fill", top: 0x1FA873, bottom: 0x8A4A12, help: "Mão aberta: ele pousa. Pinça: dá uma maçã. Dedo apontado: ele cospe fogo"),
        Experience(id: 18, name: "Chefão gigante", symbol: "figure.boxing", top: 0x8E1220, bottom: 0x120308, help: "Desvie do soco, soque a mão dele, abra a mão contra o raio e atire no peito quando abrir")
    ]
    static let rides = [
        Experience(id: 20, name: "Cânion", symbol: "sun.max.fill", top: 0xF08A3C, bottom: 0x7A2E14, help: ""),
        Experience(id: 21, name: "Vulcão", symbol: "flame.fill", top: 0xD9380B, bottom: 0x1A0605, help: ""),
        Experience(id: 22, name: "Montanhas de gelo", symbol: "snowflake", top: 0x6FB7E8, bottom: 0x12304A, help: ""),
        Experience(id: 23, name: "Espaço", symbol: "sparkles", top: 0x6A3BD6, bottom: 0x070818, help: ""),
        Experience(id: 24, name: "Cidade neon", symbol: "building.2.fill", top: 0xE0359A, bottom: 0x1B1340, help: ""),
        Experience(id: 25, name: "Fundo do mar", symbol: "fish.fill", top: 0x1FA3B8, bottom: 0x06304A, help: "")
    ]
    static let real = [
        Experience(id: 30, name: "Cidade na mesa", symbol: "building.2.fill", top: 0x2E9BD6, bottom: 0x16324F, help: "Mire na mesa e clique: pinça, dedo ou toque na tela"),
        Experience(id: 31, name: "Minha montanha-russa", symbol: "point.topleft.down.to.point.bottomright.curvepath.fill", top: 0xE8344E, bottom: 0x5A1030, help: "Faça uma pinça e ande com a mão: o trilho vai saindo. Solte para parar"),
        Experience(id: 32, name: "Foguete", symbol: "flame.fill", top: 0xD9380B, bottom: 0x1A1440, help: "Mire na mesa e clique. Depois monte o foguete com a pinça"),
        Experience(id: 33, name: "Construtor maluco", symbol: "cube.fill", top: 0xE8A33A, bottom: 0x6A3A12, help: "Mire na mesa ou no chão e clique. Cada pinça cria uma peça"),
        Experience(id: 34, name: "Caça-fantasmas", symbol: "flashlight.on.fill", top: 0x3FA8A0, bottom: 0x0B1420, help: "O celular é a lanterna. Ilumine o fantasma até capturar. Ouviu um sussurro? Vire!"),
        Experience(id: 36, name: "O chão é lava", symbol: "flame.fill", top: 0xFF6A1A, bottom: 0x4A0D05, help: "Primeiro mostre a sala toda. Ande devagar, longe de escada e piscina"),
        Experience(id: 37, name: "Por Dentro", symbol: "square.stack.3d.up.fill", top: 0x2B8C9E, bottom: 0x10262E, help: "Abra a mão para desmontar. Pinça pega uma peça. Mande objetos pelo computador"),
        Experience(id: 38, name: "Futebol na mesa", symbol: "soccerball", top: 0x1E9E4A, bottom: 0x06331A, help: "Aponte para a mesa ou para o chão e faça a pinça: o campo aparece ali"),
        Experience(id: 39, name: "Hora da faxina", symbol: "bubbles.and.sparkles.fill", top: 0x3FA9F5, bottom: 0x0B2A55, help: "Tire fios e brinquedos do chão. Depois mostre o chão do cômodo, andando devagar"),
        Experience(id: 41, name: "Pegar foto", symbol: "photo.on.rectangle.angled", top: 0x7A5CF0, bottom: 0x1B1040, help: "Abra uma foto em tela cheia em outro celular e mostre para a câmera"),
        Experience(id: 42, name: "Lanternas no Ritmo", symbol: "music.note", top: 0xF0912B, bottom: 0x14463A, help: "Corte cada lanterna no sentido da faixa clara, no ritmo. Vaga-lume: aperte o gatilho"),
        Experience(id: 43, name: "Casa de Sucos", symbol: "takeoutbag.and.cup.and.straw.fill", top: 0xF2622E, bottom: 0x2F6B1C, help: "Corte só as frutas do pedido. Cuidado com o vespeiro"),
        Experience(id: 44, name: "Arco das Estrelas", symbol: "star.fill", top: 0x3B6FE0, bottom: 0x1A1440, help: "Uma mão mira. Segure o gatilho da outra para puxar e solte para atirar"),
        Experience(id: 45, name: "Tinta na Sala", symbol: "paintbrush.fill", top: 0xE0359A, bottom: 0x2A2470, help: "Aponte e segure o gatilho. A alavanca troca a cor"),
        Experience(id: 46, name: "Controle Remoto", symbol: "car.side.fill", top: 0x2E7BE8, bottom: 0x0E2A55, help: "Olhe para o chão, uns passos à frente. Dirija pela alavanca e pegue os cristais"),
        Experience(id: 47, name: "Vision Dance", symbol: "figure.dance", top: 0xE0359A, bottom: 0x3A1470, help: "Imite quem está no meio, como num espelho. Afaste os móveis e tenha espaço em volta"),
        Experience(id: 35, name: "Banda no ar", symbol: "pianokeys", top: 0x8A3FD6, bottom: 0x1E1038, help: "Bata nos tambores e aperte as teclas com a ponta do dedo")
        , Experience(id: 48, name: "Invente", symbol: "wand.and.stars", top: 0x7B4DFF, bottom: 0x1B1048, help: "Aperte Falar e peça qualquer coisa. Ela nasce na sua frente")
    ]
    static let all = room + hands + beasts + rides + real
    static func make(_ id: Int) -> Arena {
        switch id {
        case 10: return LavaGame()
        case 11: return FloodGame()
        case 12: return PortalGame()
        case 13: return ZeroGame()
        case 14: return FruitGame()
        case 15: return SculptGame()
        case 16: return InvadeGame()
        case 17: return DragonGame()
        case 18: return BossGame()
        case 30: return CityGame()
        case 31: return TrackGame()
        case 32: return RocketGame()
        case 33: return BlockGame()
        case 34: return GhostGame()
        case 35: return BandGame()
        case 36: return LavaRunGame()
        case 37: return OpenUpGame()
        case 38: return FootballGame()
        case 39: return CleanGame()
        case 41: return PhotoSpace()
        case 42: return LanternGame()
        case 43: return JuiceGame()
        case 44: return BowGame()
        case 45: return PaintGame()
        case 46: return RemoteGame()
        case 47: return DanceGame()
        case 48: return CreatorGame()
        default: return RideGame(kind: id - 20)
        }
    }
}

private func rnd(_ a: Float, _ b: Float) -> Float { Float.random(in: a...b) }
func smooth(_ x: Float) -> Float { let k = max(0, min(1, x)); return k * k * (3 - 2 * k) }
/// Distância entre um ponto e a reta do olho.
private func gap(_ p: SIMD3<Float>, _ o: SIMD3<Float>, _ d: SIMD3<Float>) -> Float { let v = p - o, k = simd_dot(v, d); return k < 0 ? 99 : simd_length(v - d * k) }

/// Vê quando a mão fechada avança rápido (soco).
struct PunchDetector {
    private var trail: [GameHand] = []
    private var rest: Float = 0
    mutating func update(_ h: GameHand?, eye: SIMD3<Float>, dt: Float) -> Bool {
        rest -= dt
        guard let h else { trail = []; return false }
        guard h.time != trail.last?.time else { return false }
        if let l = trail.last, simd_length(h.position - l.position) > 0.22 { trail = [] }
        trail.append(h)
        trail.removeAll { h.time - $0.time > 0.22 }
        guard rest <= 0, !h.open, let a = trail.first, h.time - a.time > 0.05 else { return false }
        let go = simd_length(h.position - eye) - simd_length(a.position - eye)
        guard go > 0.085, go / Float(h.time - a.time) > 0.65 else { return false }
        trail = []; rest = 0.32
        return true
    }
}

/// Dedo que atira: um tiro a cada quarto de segundo enquanto aponta.
struct Blaster {
    var bolts: [(from: SIMD3<Float>, to: SIMD3<Float>, life: Float)] = []
    private var wait: Float = 0
    mutating func age(_ dt: Float) { wait -= dt; for i in bolts.indices { bolts[i].life -= dt / 0.17 }; bolts.removeAll { $0.life <= 0 } }
    mutating func fire(_ hands: [GameHand], eye: SIMD3<Float>) -> (from: SIMD3<Float>, dir: SIMD3<Float>)? {
        guard wait <= 0, let h = hands.first(where: \.pointing) else { return nil }
        wait = 0.26
        return (h.tip, simd_normalize(h.tip - eye))
    }
    mutating func add(_ a: SIMD3<Float>, _ b: SIMD3<Float>) { bolts.append((a, b, 1)); if bolts.count > 3 { bolts.removeFirst() } }
}

// MARK: lava

struct LavaGame: Arena {
    let id: Float = 10
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    private struct Ball { var p: SIMD3<Float>; var v: SIMD3<Float>; var hit = false }
    private var balls: [Ball] = []
    private var wait: Float = 6
    private(set) var energy: Float = 100
    private(set) var points = 0
    private var best = UserDefaults.standard.integer(forKey: "lava.recorde")
    private var flash: Float = 0, text = "O chão é lava!", textTime: Float = 3, over: Float = 0

    var score: (left: String, right: String, message: String) { ("Energia \(Int(max(0, energy)))", "Pontos \(points)  ·  recorde \(best)", text) }
    var data: [SIMD4<Float>] {
        var d = [SIMD4<Float>](repeating: .zero, count: 13)
        d[0] = SIMD4(smooth(time / 4), flash, 0, 0)
        for (i, b) in balls.prefix(6).enumerated() { d[1 + i] = SIMD4(b.p, 0.09); d[7 + i] = SIMD4(b.v, 0) }
        return d
    }
    private mutating func say(_ s: String) { text = s; textTime = 1.2 }
    /// Para os testes: joga uma bola agora.
    mutating func shoot(at eye: SIMD3<Float>) {
        let a = rnd(-0.75, 0.75), from = SIMD3<Float>(sin(a) * 2.6, rnd(-0.2, 0.7), -cos(a) * 2.6), t: Float = max(1.1, 1.7 - Float(points) * 0.012)
        balls.append(Ball(p: from, v: SIMD3((eye.x - from.x) / t, (eye.y - from.y) / t + 1.5 * t / 2, (eye.z - from.z) / t)))
        events.append("fogo")
    }
    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        time += dt; flash = max(0, flash - dt * 2.5); textTime -= dt
        if over > 0 { over -= dt; if over <= 0 { let f = floor, w = wall; self = LavaGame(); floor = f; wall = w; time = 4 }; return }
        if textTime < 0 { text = "" }
        wait -= dt
        if wait <= 0, balls.count < 6 { shoot(at: eye); wait = max(0.75, 2.3 - Float(points) * 0.03) * rnd(0.8, 1.2) }
        for i in balls.indices {
            balls[i].v.y -= 1.5 * dt
            balls[i].p += balls[i].v * dt
            if !balls[i].hit, let h = hands.first(where: { simd_length($0.position - balls[i].p) < 0.17 || simd_length($0.tip - balls[i].p) < 0.13 }) {
                let away = simd_normalize(balls[i].p - eye)
                balls[i].v = away * 3.2 + SIMD3(0, 0.5, 0); balls[i].hit = true
                _ = h
                points += 3; say("Rebateu! +3"); events.append("soco")
            }
            if !balls[i].hit, simd_length(balls[i].p - eye) < 0.19 {
                balls[i].hit = true; balls[i].p.y = -9
                energy -= 20; flash = 1; say("Queimou!"); events.append("dor")
            } else if !balls[i].hit, balls[i].p.z > eye.z + 0.35 {
                balls[i].hit = true; points += 1; say("Desviou! +1")
            }
        }
        balls.removeAll { $0.p.y < -floor || simd_length($0.p) > 4.5 }
        if simd_length(SIMD2(eye.x, eye.z)) > 0.55, time > 5 { energy -= dt * 9; flash = max(flash, 0.35); text = "Volte para a sua pedra!"; textTime = 0.3 }
        if energy <= 0 {
            if points > best { UserDefaults.standard.set(points, forKey: "lava.recorde") }
            text = points > best ? "Recorde novo: \(points)!" : "Virou churrasco! \(points) pontos"; over = 5; balls = []; events.append("sino")
        }
    }
}

// MARK: inundação

struct FloodGame: Arena {
    let id: Float = 11
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    private(set) var level: Float = -1.3
    private var shark = SIMD3<Float>(1.7, -0.8, 0), going = SIMD3<Float>(0, 0, 1), speed: Float = 0.6, mouth: Float = 0
    private var angle: Float = 0, attack: Float = 0, next: Float = 32
    private var punch = PunchDetector()
    private var hand: SIMD3<Float>?
    private(set) var scared = 0, bites = 0
    private var text = "Está entrando água…", textTime: Float = 4, under = false

    var score: (left: String, right: String, message: String) { ("Tubarão espantado \(scared)", "Mordidas \(bites)", text) }
    var data: [SIMD4<Float>] {
        [SIMD4(level, level > -floor + 0.85 ? 1 : 0, 0, 0), SIMD4(shark, atan2(-going.z, going.x)), SIMD4(hand ?? .zero, hand == nil ? 0 : 1), SIMD4(min(1.6, 0.7 + speed * 0.4), mouth, 0, 0)]
    }
    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        time += dt; textTime -= dt
        if textTime < 0 { text = "" }
        level = -floor + (floor + 0.85) * smooth(time / 48)
        if (eye.y < level) != under { under.toggle(); events.append("splash"); text = under ? "Você está debaixo d'água" : ""; textTime = 3 }
        hand = hands.first?.tip
        let hit = punch.update(hands.min { $0.position.z < $1.position.z }, eye: eye, dt: dt)
        next -= dt
        var goal: SIMD3<Float>
        if attack > 0 {
            attack -= dt
            goal = eye + SIMD3(0, -0.12, 0); speed += (1.5 - speed) * dt * 2; mouth += (1 - mouth) * dt * 4
            let d = simd_length(shark + going * 0.6 - eye)
            if hit, simd_length(shark - eye) < 1.6 { attack = 0; scared += 1; next = 14; text = "Espantou o tubarão!"; textTime = 2; events.append("soco") }
            else if d < 0.35 { attack = 0; bites += 1; next = 14; text = "Ele te mordeu!"; textTime = 2; events.append("dor") }
        } else {
            angle += dt * speed / 1.7
            goal = SIMD3(cos(angle) * 1.75, 0, sin(angle) * 1.75); speed += (0.62 - speed) * dt; mouth += (0.1 - mouth) * dt * 2
            if next < 0, level > eye.y - 0.35 { attack = 5; next = 20; text = "Ele está vindo! Soque!"; textTime = 2.5; events.append("rugido") }
        }
        goal.y = min(attack > 0 ? goal.y : -0.35 + 0.15 * sin(time * 0.4), level - 0.30)
        let to = goal - shark
        if simd_length(to) > 0.01 { going = simd_normalize(going + simd_normalize(to) * dt * (attack > 0 ? 4 : 2.2)) }
        shark += going * speed * dt
        shark.y += (goal.y - shark.y) * min(1, dt * 1.2)
    }
}

// MARK: portal

struct PortalGame: Arena {
    let id: Float = 12
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    /// Onde a pessoa está agora: 0 = quarto.
    var place = 0
    struct Door { var center = SIMD3<Float>(0, 0, 0), normal = SIMD3<Float>(0, 0, 1), radius: Float = 0, open: Float = 0, env = 0, from = SIMD3<Float>(0, 0, 0), yaw: Float = 0, side: Float = 1 }
    private(set) var doors = [Door(), Door()]
    private var slot = 0, order = [2, 1, 6, 8, 3, 4, 7, 5], step = 0
    private var line: [SIMD3<Float>] = [], idle: Float = 0
    private var text = "Desenhe um círculo no ar", opened = 0

    var score: (left: String, right: String, message: String) { ("Portais \(opened)", "", text) }
    var trails: [Trail] { line.count > 1 ? [Trail(points: line, color: SIMD4(1, 0.55, 0.15, 1), width: 0.016)] : [] }
    var data: [SIMD4<Float>] {
        var d = [SIMD4<Float>](repeating: .zero, count: 7)
        for (i, p) in doors.enumerated() {
            d[1 + i * 2] = SIMD4(p.center, p.radius * smooth(p.open)); d[2 + i * 2] = SIMD4(p.normal, Float(p.env)); d[5 + i] = SIMD4(p.from, p.yaw)
        }
        return d
    }
    mutating func open(at c: SIMD3<Float>, radius r: Float, eye: SIMD3<Float>) {
        var dir = c - eye; dir.y = 0
        dir = simd_length(dir) < 0.01 ? SIMD3(0, 0, -1) : simd_normalize(dir)
        var env = 0
        if place == 0 || opened % 2 == 1 { repeat { env = order[step % order.count]; step += 1 } while env == place }
        doors[slot] = Door(center: eye + simd_normalize(c - eye) * 1.05, normal: -dir, radius: max(0.28, min(0.62, r * 2.1)), open: 0, env: env, from: eye, yaw: atan2(-dir.x, -dir.z), side: 1)
        // não abre um em cima do outro
        if doors[1 - slot].radius > 0, simd_length(doors[1 - slot].center - doors[slot].center) < 1.0 { doors[1 - slot] = Door() }
        slot = 1 - slot; opened += 1; line = []
        text = env == 0 ? "De volta ao quarto: atravesse" : "\(Place.all.first { $0.id == env }?.name ?? ""): chegue perto e atravesse"
        events.append("portal")
    }
    /// Volta quase completa em torno do meio?
    static func circle(_ p: [SIMD3<Float>], eye: SIMD3<Float>) -> (SIMD3<Float>, Float)? {
        guard p.count >= 10 else { return nil }
        let c = p.reduce(SIMD3<Float>(repeating: 0), +) / Float(p.count), n = simd_normalize(eye - c)
        var u = simd_cross(SIMD3<Float>(0, 1, 0), n); u = simd_length(u) < 0.01 ? SIMD3(1, 0, 0) : simd_normalize(u)
        let v = simd_cross(n, u), q = p.map { SIMD2(simd_dot($0 - c, u), simd_dot($0 - c, v)) }
        let r = q.map { simd_length($0) }.reduce(0, +) / Float(q.count)
        guard r > 0.045 else { return nil }
        var turn: Float = 0
        for (a, b) in zip(q, q.dropFirst()) { turn += atan2(a.x * b.y - a.y * b.x, simd_dot(a, b)) }
        let ends = simd_length(q[0] - q[q.count - 1])
        return abs(turn) > 5.0 && ends < r * 1.1 ? (c, r) : nil
    }
    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        time += dt
        if let p = hands.first(where: { $0.pointing || $0.pinch != nil }).map({ $0.pinch ?? $0.tip }) {
            idle = 0
            if line.last.map({ simd_length($0 - p) > 0.010 }) ?? true { line.append(p) }
            if line.count > 90 { line.removeFirst(30) }
            // o começo do traço pode ser só a mão chegando: procura a volta mais recente
            for start in stride(from: 0, to: max(1, line.count - 10), by: 6) {
                if let (c, r) = Self.circle(Array(line[start...]), eye: eye) { open(at: c, radius: r, eye: eye); break }
            }
        } else { idle += dt; if idle > 0.5 { line = [] } }
        for i in doors.indices where doors[i].radius > 0 {
            doors[i].open = min(1, doors[i].open + dt / 0.9)
            let v = eye - doors[i].center, s = simd_dot(v, doors[i].normal), flat = simd_length(v - doors[i].normal * s)
            if doors[i].side > 0, s < 0, s > -0.5, flat < doors[i].radius * 1.1, doors[i].open > 0.6 {
                place = doors[i].env
                events += ["portal", "mundo:\(place)"]
                doors = [Door(), Door()]; slot = 0
                text = "Desenhe outro círculo para continuar"
                return
            }
            doors[i].side = s >= 0 ? 1 : -1
        }
    }
}

// MARK: gravidade zero

struct ZeroGame: Arena {
    let id: Float = 13
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    private struct Thing { var p: SIMD3<Float>, v: SIMD3<Float>, a: Float, w: Float }
    private var things: [Thing] = (0..<10).map { i in Thing(p: SIMD3(rnd(-0.7, 0.7), rnd(-0.45, 0.4), rnd(-1.5, -0.7)), v: SIMD3(rnd(-0.05, 0.05), rnd(-0.05, 0.05), rnd(-0.04, 0.04)), a: Float(i), w: rnd(-0.6, 0.6)) }
    private var last: [SIMD3<Float>] = [], lastTime = 0.0, held: Int?, quiet: Float = 0
    private var text = "A parede está sumindo…"
    var score: (left: String, right: String, message: String) { ("", "", time < 5 ? text : "") }
    var positions: [SIMD3<Float>] { things.map(\.p) }
    var data: [SIMD4<Float>] { [SIMD4(smooth(time / 5), 0, 0, 0)] + things.map { SIMD4($0.p, $0.a) } }

    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        time += dt; quiet -= dt
        if time - dt < 0.1 { events.append("rachando") }
        let now = hands.map(\.position)
        var speeds = now.map { _ in SIMD3<Float>(repeating: 0) }
        if let t = hands.first?.time, t != lastTime {
            for (i, p) in now.enumerated() { if let q = last.min(by: { simd_length($0 - p) < simd_length($1 - p) }), t - lastTime < 0.2 { speeds[i] = (p - q) / Float(max(0.01, t - lastTime)) } }
            last = now; lastTime = t
        }
        if let g = hands.first(where: { $0.pinch != nil })?.pinch {
            if held == nil { held = things.indices.filter { simd_length(things[$0].p - g) < 0.22 }.min { simd_length(things[$0].p - g) < simd_length(things[$1].p - g) } }
            if let k = held { let v = (g - things[k].p) * 14; things[k].v = v; things[k].w *= 0.9 }
        } else { if let k = held { things[k].v = simd_clamp(things[k].v, SIMD3(repeating: -2.2), SIMD3(repeating: 2.2)) }; held = nil }
        for i in things.indices {
            if i != held {
                for (h, s) in zip(hands, speeds) {
                    let d0 = things[i].p - h.position, d1 = things[i].p - h.tip, d = simd_length(d0) < simd_length(d1) ? d0 : d1
                    guard simd_length(d) < 0.19 else { continue }
                    things[i].v += simd_normalize(d + SIMD3(0, 0, -0.02)) * 0.05 + s * 0.22
                    things[i].w += rnd(-1, 1) * (0.3 + simd_length(s))
                    if quiet <= 0, simd_length(s) > 0.25 { events.append("toque"); quiet = 0.25 }
                }
                // devagar, tudo tende a voltar para a sua frente
                things[i].v += (SIMD3(0, 0, -1.05) - things[i].p) * dt * 0.035
            }
            let n = simd_length(things[i].v); if n > 2.4 { things[i].v *= 2.4 / n }
            things[i].v *= 1 - dt * (n > 0.4 ? 0.8 : 0.08)
            things[i].w = max(-4, min(4, things[i].w * (1 - dt * 0.2)))
            things[i].p += things[i].v * dt; things[i].a += things[i].w * dt
            let lo = SIMD3<Float>(-1.7, -min(floor, 1.0), -4), hi = SIMD3<Float>(1.7, 0.95, 1.6)
            for k in 0..<3 {
                if things[i].p[k] < lo[k] { things[i].p[k] = lo[k]; things[i].v[k] = abs(things[i].v[k]) * 0.8 }
                if things[i].p[k] > hi[k] { things[i].p[k] = hi[k]; things[i].v[k] = -abs(things[i].v[k]) * 0.8 }
            }
        }
        for i in things.indices { for j in things.indices where j > i {
            let d = things[j].p - things[i].p, l = simd_length(d)
            if l < 0.21, l > 0.001 { let n = d / l, push = (0.21 - l) * 0.5; things[i].p -= n * push; things[j].p += n * push; let k = simd_dot(things[j].v - things[i].v, n); if k < 0 { things[i].v += n * k; things[j].v -= n * k } }
        } }
    }
}

// MARK: fatiador

struct FruitGame: Arena {
    let id: Float = 14
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    struct Fruit { var p: SIMD3<Float>, v: SIMD3<Float>, kind: Float, spin: Float, rate: Float, cut: Float = -1, angle: Float = 0 }
    private(set) var fruits: [Fruit] = []
    private var wait: Float = 2.5, flash: Float = 0, over: Float = 0, combo = 0, comboTime: Float = 0
    private(set) var points = 0, lives = 3
    private var best = UserDefaults.standard.integer(forKey: "frutas.recorde")
    private var text = "Prepare a mão!", textTime: Float = 2.5
    private var blades: [[(p: SIMD3<Float>, t: Double)]] = [[], []]

    var score: (left: String, right: String, message: String) { (String(repeating: "♥︎ ", count: max(0, lives)), "\(points)  ·  recorde \(best)", text) }
    var trails: [Trail] { blades.filter { $0.count > 1 }.map { Trail(points: $0.map(\.p), color: SIMD4(0.65, 0.92, 1, 1), width: 0.017) } }
    var data: [SIMD4<Float>] {
        var d = [SIMD4<Float>](repeating: .zero, count: 15)
        d[0].x = flash
        for i in 0..<7 {
            guard i < fruits.count else { d[1 + i * 2].w = -1; continue }
            let f = fruits[i]
            d[1 + i * 2] = SIMD4(f.p, f.kind); d[2 + i * 2] = SIMD4(f.angle, f.cut, f.spin, Float(i))
        }
        return d
    }
    mutating func throwFruit(_ kind: Float, x: Float) {
        let z = rnd(-1.05, -0.85), up = rnd(2.15, 2.5)
        fruits.append(Fruit(p: SIMD3(x, -0.95, z), v: SIMD3(-x * rnd(0.3, 0.7), up, 0), kind: kind, spin: rnd(0, 6), rate: rnd(-2.5, 2.5)))
    }
    /// Corta tudo que estiver no caminho entre as duas direções do dedo.
    mutating func slice(from a: SIMD3<Float>, to b: SIMD3<Float>, eye: SIMD3<Float>) {
        let u = simd_normalize(a - eye), w = simd_normalize(b - eye)
        for i in fruits.indices where fruits[i].cut < 0 {
            let f = simd_normalize(fruits[i].p - eye), s = w - u, k = max(0, min(1, simd_dot(f - u, s) / max(simd_dot(s, s), 1e-6)))
            guard simd_length(u + s * k - f) < 0.135 else { continue }
            fruits[i].cut = 0
            fruits[i].angle = atan2(w.y - u.y, w.x - u.x)
            if fruits[i].kind > 8 {
                fruits[i].p.y = -9; lives -= 1; flash = 1; combo = 0; text = "Bomba!"; textTime = 1.5; events.append("explode")
            } else {
                combo = comboTime > 0 ? combo + 1 : 1; comboTime = 0.6; points += combo >= 3 ? 2 : 1
                fruits[i].v = SIMD3(fruits[i].v.x * 0.4, max(0.3, fruits[i].v.y * 0.4), 0)
                if combo >= 3 { text = "Combo de \(combo)!"; textTime = 1.2 }
                events.append("corte")
            }
        }
    }
    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        time += dt; flash = max(0, flash - dt * 2); textTime -= dt; comboTime -= dt
        if textTime < 0 { text = "" }
        for i in 0..<2 {
            guard i < hands.count else { blades[i] = []; continue }
            let h = hands[i]
            if let l = blades[i].last, h.time != l.t {
                let v = simd_length(simd_normalize(h.tip - eye) - simd_normalize(l.p - eye)) / Float(max(0.01, h.time - l.t))
                if h.time - l.t > 0.25 || simd_length(h.tip - l.p) > 0.5 { blades[i] = [] } else if v > 0.9, over <= 0 { slice(from: l.p, to: h.tip, eye: eye) }
            }
            if blades[i].last?.t != h.time { blades[i].append((h.tip, h.time)) }
            blades[i].removeAll { h.time - $0.t > 0.2 }
        }
        for i in fruits.indices {
            fruits[i].v.y -= 2.5 * dt; fruits[i].p += fruits[i].v * dt; fruits[i].spin += fruits[i].rate * dt * (fruits[i].cut < 0 ? 1 : 0.2)
            if fruits[i].cut >= 0 { fruits[i].cut += dt }
        }
        let lost = fruits.filter { $0.p.y < -1.05 && $0.cut < 0 && $0.kind < 8 && $0.v.y < 0 }.count
        fruits.removeAll { $0.p.y < -1.05 || $0.cut > 1.1 }
        if over > 0 { over -= dt; if over <= 0 { let f = floor, w = wall; self = FruitGame(); floor = f; wall = w }; return }
        if lost > 0 { lives -= lost; text = "Deixou cair!"; textTime = 1; events.append("mesa") }
        if lives <= 0 {
            if points > best { UserDefaults.standard.set(points, forKey: "frutas.recorde") }
            text = points > best ? "Recorde novo: \(points)!" : "Fim! \(points) pontos"; textTime = 9; over = 5; events.append("sino"); return
        }
        wait -= dt
        if wait <= 0 {
            for _ in 0..<min(7 - fruits.count, Int.random(in: 1...min(4, 2 + points / 15))) { throwFruit(Float.random(in: 0...1) < min(0.2, 0.06 + Float(points) * 0.002) ? 9 : Float(Int.random(in: 0...4)), x: rnd(-0.5, 0.5)) }
            wait = max(0.9, 2.1 - Float(points) * 0.015)
            events.append("sopro")
        }
    }
}

// MARK: escultor

/// O desenho fica guardado enquanto o app estiver aberto, no mesmo lugar do quarto.
final class Sculpture {
    static let shared = Sculpture()
    static let colors: [SIMD4<Float>] = [SIMD4(0.15, 0.80, 1, 1), SIMD4(1, 0.25, 0.60, 1), SIMD4(1, 0.80, 0.15, 1), SIMD4(0.35, 1, 0.45, 1), SIMD4(0.70, 0.40, 1, 1), SIMD4(1, 1, 1, 1), SIMD4(-1, 0, 0, 1)]
    private(set) var vertices: [MeshVertex] = []
    private(set) var marks: [Int] = []
    private(set) var version = 0
    var frame: LocalFrame?
    static let limit = 120_000

    func begin() { marks.append(vertices.count) }
    func add(_ a: SIMD3<Float>, _ b: SIMD3<Float>, before t0: SIMD3<Float>, width: Float, color: SIMD4<Float>, length: Float, mirror: Bool) {
        guard vertices.count < Self.limit else { return }
        var c = color
        if c.x < 0 { let h = length * 9; c = SIMD4(0.55 + 0.45 * cos(h), 0.55 + 0.45 * cos(h - 2.1), 0.55 + 0.45 * cos(h - 4.2), 1) }
        vertices += MeshVertex.ribbon(a, b, t0, b - a, width, c)
        if mirror { let m = SIMD3<Float>(-1, 1, 1); vertices += MeshVertex.ribbon(a * m, b * m, t0 * m, (b - a) * m, width, c) }
        version += 1
    }
    func undo() { if let m = marks.popLast() { vertices.removeSubrange(m...); version += 1 } }
    func clear() { vertices = []; marks = []; version += 1 }
}

struct SculptGame: Arena {
    let id: Float = 15
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    var color = 0, width = 1, mirror = false
    static let widths: [Float] = [0.006, 0.012, 0.026]
    private var last: SIMD3<Float>?, tangent = SIMD3<Float>(repeating: 0), length: Float = 0
    var score: (left: String, right: String, message: String) { ("", "", last == nil ? "Pinça para desenhar" : "") }
    var data: [SIMD4<Float>] { [] }
    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        time += dt
        guard let p0 = hands.compactMap(\.pinch).first else { last = nil; return }
        guard let l = last, simd_length(p0 - l) < 0.35 else { last = p0; tangent = .zero; Sculpture.shared.begin(); return }
        let p = l + (p0 - l) * 0.6
        guard simd_length(p - l) > 0.005 else { return }
        Sculpture.shared.add(l, p, before: simd_length(tangent) < 1e-5 ? p - l : tangent, width: Self.widths[width], color: Sculpture.colors[color], length: length, mirror: mirror)
        length += simd_length(p - l); tangent = p - l; last = p
    }
}

// MARK: invasão

struct InvadeGame: Arena {
    let id: Float = 16
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    struct Hole { var u: Float, v: Float, face: Float, open: Float = 0, on = false }
    struct Drone { var p: SIMD3<Float>, goal: SIMD3<Float>, hp: Int = 3, flash: Float = 0, wait: Float = 3 }
    private(set) var holes = [Hole(u: -0.75, v: 0.30, face: 0), Hole(u: 0.80, v: 0.12, face: 0), Hole(u: -1.0, v: 0.25, face: 1), Hole(u: -1.0, v: 0.2, face: 2), Hole(u: 0.05, v: 0.62, face: 0)]
    private(set) var drones: [Drone] = []
    private var shots: [(p: SIMD3<Float>, v: SIMD3<Float>, boom: Float)] = []
    private var gun = Blaster(), flash: Float = 0, spawn: Float = 3, left = 4, over: Float = 0
    private(set) var energy: Float = 100, points = 0, wave = 1
    private var best = UserDefaults.standard.integer(forKey: "invasao.recorde")
    private var text = "Eles estão chegando…", textTime: Float = 3

    var score: (left: String, right: String, message: String) { ("Energia \(Int(max(0, energy)))", "Onda \(wave)  ·  \(points) pontos", text) }
    private func spot(_ h: Hole) -> SIMD3<Float> { h.face < 0.5 ? SIMD3(h.u, h.v, -wall) : SIMD3(h.face < 1.5 ? -2.3 : 2.3, h.v, h.u) }
    var data: [SIMD4<Float>] {
        var d = [SIMD4<Float>](repeating: .zero, count: 26)
        d[0].x = flash
        for (i, h) in holes.enumerated() { d[1 + i] = SIMD4(h.u, h.v, h.face, smooth(h.open)) }
        for (i, r) in drones.prefix(6).enumerated() { d[6 + i] = SIMD4(r.p, 1 + r.flash) }
        for (i, s) in shots.prefix(6).enumerated() { d[12 + i] = SIMD4(s.p, s.boom > 0 ? 2.99 - s.boom : 1) }
        for (i, b) in gun.bolts.prefix(4).enumerated() { d[18 + i] = SIMD4(b.from, 0); d[22 + i] = SIMD4(b.to, b.life) }
        return d
    }
    private mutating func boom(_ p: SIMD3<Float>) { shots.append((p, .zero, 0.98)); events.append("explode") }
    mutating func shoot(from a: SIMD3<Float>, dir d: SIMD3<Float>, eye: SIMD3<Float>) {
        events.append("laser")
        if let i = shots.indices.filter({ shots[$0].boom <= 0 && gap(shots[$0].p, eye, d) < 0.10 }).min(by: { simd_length(shots[$0].p - eye) < simd_length(shots[$1].p - eye) }) {
            gun.add(a, shots[i].p); let p = shots[i].p; shots.remove(at: i); boom(p); points += 1; return
        }
        if let i = drones.indices.filter({ gap(drones[$0].p, eye, d) < 0.20 }).min(by: { gap(drones[$0].p, eye, d) < gap(drones[$1].p, eye, d) }) {
            gun.add(a, drones[i].p); drones[i].hp -= 1; drones[i].flash = 1
            if drones[i].hp <= 0 { let p = drones[i].p; drones.remove(at: i); points += 5; boom(p) } else { events.append("mesa") }
            return
        }
        gun.add(a, eye + d * 3.5)
    }
    mutating func addDrone(at p: SIMD3<Float>) { drones.append(Drone(p: p, goal: p)) }
    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        time += dt; flash = max(0, flash - dt * 2.5); textTime -= dt; gun.age(dt)
        if textTime < 0 { text = "" }
        for i in shots.indices.reversed() {
            if shots[i].boom > 0 { shots[i].boom -= dt / 0.45; if shots[i].boom <= 0 { shots.remove(at: i) }; continue }
            shots[i].p += shots[i].v * dt
            if simd_length(shots[i].p - eye) < 0.17 { shots.remove(at: i); energy -= 10; flash = 1; events.append("dor"); text = "Te acertaram!"; textTime = 1 } else if simd_length(shots[i].p) > 4 { shots.remove(at: i) }
        }
        if over > 0 { over -= dt; if over <= 0 { let f = floor, w = wall; self = InvadeGame(); floor = f; wall = w }; return }
        let need = min(holes.count, 1 + wave)
        for i in holes.indices { if i < need, !holes[i].on, time > 1 + Float(i) * 0.8 { holes[i].on = true; events.append("explode") }; if holes[i].on { holes[i].open = min(1, holes[i].open + dt / 1.2) } }
        spawn -= dt
        if spawn <= 0, left > 0, drones.count < min(6, 2 + wave / 2 + 1), let h = holes.filter({ $0.open > 0.95 }).randomElement() {
            var r = Drone(p: spot(h), goal: .zero, wait: rnd(2, 4)); let a = rnd(-0.62, 0.62), k = rnd(1.25, 1.85)
            r.goal = SIMD3(sin(a) * k, rnd(-0.28, 0.24), -cos(a) * k)
            drones.append(r); left -= 1; spawn = max(0.7, 2.2 - Float(wave) * 0.2)
        }
        for i in drones.indices {
            drones[i].flash = max(0, drones[i].flash - dt * 5)
            let g = eye * 0.5 + drones[i].goal + SIMD3(0.12 * sin(time * 0.9 + Float(i) * 2), 0.07 * sin(time * 1.7 + Float(i)), 0)
            drones[i].p += (g - drones[i].p) * min(1, dt * 1.3)
            drones[i].wait -= dt
            if drones[i].wait <= 0, shots.count < 6 {
                let v = simd_normalize(eye - drones[i].p); shots.append((drones[i].p + v * 0.15, v * min(1.7, 0.95 + Float(wave) * 0.08), 0))
                drones[i].wait = rnd(2.2, 4.2) * max(0.5, 1 - Float(wave) * 0.05)
                if Float.random(in: 0...1) < 0.5 { let a = rnd(-0.62, 0.62), k = rnd(1.25, 1.85); drones[i].goal = SIMD3(sin(a) * k, rnd(-0.28, 0.24), -cos(a) * k) }
                events.append("tiro")
            }
        }
        if let f = gun.fire(hands, eye: eye) { shoot(from: f.from, dir: f.dir, eye: eye) }
        if left == 0, drones.isEmpty { wave += 1; left = 3 + wave * 2; spawn = 3; energy = min(100, energy + 20); text = "Onda \(wave)!"; textTime = 2.5; events.append("ponto") }
        if energy <= 0 {
            if points > best { UserDefaults.standard.set(points, forKey: "invasao.recorde") }
            text = points > best ? "Recorde novo: \(points)!" : "Eles venceram. \(points) pontos"; textTime = 9; over = 5; drones = []; events.append("sino")
        }
    }
}

// MARK: dragão

struct DragonGame: Arena {
    let id: Float = 17
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    private(set) var p = SIMD3<Float>(1.2, 0.5, -2.0)
    private var v = SIMD3<Float>(repeating: 0), yaw: Float = 0, flap: Float = 0
    private(set) var sit: Float = 0
    private var goal = SIMD3<Float>(0.4, 0.15, -1.1), roam: Float = 3
    private(set) var food: SIMD3<Float>?
    private var foodTime: Float = 0, holding = false
    private var fire: Float = 0, fireAt = SIMD3<Float>(0, 0, -2), aim: Float = 0
    private var hearts: Float = 99, pet: Float = 0, open: Float = 0
    /// Maçãs que ele já comeu: ele cresce e muda de cor.
    private(set) var meals = UserDefaults.standard.integer(forKey: "dragao.macas")
    private var text = "Ele chegou!", textTime: Float = 3
    private var size: Float { 0.8 + 0.9 * min(1, Float(meals) / 30) }
    var score: (left: String, right: String, message: String) { ("Maçãs \(meals)", meals < 30 ? "Filhote" : "Adulto", text) }
    private var head: SIMD3<Float> { p + SIMD3(sin(yaw) * 0.20, 0.115, cos(yaw) * 0.20) * size }
    var data: [SIMD4<Float>] {
        [SIMD4(p, size), SIMD4(yaw, 0, flap, sit), SIMD4(0.25 * sin(time * 0.7), 0.3 * sin(time * 0.9), fire > 0.05 ? 1 : 0.1 + 0.1 * sin(time), fire), SIMD4(fireAt, 0),
         SIMD4(food ?? .zero, food == nil ? 0 : 1), SIMD4(hearts, 2.1 + Float(meals) * 0.11, 0, 0), SIMD4(p + SIMD3(0, 0.12 * size, 0), 0), SIMD4(head, 0)]
    }
    mutating func drop(_ q: SIMD3<Float>) { food = q; foodTime = 9 }
    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        time += dt; textTime -= dt; hearts += dt; pet -= dt; foodTime -= dt
        if textTime < 0 { text = "" }
        // comida na pinça
        if let g = hands.compactMap(\.pinch).first { drop(g); holding = true } else { holding = false }
        if food != nil, foodTime < 0 { food = nil }
        // dedo apontado: fogo
        let point = hands.first { $0.pointing }
        aim = point == nil ? 0 : aim + dt
        var target = goal, speed: Float = 0.9, face = eye - p
        let palm = hands.first { $0.open }
        open = palm == nil ? max(0, open - dt * 3) : min(1, open + dt * 2)
        if let f = food {
            let off = simd_normalize(SIMD3(p.x - f.x, 0, p.z - f.z) + SIMD3(0, 0, -0.01)) * 0.20 * size
            target = f + off + SIMD3(0, -0.115 * size, 0); speed = 1.4; face = f - p
            if simd_length(head - f) < 0.10 + 0.05 * size {
                food = nil; meals += 1; hearts = 0; UserDefaults.standard.set(meals, forKey: "dragao.macas"); events.append("nhac")
                text = meals == 30 ? "Ele virou adulto!" : "Nhac! Ele cresceu um pouquinho"; textTime = 2
            }
        } else if aim > 0.35, let h = point {
            let d = simd_normalize(h.tip - eye)
            fireAt = eye + d * 2.0
            target = eye + d * 0.95 + simd_normalize(simd_cross(d, SIMD3(0, 1, 0))) * 0.32 + SIMD3(0, 0.02, 0); face = fireAt - p; speed = 1.5
        } else if open > 0.4, let h = palm {
            target = h.position + SIMD3(0, 0.075 * size + 0.02, -0.02); speed = 1.5
        } else {
            roam -= dt
            if roam <= 0 || simd_length(goal - p) < 0.15 { roam = rnd(3, 6); let a = rnd(-0.55, 0.55), k = rnd(0.85, 1.6); goal = SIMD3(sin(a) * k, rnd(-0.22, 0.16), -cos(a) * k); target = goal }
            if simd_length(v) > 0.18 { face = v }
        }
        let landing = open > 0.4 && food == nil && aim <= 0.35 && palm != nil
        let want = (target - p) * 3, n = simd_length(want)
        v += ((n > speed ? want * speed / n : want) - v) * min(1, dt * 3.5)
        p += v * dt
        if landing, let h = palm, simd_length(p - target) < 0.10 {
            sit = min(1, sit + dt * 4); p += (h.position + SIMD3(0, 0.075 * size + 0.02, -0.02) - p) * min(1, dt * 14)
            if sit > 0.9, hearts > 6 { hearts = 0; text = "Ele gosta de você"; textTime = 2; events.append("filhote") }
        } else { sit = max(0, sit - dt * 4) }
        if pet <= 0, sit < 0.1, food == nil, hands.contains(where: { !$0.open && !$0.pointing && simd_length($0.position - p) < 0.2 }) { pet = 2.5; hearts = 0; events.append("filhote") }
        let shot = aim > 0.35 && food == nil && simd_length(p - target) < 0.35
        if shot, fire < 0.05 { events.append("fogo") }
        fire = shot ? min(1, fire + dt * 2.5) : max(0, fire - dt * 3)
        let y = atan2(face.x, face.z); var d = y - yaw
        while d > .pi { d -= 2 * .pi }; while d < -.pi { d += 2 * .pi }
        yaw += d * min(1, dt * 5)
        flap += dt * (8 + 5 * min(1, simd_length(v))) * (1 - sit)
    }
}

// MARK: chefão

struct BossGame: Arena {
    let id: Float = 18
    var floor: Float = 1.3, wall: Float = 2.4
    var events: [String] = []
    private(set) var time: Float = 0
    enum Move { case enter, idle(Float), wind(Float, Int, SIMD3<Float>), strike(Float, Int, SIMD3<Float>), stuck(Float, Int, SIMD3<Float>), charge(Float), beam(Float), core(Float), dead(Float), lost(Float) }
    private(set) var move = Move.enter
    private var hands2 = [SIMD3<Float>(-0.8, -0.3, -2.0), SIMD3<Float>(0.8, -0.3, -2.0)], glow: [Float] = [0, 0]
    private var sway: Float = 0, flash: Float = 0, core: Float = 0, laser: Float = 0, at = SIMD3<Float>(0, 0, 0), shield: Float = 0, shieldAt = SIMD3<Float>(0, 0, -0.4), hurt: Float = 0, fall: Float = 0, count = 0
    private var gun = Blaster(), punch = PunchDetector(), beamHit = false
    private(set) var energy: Float = 100, life: Float = 100
    private var text = "Tem algo atrás da parede…", textTime: Float = 3.5

    var score: (left: String, right: String, message: String) { ("Você \(Int(max(0, energy)))", "Chefão \(Int(max(0, life).rounded(.up)))", text) }
    var data: [SIMD4<Float>] {
        var d = [SIMD4<Float>](repeating: .zero, count: 12)
        d[0] = SIMD4(sway, flash, smooth((time - 2) / 1.6), core)
        for i in 0..<2 { d[1 + i] = SIMD4(hands2[i], glow[i]) }
        var charge: Float = 0
        if case .charge(let t) = move { charge = 1 - t / 1.3 } else if laser > 0 { charge = 1 }
        d[3] = SIMD4(at, laser); d[4] = SIMD4(shieldAt, shield); d[5] = SIMD4(0.25 * sin(time * 0.6), hurt, fall, charge)
        for (i, b) in gun.bolts.prefix(3).enumerated() { d[6 + i] = SIMD4(b.from, 0); d[9 + i] = SIMD4(b.to, b.life) }
        return d
    }
    private mutating func say(_ s: String, _ t: Float = 1.4) { text = s; textTime = t }
    mutating func damage(_ k: Float) { life -= k; flash = min(1, k / 4); if life <= 0 { move = .dead(9); say("Você derrubou o chefão!", 9); events += ["explode", "sino"] } }
    private mutating func pain(_ k: Float, _ s: String) { energy -= k; hurt = 1; events.append("dor"); say(s); if energy <= 0 { move = .lost(6); say("O chefão venceu. De novo!", 6); events.append("sino") } }
    /// Para os testes.
    mutating func skip(to m: Move) { time = max(time, 6); move = m }

    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        time += dt; flash = max(0, flash - dt * 4); hurt = max(0, hurt - dt * 2); textTime -= dt; gun.age(dt)
        if textTime < 0 { text = "" }
        sway += (eye.x * 0.8 + 0.25 * sin(time * 0.5) - sway) * min(1, dt)
        let front = hands.min { $0.position.z < $1.position.z }
        let hit = punch.update(front, eye: eye, dt: dt)
        // escudo: mão aberta na frente
        if let h = hands.first(where: \.open) { shieldAt += (h.position - shieldAt) * min(1, dt * 20); shield = min(1, shield + dt * 6) } else { shield = max(0, shield - dt * 6) }
        var goal = [SIMD3<Float>(sway - 0.85, -0.32 + 0.05 * sin(time * 1.6), -wall + 0.35), SIMD3<Float>(sway + 0.85, -0.32 + 0.05 * sin(time * 1.6 + 1), -wall + 0.35)], pace: Float = 5
        glow = [0, 0]; laser = 0
        var wantCore: Float = 0
        switch move {
        case .enter:
            goal = [SIMD3(-0.9, -0.3, -wall - 0.8), SIMD3(0.9, -0.3, -wall - 0.8)]; pace = 9
            if time > 2, time - dt <= 2 { events += ["explode", "rugido"] }
            if time > 5 { move = .idle(1); say("Desvie quando a mão dele brilhar", 3) }
        case .idle(let t):
            if t > 0 { move = .idle(t - dt); break }
            count += 1
            if count % 3 == 0 { move = .core(4); say("O peito abriu: atire!", 2); events.append("ponto") }
            else if count % 3 == 2 { move = .charge(1.3); say("Abra a mão para se defender!", 1.6); events.append("rugido") }
            else { move = .wind(1.0, Int.random(in: 0...1), eye) }
        case .wind(let t, let i, _):
            goal[i] = SIMD3(sway + (i == 0 ? -0.75 : 0.75), 0.35, -wall + 0.45); glow[i] = 1 - t
            move = t <= 0 ? .strike(0.24, i, eye) : .wind(t - dt, i, eye)
            if t <= 0 { events.append("sopro") }
        case .strike(let t, let i, let a):
            goal[i] = a + SIMD3(0, -0.02, -0.36); glow[i] = 1; pace = 18
            if t <= 0 {
                if simd_length(SIMD2(eye.x - a.x, eye.y - a.y)) > 0.14 { say("Desviou! Agora soque a mão dele") } else if shield > 0.6 { pain(4, "Defendeu, mas doeu") } else { pain(16, "Levou um soco gigante!") }
                if case .lost = move { break }
                move = .stuck(1.5, i, a + SIMD3(0, -0.02, -0.30))
            } else { move = .strike(t - dt, i, a) }
        case .stuck(let t, let i, let a):
            goal[i] = a; pace = 18
            if hit { damage(9); say("Boa! Acertou a mão"); events.append("soco"); if life > 0 { move = .idle(1.1) } } else { move = t <= 0 ? .idle(1) : .stuck(t - dt, i, a) }
        case .charge(let t):
            at = eye + SIMD3(0, -0.05, 0); beamHit = false
            move = t <= 0 ? .beam(1.4) : .charge(t - dt)
            if t <= 0 { events.append("laser") }
        case .beam(let t):
            at += (eye + SIMD3(0, -0.05, 0) - at) * min(1, dt * 2.5); laser = min(1, t * 4)
            if shield > 0.5, gap(shieldAt, eye, simd_normalize(SIMD3(sway, -0.05, -wall - 2) - eye)) < 0.24 { at = shieldAt; if textTime < 0.3 { say("Segure o escudo!", 0.6) } }
            else if simd_length(at - eye) < 0.22, !beamHit { beamHit = true; pain(14, "O raio te pegou!"); if case .lost = move { break } }
            move = t <= 0 ? .idle(1.2) : .beam(t - dt)
        case .core(let t):
            wantCore = 1; move = t <= 0 ? .idle(1) : .core(t - dt)
        case .dead(let t):
            fall = min(1, fall + dt * 0.35); move = .dead(t - dt)
            if t <= 0 { let f = floor, w = wall; self = BossGame(); floor = f; wall = w }
            return
        case .lost(let t):
            move = .lost(t - dt); if t <= 0 { let f = floor, w = wall; self = BossGame(); floor = f; wall = w }
            return
        }
        core += (wantCore - core) * min(1, dt * 5)
        for i in 0..<2 { hands2[i] += (goal[i] - hands2[i]) * min(1, dt * pace) }
        if time > 5, let f = gun.fire(hands, eye: eye) {
            events.append("laser")
            let heart = SIMD3<Float>(sway, -1.20, -wall - 2.1), big = SIMD3<Float>(sway, -0.6, -wall - 2.4)
            if core > 0.5, gap(heart, eye, f.dir) < 0.55 { gun.add(f.from, heart); damage(3.5) } else if gap(big, eye, f.dir) < 1.1 { gun.add(f.from, eye + f.dir * (wall + 2)); damage(0.4) } else { gun.add(f.from, eye + f.dir * 5) }
        }
    }
}
