import UIKit
import simd

/// Mão dentro do jogo, em metros, no canto do jogo.
struct GameHand {
    var position: SIMD3<Float>
    var time: Double
    var open: Bool
    /// Ponta do indicador, se está apontando, e o lugar da pinça (só fora das janelas).
    var tip = SIMD3<Float>(repeating: 0)
    var pointing = false
    var pinch: SIMD3<Float>?
    /// De que lado é (0 = esquerda, 1 = direita) e para onde o punho aponta na imagem.
    var side = 1
    var lean = SIMD3<Float>(repeating: 0)
    /// A inclinação foi medida em profundidade, não só na imagem.
    var deep = false
}

protocol Game {
    var id: Float { get }
    /// Dados para desenhar (U[11] em diante).
    var data: [SIMD4<Float>] { get }
    var events: [String] { get set }
    var score: (left: String, right: String, message: String) { get }
    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand])
}

struct PongGame: Game {
    let id: Float = 1
    var events: [String] = []
    static let table = SIMD3<Float>(0, -0.45, -1.35)
    private static let half = SIMD2<Float>(0.57, 1.03)
    private static let gravity: Float = 4.4
    private static let hitZ: Float = -0.46
    private static let robotZ: Float = -2.46

    private(set) var ball = SIMD3<Float>(0, -0.2, -2.4)
    private var vel = SIMD3<Float>(repeating: 0)
    private var live = false
    private var wait: Float = 1.8
    private var bounces = 0
    private(set) var paddle = SIMD3<Float>(0.15, -0.25, -0.46)
    private var hasPaddle = false
    private var paddleVel = SIMD3<Float>(repeating: 0)
    private(set) var robot = SIMD3<Float>(0, -0.15, -2.46)
    private var robotAim: Float = 0
    private var robotWillMiss = false
    private var rally = 0
    private(set) var me = 0
    private(set) var foe = 0
    private var text = "Prepare-se"

    var score: (left: String, right: String, message: String) { ("Você  \(me)", "\(foe)  Robô", text) }
    var data: [SIMD4<Float>] {
        [SIMD4(ball, live ? 1 : 0), SIMD4(paddle, hasPaddle ? 1 : 0), SIMD4(robot, robot.x * 0.6),
         SIMD4(robot.x * 0.65 - 0.12, 0, -2.80, 0), SIMD4(Self.table, 0)]
    }

    private mutating func shoot(to x: Float, z: Float, time t: Float) {
        let y = Self.table.y + 0.021
        vel = SIMD3((x - ball.x) / t, (y - ball.y) / t + Self.gravity * t / 2, (z - ball.z) / t)
        bounces = 0
    }
    private mutating func robotShot() {
        let pace = max(0.66, 0.86 - Float(rally) * 0.015)
        shoot(to: Float.random(in: -0.30...0.30), z: Float.random(in: -0.98 ... -0.82), time: pace)
        events.append("bola")
    }
    private mutating func point(mine: Bool) {
        live = false; rally = 0; wait = 1.8
        if mine { me += 1 } else { foe += 1 }
        text = mine ? "Ponto seu!" : "Ponto do robô"
        events.append("ponto")
        if max(me, foe) >= 7 && abs(me - foe) >= 2 {
            text = me > foe ? "Você venceu!" : "O robô venceu. Revanche?"
            events.append("sino"); wait = 5
        }
    }

    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        // a raquete fica onde a mão aparece, na altura em que a bola passa
        if let h = hands.min(by: { $0.position.z < $1.position.z }) {
            let d = h.position - eye
            if d.z < -0.05 {
                let k = (Self.hitZ - eye.z) / d.z
                var p = eye + d * max(0.3, min(3, k))
                p.z = Self.hitZ
                if hasPaddle && dt > 0 { paddleVel += ((p - paddle) / dt - paddleVel) * 0.3 }
                paddle = hasPaddle ? paddle + (p - paddle) * min(1, dt * 30) : p
                hasPaddle = true
            }
        } else { hasPaddle = false; paddleVel = .zero }

        let goal = live && vel.z < 0 ? robotAim : 0
        robot.x += max(-1.5 * dt, min(1.5 * dt, goal - robot.x))
        robot.y += ((live && vel.z < 0 && ball.z < -1.6 ? max(-0.36, min(0.0, ball.y)) : -0.16) - robot.y) * min(1, dt * 9)

