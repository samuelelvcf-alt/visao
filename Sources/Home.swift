import AVFoundation
import CallKit
import Contacts
import UIKit
import simd

/// Bateria: quanto tem e quanto o Vision gastou desde que abriu.
final class Energy {
    static let shared = Energy()
    private var start: (level: Float, at: Double)?
    func begin() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let l = UIDevice.current.batteryLevel
        start = l < 0 ? nil : (l, CACurrentMediaTime())
    }
    static func text(level: Float, start: Float, minutes: Int, charging: Bool) -> String {
        let now = Int((level * 100).rounded())
        if charging { return "\(now)% carregando" }
        let used = Int(((start - level) * 100).rounded())
        return minutes < 3 ? "\(now)%" : "\(now)%  ·  gastou \(max(0, used))% em \(minutes) min"
    }
    var text: String {
        let d = UIDevice.current
        guard let s = start, d.batteryLevel >= 0 else { return "" }
        return Self.text(level: d.batteryLevel, start: s.level, minutes: Int((CACurrentMediaTime() - s.at) / 60), charging: d.batteryState != .unplugged)
    }
}

/// Percebe quando o iPhone foi largado parado (na mesa). Na cabeça ou na mão sempre treme um pouco.
struct StillWatch {
    private var position = SIMD3<Float>(repeating: 0), forward = SIMD3<Float>(0, 0, -1), since: Double?
    static let limit = 90.0
    mutating func reset() { since = nil }
    mutating func update(_ p: SIMD3<Float>, _ f: SIMD3<Float>, time: Double) -> Bool {
        guard let s = since, simd_length(p - position) < 0.004, simd_dot(f, forward) > 0.99996 else {
            since = time; position = p; forward = f
            return false
        }
        return time - s > Self.limit
    }
}

extension VButton {
    /// Cartão colorido com desenho em cima e nome embaixo.
    static func tile(_ name: String, _ symbol: String, _ top: UInt32, _ bottom: UInt32, _ f: CGRect, _ a: @escaping () -> Void) -> VButton {
        let b = VButton(symbol: symbol, size: 62, action: a)
        b.accessibilityLabel = name
        b.frame = f
        b.clipsToBounds = true
        let g = CAGradientLayer()
        g.colors = [AppInfo.c(top).cgColor, AppInfo.c(bottom).cgColor]
        g.frame = b.bounds
        b.layer.insertSublayer(g, at: 0)
        let l = UILabel(frame: CGRect(x: 8, y: f.height - 52, width: f.width - 16, height: 40))
        l.text = name; l.textColor = .white; l.textAlignment = .center; l.font = Style.font(23, .semibold)
        l.adjustsFontSizeToFitWidth = true
        b.addSubview(l)
        return b
    }
}

struct Person { var name: String; var number: String }

/// Ligações pelo próprio iPhone.
enum Phone {
    static func digits(_ s: String) -> String { s.filter { $0.isNumber || $0 == "+" } }
    /// Número do jeito que o WhatsApp pede: com o 55 na frente.
    static func whatsApp(_ s: String) -> String {
        let d = s.filter(\.isNumber)
        if s.trimmingCharacters(in: .whitespaces).hasPrefix("+") { return d }
        let n = d.hasPrefix("0") ? String(d.dropFirst()) : d
        return n.count == 10 || n.count == 11 ? "55" + n : n
    }
    static func open(_ s: String) { if let u = URL(string: s) { UIApplication.shared.open(u) } }
}

/// Tela inicial: aplicativos em quadradinhos e, embaixo, a barra com hora, abas e atalhos.
final class HomePanel: Panel {
    enum Tab: Int, CaseIterable { case apps, people, places }
    override var isChromeless: Bool { true }
    override var takesDrag: Bool { true }
    private let act: (AppInfo) -> Void
    private let go: (Int) -> Void
    private var page = UIView()
    private(set) var tab = Tab.apps
    private(set) var index = 0
    private var pages = 1
    private var tabs: [VButton] = []
    private let status = UILabel()
    private var timer: Timer?
    private var people: [Person]?
    private var chosen: Person?
    private var note = ""

