import Foundation
import simd

/// Por Dentro: objetos que se abrem peça por peça com um gesto.
final class OpenUpGame: SceneArena, Buttoned {
    let id: Float = 37
    var floor: Float = 1.3, wall: Float = 2.4, events: [String] = []
    private(set) var time: Float = 0
    /// Os prontos e os que vieram do computador.
    static var sent: [Exploded] = []
    static var all: [Exploded] { sent + Library.ready }
    /// Endereço para abrir no computador, quando a rede deixa.
    static var address: String?
    static var asked: String?
    private(set) var thing = OpenUpGame.all[0]
    private(set) var root = Root(p: P3(0.12, -0.06, -0.62), yaw: 0.45, k: 0.08)
    private var gone: Float = 1, armed = true
    private(set) var open: Float = 0, goal: Float = 0
    private var hands = HandPair(), offs: [P3] = [], running: Float = 0, big: Float = 1, spinning = true, showPC = false
    private(set) var held: (piece: Int, hand: Int, from: P3)?
    private var whole: (hand: Int, from: P3)?, stretch: (Float, Float)?, palm: Float = 0, rest: Float = 0, focus: Int?, focusTime: Float = 0, text = "", textTime: Float = 0

    init() { show(thing) }
    func show(_ t: Exploded) {
        thing = t; offs = [P3](repeating: P3(0, 0, 0), count: t.pieces.count); open = 0; goal = 0; held = nil; focus = nil; big = 1; root.k = t.k; root.yaw = 0.45; showPC = false
        say("Abra a mão para desmontar", 5); events.append("portal")
    }
    private func say(_ s: String, _ t: Float = 2) { text = s; textTime = t }
    private func step(_ d: Int) { let a = Self.all, i = a.firstIndex { $0 === thing } ?? 0; show(a[(i + d + a.count) % a.count]) }
    func toggle() { goal = goal > 0.5 ? 0 : 1; events.append(goal > 0.5 ? "sopro" : "clique"); if goal > 0.5 { say("Aponte ou pegue uma peça", 4) } }
    var buttons: [ArenaButton] {
        [ArenaButton(symbol: "hand.raised.fill", title: { [weak self] in self?.goal ?? 0 > 0.5 ? "MONTAR" : "ABRIR" }, big: true) { [weak self] in self?.toggle() },
         ArenaButton(symbol: "chevron.left", title: { "Anterior" }) { [weak self] in self?.step(-1) },
         ArenaButton(symbol: "chevron.right", title: { "Próximo" }) { [weak self] in self?.step(1) },
         ArenaButton(symbol: "plus.magnifyingglass", title: { "Maior" }) { [weak self] in if let g = self { g.big = min(3, g.big * 1.25) } },
         ArenaButton(symbol: "minus.magnifyingglass", title: { "Menor" }) { [weak self] in if let g = self { g.big = max(0.4, g.big * 0.8) } },
         ArenaButton(symbol: "rotate.3d", title: { [weak self] in self?.spinning == true ? "Parar giro" : "Girar" }) { [weak self] in self?.spinning.toggle() },
         ArenaButton(symbol: "desktopcomputer", title: { "Do computador" }) { [weak self] in self?.showPC.toggle() }]
    }
    var panelRows: Int { 2 }
    var detail: String? {
        if showPC { return Self.address.map { "No computador, no mesmo Wi-Fi, abra o navegador e digite:\n\($0)\nLá você escreve o nome ou manda a foto do que quer ver por dentro." } ?? "Conecte o iPhone no Wi-Fi e deixe o Vision usar a rede local (Ajustes › Vision › Rede Local)." }
        if let i = held?.piece ?? focus { let p = thing.pieces[i]; return p.name + "\n" + p.info }
        return thing.about
    }
    var score: (left: String, right: String, message: String) { (thing.name, "\(thing.pieces.count) peças", text) }