        guard live else {
            wait -= dt
            ball = robot + SIMD3(0, 0.05, 0.06)
            if wait <= 0 {
                if max(me, foe) >= 7 && abs(me - foe) >= 2 { me = 0; foe = 0 }
                live = true; text = ""
                robotShot()
            }
            return
        }
        let old = ball
        vel.y -= Self.gravity * dt
        ball += vel * dt
        let y = Self.table.y + 0.021
        let q = ball - Self.table
        if ball.y < y, old.y >= y, abs(q.x) < Self.half.x + 0.02, abs(q.z) < Self.half.y + 0.02 {
            ball.y = y; vel.y = abs(vel.y) * 0.86; bounces += 1
            events.append("mesa")
            if bounces > 1 { point(mine: vel.z < 0); return }
        }
        // jogador
        if vel.z > 0, old.z < Self.hitZ, ball.z >= Self.hitZ, hasPaddle, bounces == 1 {
            let off = SIMD2(ball.x - paddle.x, ball.y - paddle.y)
            if simd_length(off) < 0.17 {
                rally += 1
                let x = max(-0.46, min(0.46, ball.x * 0.35 + paddleVel.x * 0.22 + off.x * 1.4))
                let power = min(1, max(0, simd_length(paddleVel) / 2.2))
                shoot(to: x, z: -1.95 - 0.18 * power, time: 0.80 - 0.20 * power)
                events.append("bola")
                robotAim = x + (x - ball.x) * 0.33
                robotWillMiss = Float.random(in: 0...1) < 0.10 + 0.22 * power + min(0.25, Float(rally) * 0.02) + abs(x) * 0.25
                if robotWillMiss { robotAim += robotAim > 0 ? -0.34 : 0.34 }
                return
            }
        }
        // robô
        if vel.z < 0, old.z > Self.robotZ, ball.z <= Self.robotZ, bounces == 1, !robotWillMiss, abs(ball.x - robot.x) < 0.26 { robotShot(); return }
        if ball.z > 0.4 || ball.y < -1.4 { point(mine: false) } else if ball.z < -3.2 { point(mine: true) }
    }
}

struct BoxGame: Game {
    let id: Float = 2
    var events: [String] = []
    private enum Move { case guarding(Float), windup(Float, right: Bool), strike(Float, right: Bool, at: SIMD3<Float>), back(Float, right: Bool), down(Float) }
    private var move = Move.guarding(2.5)
    private var time: Float = 0
    private(set) var me: Float = 100
    private(set) var foe: Float = 100
    private(set) var body = SIMD3<Float>(0, 0, -1.25)
    private var flash: Float = 0, stagger: Float = 0
    private var gloves = (SIMD3<Float>(-0.16, -0.18, -0.95), SIMD3<Float>(0.16, -0.18, -0.95))
    private var glow = (Float(0), Float(0))
    private var fist: GameHand?
    private var trail: [GameHand] = []
    private var cooldown: Float = 0
    private var text = "Lute!"
    private var textTime: Float = 2

    var score: (left: String, right: String, message: String) { ("Você  \(Int(max(0, me)))", "\(Int(max(0, foe)))  Robô", text) }
    private var head: SIMD3<Float> { body + SIMD3(0, 0.13, 0.02 - stagger * 0.12) }
    var data: [SIMD4<Float>] {
        [SIMD4(body, flash), SIMD4(gloves.0, glow.0), SIMD4(gloves.1, glow.1), SIMD4(head, 0), SIMD4(fist?.position ?? .zero, fist == nil ? 0 : 1)]
    }
    /// Um soco nessa direção (da mão).
    mutating func punch(from eye: SIMD3<Float>, toward d: SIMD3<Float>) {
        if case .down = move { return }
        guard cooldown <= 0 else { return }
        cooldown = 0.32
        let onHead = Self.gap(head, eye, d) < 0.20
        guard onHead || Self.gap(body + SIMD3(0, -0.36, 0), eye, d) < 0.27 else { return }
        foe -= onHead ? 8 : 5; flash = 1; stagger = 1
        events.append("soco"); say(onHead ? "Na cabeça!" : "No corpo!")
        if case .windup = move { move = .guarding(1.1) }
        if foe <= 0 { text = "Nocaute! Você venceu"; textTime = 9; move = .down(6); events.append("sino") }
    }
    private mutating func say(_ s: String) { text = s; textTime = 1.1 }
    private static func gap(_ p: SIMD3<Float>, _ o: SIMD3<Float>, _ d: SIMD3<Float>) -> Float { let v = p - o; return simd_length(v - d * simd_dot(v, d)) }

