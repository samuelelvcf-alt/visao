import UIKit

/// Aplicativo que guarda várias experiências.
final class HubPanel: Panel {
    init(appID: String, title: String, items: [Experience], ride: Bool, go: @escaping (Int) -> Void) {
        let cols = items.count == 4 ? 2 : min(3, items.count), rows = (items.count + cols - 1) / cols
        let w: CGFloat = 320, h: CGFloat = 230
        super.init(appID: appID, title: title, size: CGSize(width: CGFloat(cols) * (w + 14) + 42, height: CGFloat(rows) * (h + 14) + 126 + (ride ? 84 : 0)), width: 0.2 * Float(cols) + 0.04)
        for (i, e) in items.enumerated() {
            content.addSubview(VButton.tile(e.name, e.symbol, e.top, e.bottom, CGRect(x: 7 + CGFloat(i % cols) * (w + 14), y: 4 + CGFloat(i / cols) * (h + 14), width: w, height: h)) { go(e.id) })
        }
        guard ride else { return }
        let half = (content.bounds.width - 28) / 2, y = CGFloat(rows) * (h + 14) + 4
        func toggle(_ x: CGFloat, _ s: String, _ text: @escaping () -> String, _ flip: @escaping () -> Void) {
            var b: VButton!
            b = VButton(symbol: s, text: text(), size: 23) { [weak self] in _ = self; flip(); b.label.text = text() }
            b.frame = CGRect(x: x, y: y, width: half, height: 72)
            content.addSubview(b)
        }
        toggle(7, "eye.fill", { RideGame.comfort ? "Conforto: ligado (não enjoa)" : "Conforto: desligado" }) { RideGame.comfort.toggle() }
        toggle(21 + half, "speedometer", { RideGame.calm ? "Velocidade: calma" : "Velocidade: normal" }) { RideGame.calm.toggle() }
    }
    required init?(coder: NSCoder) { fatalError() }

    static func make(_ id: String, go: @escaping (Int) -> Void) -> HubPanel? {
        switch id {
        case "quarto": return HubPanel(appID: id, title: "Quarto Maluco", items: Experience.room, ride: false, go: go)
        case "maos": return HubPanel(appID: id, title: "Mãos Mágicas", items: Experience.hands, ride: false, go: go)
        case "feras": return HubPanel(appID: id, title: "Feras e Batalhas", items: Experience.beasts, ride: false, go: go)
        case "russa": return HubPanel(appID: id, title: "Montanha-russa", items: Experience.rides, ride: true, go: go)
        default: return nil
        }
    }
}

/// Placar da experiência, com sair e recomeçar. No escultor, as cores.
final class ArenaPanel: Panel {
    private let a = UILabel(), b = UILabel(), m = UILabel(), info = UILabel()
    struct Sculpt { var color: (Int) -> Void; var width: () -> Void; var mirror: () -> Bool; var undo: () -> Void; var clear: () -> Void }

    private var made: [(VButton, () -> String)] = [], names: [String] = []
    private let source: Buttoned?
    private static let row: CGFloat = 78