    struct Extras { var quick: () -> Void = {}, center: () -> Void = {}, car: () -> Bool = { false } }
    init(open: @escaping (AppInfo) -> Void, go: @escaping (Int) -> Void, close: @escaping () -> Void, people: [Person]? = nil, extras: Extras = Extras()) {
        act = open
        self.go = go
        self.people = people
        super.init(appID: "menu", title: "", size: CGSize(width: 1180, height: 890), width: 0.66)
        // barra de baixo: hora e bateria, abas e atalhos
        let bar = UIView(frame: CGRect(x: 90, y: 772, width: 1000, height: 108))
        bar.backgroundColor = Style.glass
        bar.layer.cornerRadius = 54
        bar.layer.borderWidth = 1
        bar.layer.borderColor = UIColor(white: 1, alpha: 0.12).cgColor
        content.addSubview(bar)
        let quick = VButton(base: .clear, action: extras.quick)
        quick.accessibilityLabel = "Ajustes rápidos"
        quick.frame = CGRect(x: 14, y: 12, width: 288, height: 84)
        status.frame = quick.bounds.insetBy(dx: 14, dy: 4)
        status.numberOfLines = 2
        status.textColor = .white
        status.font = Style.font(21, .semibold)
        status.adjustsFontSizeToFitWidth = true
        quick.addSubview(status)
        bar.addSubview(quick)
        let line = UIView(frame: CGRect(x: 314, y: 26, width: 2, height: 56)); line.backgroundColor = UIColor(white: 1, alpha: 0.18); bar.addSubview(line)
        var car: VButton?
        let items: [(String, String, () -> Void)] = [
            ("square.grid.3x3.fill", "Apps", { [weak self] in DispatchQueue.main.async { self?.folder = nil; self?.show(.apps) } }),
            ("person.2.fill", "Pessoas", { [weak self] in DispatchQueue.main.async { self?.show(.people) } }),
            ("mountain.2.fill", "Ambientes", { [weak self] in DispatchQueue.main.async { self?.show(.places) } }),
            ("car.fill", "Viagem", { car?.base = extras.car() ? Style.accent : Style.chip }),
            ("viewfinder", "Centralizar", extras.center), ("xmark", "Fechar", close)]
        for (i, t) in items.enumerated() {
            let b = VButton(symbol: t.0, size: 30, base: i == 3 && Settings.shared.car ? Style.accent : (i > 2 ? Style.chip : .clear), action: t.2)
            b.accessibilityLabel = t.1
            b.round = true
            b.frame = CGRect(x: 336 + CGFloat(i) * 108 + (i > 2 ? 14 : 0), y: 10, width: 66, height: 66)
            bar.addSubview(b)
            let l = UILabel(frame: CGRect(x: b.frame.midX - 54, y: 78, width: 108, height: 22))
            l.text = t.1; l.textAlignment = .center; l.textColor = UIColor(white: 1, alpha: 0.8); l.font = Style.font(16, .semibold)
            bar.addSubview(l)
            if i < 3 { tabs.append(b) }
            if i == 3 { car = b }
        }
        tick()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in self?.tick() }
        show(.apps)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func willClose() { timer?.invalidate() }

    private func tick() {
        let c = Clock.now(), e = Energy.shared.text
        status.text = c.0 + "  ·  " + c.1 + (e.isEmpty ? "" : "\n" + e)
    }