    mutating func update(dt: Float, eye: SIMD3<Float>, hands: [GameHand]) {
        time += dt
        flash = max(0, flash - dt * 4); stagger = max(0, stagger - dt * 3); cooldown -= dt; textTime -= dt
        if textTime < 0 { text = "" }
        let front = hands.min(by: { $0.position.z < $1.position.z })
        if let h = front, h.time != fist?.time {
            // outra mão: recomeça a medida para não virar um soco falso
            if let l = trail.last, simd_length(h.position - l.position) > 0.22 { trail = [] }
            trail.append(h)
            trail.removeAll { h.time - $0.time > 0.22 }
        }
        fist = front
        if front == nil { trail = [] }

        if case .down(let t) = move {
            body.y = max(-0.75, body.y - dt * (foe <= 0 ? 0.9 : 0))
            for (i, x) in [Float(-0.25), 0.25].enumerated() { let g = body + SIMD3(x, -0.6, 0.25); if i == 0 { gloves.0 = g } else { gloves.1 = g } }
            if t <= 0 { self = BoxGame(); events = ["sino"] } else { move = .down(t - dt) }
            return
        }
        // soco do jogador: a mão avançou rápido na direção do robô
        if cooldown <= 0, let h = front, !h.open, let a = trail.first, h.time - a.time > 0.05 {
            let go = a.position.z - h.position.z
            if go > 0.085, go / Float(h.time - a.time) > 0.65 {
                trail = []
                punch(from: eye, toward: simd_normalize(h.position - eye))
                if case .down = move { return }
            }
        }
        // robô balança e fica de frente
        body.x += (eye.x + 0.16 * sin(time * 0.9) - body.x) * min(1, dt * 2)
        body.y = 0.018 * sin(time * 4.2) + max(-0.35, min(0.25, eye.y)) * 0.8
        let rest = (body + SIMD3(-0.15, -0.13 + 0.015 * sin(time * 4), 0.30), body + SIMD3(0.15, -0.13 + 0.015 * sin(time * 4 + 1), 0.30))
        var goal = rest
        var speed: Float = 9
        glow = (0, 0)
        switch move {
        case .guarding(let t): move = t <= 0 ? .windup(0.8, right: Bool.random()) : .guarding(t - dt)
        case .windup(let t, let r):
            let p = body + SIMD3(r ? 0.34 : -0.34, 0.02, 0.02)
            if r { goal.1 = p; glow.1 = 1 - t / 0.8 } else { goal.0 = p; glow.0 = 1 - t / 0.8 }
            move = t <= 0 ? .strike(0.24, right: r, at: eye) : .windup(t - dt, right: r)
        case .strike(let t, let r, let at):
            speed = 17
            let p = at + SIMD3(0, -0.02, -0.17)
            if r { goal.1 = p; glow.1 = 1 } else { goal.0 = p; glow.0 = 1 }
            if t <= 0 {
                let dodged = simd_length(SIMD2(eye.x - at.x, eye.y - at.y)) > 0.13
                let guarded = front.map { simd_normalize($0.position - eye).z < -0.90 } ?? false
                if dodged { say("Desviou!") } else if guarded { me -= 2; events.append("mesa"); say("Defendeu!") } else { me -= 10; events.append("dor"); say("Levou um soco!") }
                if me <= 0 { text = "O robô venceu"; textTime = 9; move = .down(5); events.append("sino"); return }
                move = .back(0.45, right: r)
            } else { move = .strike(t - dt, right: r, at: at) }
        case .back(let t, let r): move = t <= 0 ? .guarding(Float.random(in: 0.9...2.2)) : .back(t - dt, right: r)
        case .down: break
        }
        gloves.0 += (goal.0 - gloves.0) * min(1, dt * speed)
        gloves.1 += (goal.1 - gloves.1) * min(1, dt * speed)
    }
}

/// Placar do jogo. Fechar o placar encerra o jogo.
final class ScorePanel: Panel {
    private let a = UILabel(), b = UILabel(), m = UILabel()
    init(title: String) {
        super.init(appID: "placar", title: title, size: CGSize(width: 860, height: 300), width: 0.8)
        let w = content.bounds.width
        a.frame = CGRect(x: 20, y: 0, width: w / 2 - 20, height: 80)
        b.frame = CGRect(x: w / 2, y: 0, width: w / 2 - 20, height: 80)
        m.frame = CGRect(x: 0, y: 84, width: w, height: 56)
        b.textAlignment = .right; m.textAlignment = .center
        for l in [a, b] { l.font = .monospacedDigitSystemFont(ofSize: 52, weight: .bold) }
        m.font = Style.font(36, .semibold)
        for l in [a, b, m] { l.textColor = .white; content.addSubview(l) }
        a.textColor = UIColor(red: 0.45, green: 0.7, blue: 1, alpha: 1)
        b.textColor = UIColor(red: 1, green: 0.5, blue: 0.45, alpha: 1)
    }
    required init?(coder: NSCoder) { fatalError() }
    func show(_ s: (left: String, right: String, message: String)) {
        if a.text != s.left { a.text = s.left }
        if b.text != s.right { b.text = s.right }
        if m.text != s.message { m.text = s.message }
    }
}