    /// Lugar da peça no objeto agora.
    private func place(_ i: Int) -> (P3, simd_quatf) {
        let p = thing.pieces[i], k = smooth(open), run = p.run.map { $0(running) } ?? (P3(0, 0, 0), turnY(0)), calm = 1 - k
        // funcionando só enquanto está montado
        let q = simd_slerp(turnY(0), run.1, 1), at = p.home + run.0 * calm
        return (at + p.out * open + offs[i], (calm > 0.02 ? q : run.1) * p.q)
    }
    func update(dt: Float, eye: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt; rest -= dt; focusTime -= dt; hands.update(g, eye: eye, dt: dt)
        if textTime < 0 { text = "" }; if focusTime < 0 { focus = nil }
        running += dt * (1 - smooth(open * 1.3))
        open += (goal - open) * min(1, dt * 3.2)
        let shrink: Float = 1 - 0.30 * smooth(open), size: Float = thing.k * big * shrink, ease: Float = min(1, dt * 6)
        root.k += (size - root.k) * ease
        if spinning, held == nil, whole == nil, stretch == nil { root.yaw += dt * 0.28 * (goal > 0.5 ? 0.35 : 1) }
        // mão aberta por um instante: abre ou fecha
        let flat = hands.h.contains { $0.on && $0.open && !$0.pinching && simd_length($0.palmV) < 0.5 }
        palm = flat ? palm + dt : 0
        // só vale de novo depois que a mão some ou fecha
        gone = flat ? 0 : gone + dt; if gone > 0.3 { armed = true }
        if palm > 0.28, armed, rest <= 0, held == nil { rest = 0.8; armed = false; toggle() }
        // duas pinças: puxar para os lados abre, juntar fecha
        if hands.h[0].pinching, hands.h[1].pinching {
            let d = simd_length(hands.h[0].pinch - hands.h[1].pinch)
            if stretch == nil { stretch = (d, open); held = nil; whole = nil } else if let s = stretch { goal = max(0, min(1.25, s.1 + (d - s.0) * 3.4)); open += (goal - open) * min(1, dt * 14) }
        } else if stretch != nil { stretch = nil; goal = goal > 0.12 ? goal : 0 }
        for (n, h) in hands.h.enumerated() where stretch == nil {
            if h.began, held == nil, whole == nil {
                if open > 0.15, let i = near(h.pinch, eye) { let w = root.into(h.pinch); held = (i, n, offs[i] - w); focus = i; focusTime = 6; events.append("toque") } else { whole = (n, root.p - h.pinch) }
            }
            if let x = held, x.hand == n { if h.pinching { let t = root.into(h.pinch) + x.from; offs[x.piece] += (t - offs[x.piece]) * min(1, dt * 18); focus = x.piece; focusTime = 5 } else { held = nil } }
            if let w = whole, w.hand == n { if h.pinching { let to: P3 = h.pinch + w.from - root.p, f: Float = min(1, dt * 14); root.p += to * f; root.yaw += h.pinchV.x * dt * 2.2 } else { whole = nil } }
            if h.pointing, held == nil, let i = near(h.tip, eye) { if focus != i { events.append("clique") }; focus = i; focusTime = 3.5 }
        }
        if held == nil { for i in offs.indices { offs[i] *= max(0, 1 - dt * (goal > 0.1 ? 1.4 : 5)) } }
    }
    private func near(_ p: P3, _ eye: P3) -> Int? {
        var best: (Int, Float)?
        for (i, x) in thing.pieces.enumerated() { let c = root.out(place(i).0), r = min(0.07, x.radius * root.k), a = aside(c, eye: eye, hand: p), far: Float = max(0, a.off - r * 0.6), s: Float = far + a.off * 0.5 + abs(a.along) * 0.2 + r * 0.04; if a.off < r + 0.02, abs(a.along) < 0.25, s < best?.1 ?? 9 { best = (i, s) } }
        return best?.0
    }
    var look: SceneLook { var l = SceneLook(); l.center = root.p; l.radius = 0.55 * max(1, big); l.shadow = 0.45; l.exposure = 0.74; return l }
    var solids: [Solid] {
        thing.pieces.enumerated().map { i, p in
            let (at, q) = place(i), hot = focus == i ? 0.22 + 0.10 * sin(time * 6) : 0
            return Solid(key: "obj-\(thing.key)-\(i)", version: 1, vertices: { p.mesh }, shadow: !p.glass, place: Root(p: root.out(at), k: root.k, tilt: root.q * q), ext: SIMD4(0, 0, hot, 0), soft: p.glass)
        }
    }
    func items(eye: P3) -> [Item] {
        var o: [Item] = []
        // linhas finas ligando a peça ao lugar dela
        if open > 0.3 { for i in thing.pieces.indices { let a = thing.pieces[i].home, b = place(i).0, d = b - a, l = simd_length(d); if l > 0.05 { o.append(Item(shape: .tube, p: a, q: simd_quatf(from: P3(0, 1, 0), to: d / l), s: P3(0.012, l, 0.012) / max(0.4, big), tint: SIMD4(0.3, 0.85, 1, 0.5), soft: true, shadow: false)) } } }
        return o
    }
    /// Para testes e fotos.
    func demo(_ i: Int, open k: Float) { show(Library.ready[i]); open = k; goal = k; spinning = false; root.k = thing.k * (1 - 0.30 * k) }
}