    func show(_ t: Tab, page n: Int = 0) {
        tab = t; index = n
        for (i, b) in tabs.enumerated() { b.base = i == t.rawValue ? UIColor(white: 1, alpha: 0.32) : .clear }
        page.removeFromSuperview()
        page = UIView(frame: CGRect(x: 60, y: 20, width: 1060, height: 740))
        content.addSubview(page)
        switch t {
        case .apps: apps()
        case .people: if let p = chosen { card(p) } else { faces() }
        case .places: places()
        }
        guard pages > 1 else { return }
        for i in 0..<pages {
            let d = UIView(frame: CGRect(x: 530 - CGFloat(pages) * 13 + CGFloat(i) * 26, y: 706, width: 12, height: 12))
            d.layer.cornerRadius = 6
            d.backgroundColor = UIColor(white: 1, alpha: i == index ? 1 : 0.35)
            page.addSubview(d)
        }
        for (s, dx) in [("chevron.left", -1), ("chevron.right", 1)] where (0..<pages).contains(index + dx) {
            let b = VButton(symbol: s, size: 26, base: Style.glass) { [weak self] in DispatchQueue.main.async { self?.turnPage(dx) } }
            b.round = true
            b.frame = CGRect(x: dx < 0 ? 380 : 616, y: 678, width: 64, height: 52)
            page.addSubview(b)
        }
    }
    private func turnPage(_ dx: Int) { if (0..<pages).contains(index + dx) { show(tab, page: index + dx) } }
    override func swipe(_ dx: CGFloat) { turnPage(dx < 0 ? 1 : -1) }