    /// Janela com botões: altura para as fileiras e, se tiver, o botão grandão.
    init(title: String, game: Buttoned, again: (() -> Void)?) {
        source = game
        let list = game.buttons, big = list.contains { $0.big }, rows = max(game.panelRows, (list.filter { !$0.big }.count + 3) / 4)
        super.init(appID: "arena", title: title, size: CGSize(width: 860, height: 250 + CGFloat(list.isEmpty && !(game is FootballGame || game is CleanGame) ? 0 : rows) * ArenaPanel.row + (big || game is LavaRunGame || game is CleanGame ? 128 : 0) + (game.detail == nil ? 0 : 190)), width: 0.56)
        head(again: again, y: 48)
        if game.detail != nil { info.frame = CGRect(x: 16, y: content.bounds.height - (game is FootballGame || game is CleanGame ? 176 : 200), width: content.bounds.width - 32, height: game is FootballGame || game is CleanGame ? 170 : 190); info.numberOfLines = 0; info.font = Style.font(28, .medium); info.textColor = .white; info.adjustsFontSizeToFitWidth = true; info.minimumScaleFactor = 0.6; content.addSubview(info) }
        fill(list)
    }
    /// Refaz os botões quando o jogo muda de etapa.
    private func fill(_ list: [ArenaButton]) {
        made.forEach { $0.0.removeFromSuperview() }; made = []; names = list.map(\.symbol)
        let w = content.bounds.width; var y: CGFloat = 102
        if let b = list.first(where: { $0.big }) {
            let q = VButton(text: b.title(), size: 50, base: UIColor(red: 0.08, green: 0.62, blue: 0.28, alpha: 1), action: b.act)
            q.frame = CGRect(x: 8, y: y, width: w - 16, height: 116); q.setNeedsLayout(); content.addSubview(q); made.append((q, b.title)); y += 128
        }
        let small = list.filter { !$0.big }, n = CGFloat(min(4, max(1, small.count))), tw = (w - 16 - (n - 1) * 10) / n
        for (i, b) in small.enumerated() {
            let q = VButton(symbol: b.symbol, text: b.title(), size: 21, action: b.act)
            q.frame = CGRect(x: 8 + CGFloat(i % Int(n)) * (tw + 10), y: y + CGFloat(i / Int(n)) * ArenaPanel.row, width: tw, height: 68); content.addSubview(q); made.append((q, b.title))
        }
    }
    private func head(again: (() -> Void)?, y: CGFloat) {
        let w = content.bounds.width
        for l in [a, b, m] { l.textColor = .white; l.adjustsFontSizeToFitWidth = true; content.addSubview(l) }
        a.font = Style.font(30, .bold); b.font = Style.font(30, .bold); b.textAlignment = .right
        a.textColor = UIColor(red: 0.55, green: 0.85, blue: 1, alpha: 1)
        m.font = Style.font(34, .semibold); m.textAlignment = .center
        a.frame = CGRect(x: 16, y: 0, width: w / 2 - 20, height: 44); b.frame = CGRect(x: w / 2, y: 0, width: w / 2 - 16, height: 44)
        m.frame = CGRect(x: 10, y: y, width: w - 20, height: 46)
        guard let again else { return }
        let r = VButton(symbol: "arrow.counterclockwise", text: nil, size: 22, action: again)
        r.accessibilityLabel = "Recomeçar"
        r.frame = CGRect(x: bounds.width - 16 - 60 * 3 + 4, y: 10, width: 52, height: 52)
        addSubview(r)
    }

    init(title: String, again: (() -> Void)?, sculpt: Sculpt? = nil) {
        source = nil
        super.init(appID: "arena", title: title, size: CGSize(width: 860, height: sculpt == nil ? 250 : 330), width: sculpt == nil ? 0.78 : 0.5)
        let w = content.bounds.width
        head(again: again, y: sculpt == nil ? 48 : 0)
        guard let s = sculpt else { return }
        let d: CGFloat = 74
        for (i, c) in Sculpture.colors.enumerated() {
            let k = c.x < 0 ? UIColor(white: 0.25, alpha: 1) : UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
            let q = VButton(symbol: c.x < 0 ? "rainbow" : nil, size: 28, base: k) { s.color(i) }
            q.accessibilityLabel = "Cor \(i + 1)"
            q.round = true
            q.frame = CGRect(x: 12 + CGFloat(i) * (w - 24 - d) / CGFloat(Sculpture.colors.count - 1), y: 46, width: d, height: d)
            content.addSubview(q)
        }
        let tools: [(String, String, () -> Void)] = [("lineweight", "Grossura", s.width), ("arrow.left.and.right", "Espelho", { _ = s.mirror() }), ("arrow.uturn.backward", "Desfazer", s.undo), ("trash", "Apagar tudo", s.clear)]
        let tw = (w - 16 - 3 * 10) / 4
        for (i, t) in tools.enumerated() {
            let q = VButton(symbol: t.0, text: t.1, size: 21, action: t.2)
            q.frame = CGRect(x: 8 + CGFloat(i) * (tw + 10), y: 132, width: tw, height: 62)
            content.addSubview(q)
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    func show(_ s: (left: String, right: String, message: String)) {
        if a.text != s.left { a.text = s.left }
        if b.text != s.right { b.text = s.right }
        if m.text != s.message { m.text = s.message }
        guard let g = source else { return }
        if let d = g.detail, info.text != d { info.text = d }
        let list = g.buttons
        if list.map(\.symbol) != names, !made.contains(where: { $0.0.hot }) || list.count != names.count { fill(list) }
        for (b, t) in made { let x = t(); if b.label.text != x { b.label.text = x } }
    }
}