    private func bubble(_ name: String, _ c: CGPoint, _ d: CGFloat, _ b: VButton, faces: Bool = false) {
        b.accessibilityLabel = name
        b.frame = CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d)
        if faces { b.round = true } else {
            b.pop = true
            // um brilho leve em cima, como um ícone de verdade
            let g = CAGradientLayer()
            g.frame = b.bounds; g.cornerRadius = 34; g.cornerCurve = .continuous
            g.colors = [UIColor(white: 1, alpha: 0.24).cgColor, UIColor(white: 1, alpha: 0.02).cgColor, UIColor(white: 0, alpha: 0.16).cgColor]
            b.layer.insertSublayer(g, at: 0)
        }
        page.addSubview(b)
        let l = UILabel(frame: CGRect(x: c.x - 98, y: c.y + d / 2 + 7, width: 196, height: 30))
        l.text = name; l.font = Style.font(22, .semibold); l.textColor = .white; l.textAlignment = .center
        l.adjustsFontSizeToFitWidth = true
        l.layer.shadowOpacity = 0.7; l.layer.shadowRadius = 5; l.layer.shadowOffset = .zero
        page.addSubview(l)
    }

    private var folder: Int?
    func openFolder(_ i: Int) { folder = i; show(.apps) }
    /// Tela inicial com pastas; dentro da pasta, os aplicativos dela.
    private func apps() {
        pages = 1
        func spots(_ n: Int) -> [CGPoint] {
            // fileiras desencontradas, como colmeia
            let rows = n == 17 ? [6, 5, 6] : n > 9 ? [n / 3, n - n / 3 * 2, n / 3] : (n > 5 ? [n / 2, n - n / 2] : [n]), top = 110 + CGFloat(3 - rows.count) * 107
            return rows.enumerated().flatMap { r, k in (0..<k).map { CGPoint(x: 530 + (CGFloat($0) - CGFloat(k - 1) / 2) * (n > 15 ? 184 : 206), y: top + CGFloat(r) * 214) } }
        }
        if let f = folder {
            let list = Folder.all[f].apps.map(AppInfo.named), at = spots(list.count)
            let t = UILabel(frame: CGRect(x: 230, y: 4, width: 600, height: 60))
            t.text = Folder.all[f].name; t.font = Style.font(38, .bold); t.textColor = .white; t.textAlignment = .center; t.layer.shadowOpacity = 0.7; t.layer.shadowRadius = 5; t.layer.shadowOffset = .zero
            page.addSubview(t)
            for (a, p) in zip(list, at) { bubble(a.name, p, 144, VButton(symbol: a.symbol, size: 62, base: a.color) { [weak self] in self?.act(a) }) }
            let back = VButton(symbol: "chevron.left", text: "Voltar", size: 26, base: Style.glass) { [weak self] in DispatchQueue.main.async { self?.folder = nil; self?.show(.apps) } }
            back.frame = CGRect(x: 420, y: 640, width: 220, height: 72)
            page.addSubview(back)
            return
        }
        for (h, p) in zip(Folder.home, spots(Folder.home.count)) {
            if let id = h.app { let a = AppInfo.named(id); bubble(a.name, p, 136, VButton(symbol: a.symbol, size: 58, base: a.color) { [weak self] in self?.act(a) }); continue }
            let f = Folder.all[h.folder], b = VButton(base: Style.glass) { [weak self] in DispatchQueue.main.async { self?.openFolder(h.folder) } }
            bubble(f.name, p, 136, b)
            // miniaturas do que tem dentro
            for (i, a) in f.apps.prefix(4).map(AppInfo.named).enumerated() {
                let v = UIImageView(image: UIImage(systemName: a.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)))
                v.tintColor = .white; v.contentMode = .center; v.backgroundColor = a.color; v.layer.cornerRadius = 13; v.clipsToBounds = true
                v.frame = CGRect(x: 18 + CGFloat(i % 2) * 52, y: 18 + CGFloat(i / 2) * 52, width: 48, height: 48)
                b.addSubview(v)
            }
        }
    }

    private func places() {
        pages = 1
        let w: CGFloat = 256, h: CGFloat = 236
        for (i, p) in Place.all.enumerated() {
            page.addSubview(VButton.tile(p.name, p.symbol, p.top, p.bottom, CGRect(x: CGFloat(i % 4) * (w + 12), y: 40 + CGFloat(i / 4) * (h + 12), width: w, height: h)) { [weak self] in self?.go(p.id) })
        }
        let sleep = VButton(symbol: "bed.double.fill", text: "Sono", size: 26, base: AppInfo.c(0x3B4A8C)) { [weak self] in self?.go(PlacesPanel.sleep) }
        sleep.frame = CGRect(x: 0, y: 550, width: 524, height: 84)
        let back = VButton(symbol: "house.fill", text: "Voltar para o meu quarto", size: 26, base: Style.glass) { [weak self] in self?.go(0) }
        back.frame = CGRect(x: 536, y: 550, width: 524, height: 84)
        page.addSubview(sleep); page.addSubview(back)
    }

    // MARK: pessoas

    private func message(_ s: String) {
        let l = UILabel(frame: CGRect(x: 130, y: 220, width: 800, height: 200))
        l.text = s; l.numberOfLines = 0; l.textAlignment = .center; l.textColor = .white; l.font = Style.font(30, .semibold)
        l.backgroundColor = Style.glass; l.layer.cornerRadius = 44; l.clipsToBounds = true
        page.addSubview(l)
    }
    private func faces() {
        pages = 1
        guard let all = people else { message(note.isEmpty ? "Buscando os seus contatos…" : note); if note.isEmpty { load() }; return }
        guard !all.isEmpty else { message("Nenhum contato com telefone."); return }
        pages = (all.count + 9) / 10
        for (i, p) in all.dropFirst(index * 10).prefix(10).enumerated() {
            let hue = CGFloat(p.name.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 360 }) / 360
            let b = VButton(text: Self.initials(p.name), size: 46, base: UIColor(hue: hue, saturation: 0.45, brightness: 0.62, alpha: 1)) { [weak self] in
                DispatchQueue.main.async { self?.chosen = p; self?.show(.people, page: self?.index ?? 0) }
            }
            bubble(p.name, CGPoint(x: 114 + CGFloat(i % 5) * 208, y: 170 + CGFloat(i / 5) * 260), 160, b, faces: true)
        }
    }
    static func initials(_ n: String) -> String {
        let w = n.split(separator: " ")
        return ([w.first, w.count > 1 ? w.last : nil].compactMap { $0?.first }).map(String.init).joined().uppercased()
    }
    private func card(_ p: Person) {
        let back = index
        pages = 1
        let g = UIView(frame: CGRect(x: 230, y: 60, width: 600, height: 540))
        g.backgroundColor = Style.glass; g.layer.cornerRadius = 60
        page.addSubview(g)
        for (t, z, y) in [(p.name, 44, 120), (p.number, 28, 180)] as [(String, CGFloat, CGFloat)] {
            let l = UILabel(frame: CGRect(x: 250, y: y, width: 560, height: 56))
            l.text = t; l.textColor = .white; l.textAlignment = .center; l.font = Style.font(z, .semibold); l.adjustsFontSizeToFitWidth = true
            page.addSubview(l)
        }
        let green = AppInfo.c(0x20A04C), n = Phone.digits(p.number)
        let items: [(String, String, UIColor, String)] = [("phone.fill", "Ligar", green, "tel:\(n)"), ("video.fill", "FaceTime", green, "facetime:\(n)"), ("message.fill", "WhatsApp", AppInfo.c(0x127A5B), "https://wa.me/\(Phone.whatsApp(p.number))")]
        for (i, it) in items.enumerated() {
            let b = VButton(symbol: it.0, size: 50, base: it.2) { Phone.open(it.3) }
            bubble(it.1, CGPoint(x: 350 + CGFloat(i) * 180, y: 340), 126, b)
        }
        let x = VButton(symbol: "chevron.left", text: "Voltar", size: 26) { [weak self] in DispatchQueue.main.async { self?.chosen = nil; self?.show(.people, page: back) } }
        x.frame = CGRect(x: 400, y: 490, width: 260, height: 76)
        page.addSubview(x)
    }
    private func load() {
        CNContactStore().requestAccess(for: .contacts) { ok, _ in
            var out: [Person] = []
            if ok {
                let keys = [CNContactFormatter.descriptorForRequiredKeys(for: .fullName), CNContactPhoneNumbersKey as CNKeyDescriptor]
                let r = CNContactFetchRequest(keysToFetch: keys)
                r.sortOrder = .givenName
                try? CNContactStore().enumerateContacts(with: r) { c, _ in
                    if let n = c.phoneNumbers.first?.value.stringValue, let name = CNContactFormatter.string(from: c, style: .fullName) { out.append(Person(name: name, number: n)) }
                }
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if ok { self.people = out } else { self.note = "Para ligar daqui, libere em\nAjustes do iPhone › Vision › Contatos" }
                if self.tab == .people { self.show(.people) }
            }
        }
    }
}

/// Avisa quando tem ligação no iPhone. Não sabe de quem é: a Apple não conta.
final class CallWatcher: NSObject, CXCallObserverDelegate {
    enum State: Equatable { case none, ringing, calling, talking }
    private let observer = CXCallObserver()
    var onChange: ((State) -> Void)?
    override init() { super.init(); observer.setDelegate(self, queue: .main) }
    func callObserver(_ o: CXCallObserver, callChanged c: CXCall) {
        let live = o.calls.filter { !$0.hasEnded }
        if live.contains(where: \.hasConnected) { onChange?(.talking) } else if let f = live.first { onChange?(f.isOutgoing ? .calling : .ringing) } else { onChange?(.none) }
    }
}

final class CallPanel: Panel {
    override var isChromeless: Bool { true }
    private let label = UILabel()
    private var timer: Timer?
    private var from = Date()
    var state = CallWatcher.State.none { didSet { if state != oldValue { from = Date() }; tick() } }
    init() {
        super.init(appID: "ligacao", title: "", size: CGSize(width: 640, height: 100), width: 0.36)
        label.frame = bounds
        label.textColor = .white; label.textAlignment = .center; label.font = Style.font(30, .semibold)
        label.adjustsFontSizeToFitWidth = true
        label.layer.cornerRadius = 50; label.clipsToBounds = true
        content.addSubview(label)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func willClose() { timer?.invalidate() }
    static func clock(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }
    private func tick() {
        label.backgroundColor = state == .ringing ? AppInfo.c(0x2673E8) : AppInfo.c(0x1C8A44)
        switch state {
        case .ringing: label.text = "Estão te ligando. Atenda na tela do iPhone"
        case .calling: label.text = "Chamando…"
        case .talking: label.text = "Em ligação  " + Self.clock(Int(Date().timeIntervalSince(from)))
        case .none: label.text = "Ligação encerrada"
        }
    }
}

/// Botão de girar: quanto do ambiente cobre o quarto.
final class DialPanel: Panel {
    override var isChromeless: Bool { true }
    override var takesDrag: Bool { true }
    private let change: (Float) -> Void
    private let ring = CAShapeLayer(), knob = UIView(), label = UILabel()
    private(set) var value: Float
    init(_ v: Float, change: @escaping (Float) -> Void, close: @escaping () -> Void) {
        value = v
        self.change = change
        super.init(appID: "girar", title: "", size: CGSize(width: 420, height: 300), width: 0.2)
        let back = UIView(frame: CGRect(x: 90, y: 0, width: 240, height: 240))
        back.backgroundColor = Style.glass
        back.layer.cornerRadius = 120
        content.addSubview(back)
        let track = CAShapeLayer()
        let path = CGPath(ellipseIn: CGRect(x: -100, y: -100, width: 200, height: 200), transform: nil)
        for (l, c) in [(track, UIColor(white: 1, alpha: 0.2)), (ring, UIColor.white)] {
            l.path = path; l.fillColor = nil; l.strokeColor = c.cgColor; l.lineWidth = 14; l.lineCap = .round
            l.position = CGPoint(x: 120, y: 120)
            l.transform = CATransform3DMakeRotation(-.pi / 2, 0, 0, 1)
            l.actions = ["strokeEnd": NSNull()]
            back.layer.addSublayer(l)
        }
        knob.frame = CGRect(x: 0, y: 0, width: 30, height: 30)
        knob.layer.cornerRadius = 15
        knob.backgroundColor = Style.accent
        back.addSubview(knob)
        label.frame = CGRect(x: 30, y: 70, width: 180, height: 100)
        label.numberOfLines = 2; label.textAlignment = .center; label.textColor = .white; label.font = Style.font(28, .bold)
        back.addSubview(label)
        for (s, x, a) in [("minus", 0, -0.2), ("plus", 340, 0.2)] as [(String, CGFloat, Float)] {
            let b = VButton(symbol: s, size: 28, base: Style.glass) { [weak self] in self?.set((self?.value ?? 0) + a) }
            b.round = true
            b.frame = CGRect(x: x, y: 80, width: 80, height: 80)
            content.addSubview(b)
        }
        let x = VButton(symbol: "xmark", size: 20, base: Style.glass, action: close)
        x.round = true
        x.frame = CGRect(x: 184, y: 246, width: 52, height: 52)
        content.addSubview(x)
        draw()
    }
    required init?(coder: NSCoder) { fatalError() }
    func set(_ v: Float) { value = max(0, min(1, v)); draw(); change(value) }
    private func draw() {
        ring.strokeEnd = CGFloat(value)
        let a = CGFloat(value) * 2 * .pi - .pi / 2
        knob.center = CGPoint(x: 120 + cos(a) * 100, y: 120 + sin(a) * 100)
        label.text = "Ambiente\n\(Int((value * 100).rounded()))%"
    }
    /// Pinça e gira em volta do botão, como uma coroa. Puxar para o lado também vale.
    override func dragged(from a: CGPoint, to b: CGPoint, start: CGPoint) {
        let c = CGPoint(x: 210, y: 120)
        let u = CGPoint(x: a.x - c.x, y: a.y - c.y), v = CGPoint(x: b.x - c.x, y: b.y - c.y)
        if hypot(v.x, v.y) > 45, hypot(u.x, u.y) > 45 {
            set(value + Float(atan2(u.x * v.y - u.y * v.x, u.x * v.x + u.y * v.y) / (2 * .pi)))
        } else { set(value + Float((b.x - a.x) / 400)) }
    }
}

/// Ajuda para entrar no WhatsApp usando o mesmo iPhone.
final class LinkPanel: Panel {
    init(byNumber: @escaping () -> Void, copyAndOpen: @escaping () -> Void) {
        super.init(appID: "whatsajuda", title: "Entrar no WhatsApp sem QR code", size: CGSize(width: 760, height: 620), width: 0.4)
        let w = content.bounds.width
        func text(_ s: String, _ y: CGFloat, _ h: CGFloat) {
            let l = UILabel(frame: CGRect(x: 20, y: y, width: w - 40, height: h))
            l.text = s; l.numberOfLines = 0; l.textColor = .white; l.font = Style.font(24)
            content.addSubview(l)
        }
        func button(_ t: String, _ s: String, _ y: CGFloat, _ a: @escaping () -> Void) {
            let b = VButton(symbol: s, text: t, size: 25, base: AppInfo.c(0x127A5B), action: a)
            b.frame = CGRect(x: 14, y: y, width: w - 28, height: 72)
            content.addSubview(b)
        }
        button("1. Entrar com número de telefone", "number", 4, byNumber)
        text("Digite o seu número na janela do WhatsApp e avance. Vai aparecer um código de 8 letras.", 80, 80)
        button("2. Copiar o código e abrir o WhatsApp", "doc.on.doc.fill", 168, copyAndOpen)
        text("No WhatsApp do iPhone:\nConfigurações › Dispositivos conectados › Conectar dispositivo › Conectar com número de telefone. Digite o código e volte para o Vision.\n\nÉ só uma vez: depois ele fica conectado.", 246, 220)
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Um minuto de respiração.
final class BreathPanel: Panel {
    private let word = UILabel()
    private var timer: Timer?
    private var n = 0
    init() {
        super.init(appID: "respirar", title: "Respirar", size: CGSize(width: 640, height: 720), width: 0.4)
        let c = CGPoint(x: content.bounds.midX, y: 250)
        let flower = CALayer()
        flower.position = c
        for i in 0..<6 {
            let a = CGFloat(i) * .pi / 3, p = CALayer()
            p.bounds = CGRect(x: 0, y: 0, width: 190, height: 190)
            p.cornerRadius = 95
            p.position = CGPoint(x: cos(a) * 80, y: sin(a) * 80)
            p.backgroundColor = UIColor(hue: 0.45 + CGFloat(i) * 0.035, saturation: 0.6, brightness: 0.9, alpha: 0.36).cgColor
            flower.addSublayer(p)
        }
        content.layer.addSublayer(flower)
        for (k, a, b) in [("transform.scale", 0.35, 1.15), ("transform.rotation", 0, 1.2)] {
            let an = CABasicAnimation(keyPath: k)
            an.fromValue = a; an.toValue = b; an.duration = 4; an.autoreverses = true; an.repeatCount = .infinity
            an.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            an.isRemovedOnCompletion = false
            flower.add(an, forKey: k)
        }
        word.frame = CGRect(x: 0, y: 500, width: content.bounds.width, height: 60)
        word.textAlignment = .center; word.textColor = .white; word.font = Style.font(38, .semibold); word.text = "Inspire"
        content.addSubview(word)
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.n += 1
            self.word.text = self.n >= 15 ? "Muito bem" : (self.n % 2 == 0 ? "Inspire" : "Solte o ar")
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func willClose() { timer?.invalidate() }
}
