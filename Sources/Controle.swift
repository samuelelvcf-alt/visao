import AVFoundation
import GameController
import MediaPlayer
import UIKit
import simd

/// O que cada parte do controle faz dentro da realidade mista.
enum PadRole: String, CaseIterable {
    // na ordem de ensinar: os de trás ficam por último, porque alguns saem do aplicativo
    case a, cima, baixo, esquerda, direita, c, d, b, gatilho, agarrar
    /// Como pedir esse botão na tela de aprender.
    var ask: (title: String, what: String, symbol: String) {
        switch self {
        case .gatilho: return ("Aperte um botão de trás", "Clica também. Se sair do Visão, é só voltar: ele pula sozinho", "hand.point.up.left.fill")
        case .agarrar: return ("Aperte o outro botão de trás", "Agarra a janela. Se sair do Visão, é só voltar", "hand.raised.fill")
        case .cima: return ("Empurre a alavanca para CIMA", "A alavanca move a bolinha e rola as páginas", "arrow.up")
        case .baixo: return ("Empurre a alavanca para BAIXO", "A alavanca move a bolinha e rola as páginas", "arrow.down")
        case .esquerda: return ("Empurre a alavanca para a ESQUERDA", "A alavanca move a bolinha e rola as páginas", "arrow.left")
        case .direita: return ("Empurre a alavanca para a DIREITA", "A alavanca move a bolinha e rola as páginas", "arrow.right")
        case .a: return ("Aperte o A", "Clica no que a bolinha aponta", "a.circle.fill")
        case .b: return ("Aperte o B", "Volta", "b.circle.fill")
        case .c: return ("Aperte o C", "Abre e fecha o menu", "c.circle.fill")
        case .d: return ("Aperte o D", "Centraliza tudo na sua frente", "d.circle.fill")
        }
    }
}

/// Muitos controles baratos fingem ser um teclado: mandam uma letra ao apertar e outra ao soltar (jeito "iCade").
struct PadDecoder {
    private static func code(_ c: Character) -> Int { Int(c.asciiValue ?? 97) - 97 + 4 }
    private static let on = "wdxayhujikol".map(code), off = "eczqtrfnmpgv".map(code)
    /// Já deu para ver que é desse jeito.
    var pairs = false
    /// Na tela de aprender, a letra de soltar vale mesmo se a de apertar demorou.
    var learning = false
    private var open = Set<Int>(), started: [Int: Double] = [:], quick: [Int: Double] = [:]

    mutating func key(_ k: Int, _ down: Bool, at t: Double) -> [(String, Bool)] {
        let name = "k\(k)"
        if let i = Self.off.firstIndex(of: k) {
            let p = Self.on[i]
            if down, !pairs, let q = quick[p], t - q < 20 { pairs = true; open = []; quick = [:] }
            guard pairs else { return [(name, down)] }
            return down && open.remove(p) != nil ? [("k\(p)", false)] : []
        }
        let isOn = Self.on.contains(k)
        if pairs, isOn {
            guard down else { return [] }
            // o soltar se perdeu no caminho
            if !open.insert(k).inserted { return [(name, false), (name, true)] }
            return [(name, true)]
        }
        if down { started[k] = t } else if isOn, let s = started[k], learning || t - s < 0.08 { quick[k] = t }
        return [(name, down)]
    }
}

/// Controle Bluetooth: teclado, videogame, mouse ou botões de volume viram os mesmos botões aqui dentro.
final class Pad: NSObject {
    static let shared = Pad()
    /// Alguém escutando os sinais crus (tela de aprender)?
    var onToken: ((String, Bool) -> Void)? { didSet { decoder.learning = onToken != nil; if onToken != nil { decoder.pairs = false }; watchVolume() } }
    var onRole: ((PadRole, Bool) -> Void)?
    var onMove: ((Float, Float) -> Void)?
    /// Chegou sinal que ninguém ensinou ainda.
    var onUnknown: (() -> Void)?
    private(set) var held = Set<PadRole>()
    private var tokens: [String: PadRole] = [:]
    private var decoder = PadDecoder()
    private let store: UserDefaults
    private(set) var learned: [String: PadRole] = [:]

    /// O que dá para adivinhar sem ensinar.
    static let usual: [String: PadRole] = [
        "k82": .cima, "k81": .baixo, "k80": .esquerda, "k79": .direita, "k40": .gatilho, "k41": .agarrar,
        "k26": .cima, "k27": .baixo, "k4": .esquerda, "k7": .direita,
        "s:cima": .cima, "s:baixo": .baixo, "s:esquerda": .esquerda, "s:direita": .direita,
        "g:Right Trigger": .gatilho, "g:Left Trigger": .gatilho, "g:Right Shoulder": .agarrar, "g:Left Shoulder": .agarrar,
        "g:Button A": .a, "g:Button B": .b, "g:Button X": .c, "g:Button Y": .d, "g:Button Menu": .c,
        "m1": .gatilho, "m2": .agarrar]

    init(store: UserDefaults = .standard) {
        self.store = store
        super.init()
        for (k, v) in store.dictionary(forKey: "controle") as? [String: String] ?? [:] { learned[k] = PadRole(rawValue: v) }
        decoder.pairs = store.bool(forKey: "controlePares")
    }
    var isTaught: Bool { !learned.isEmpty }
    func teach(_ m: [String: PadRole]) {
        learned = m; held = []; tokens = [:]
        store.set(m.mapValues(\.rawValue), forKey: "controle")
        store.set(decoder.pairs, forKey: "controlePares")
        watchVolume()
    }
    func forget() { store.removeObject(forKey: "controle"); store.removeObject(forKey: "controlePares"); learned = [:]; held = []; tokens = [:]; decoder = PadDecoder(); watchVolume() }

    /// Alavanca: -1, 0 ou 1 para cada lado.
    var stick: SIMD2<Float> {
        SIMD2((held.contains(.direita) ? 1 : 0) - (held.contains(.esquerda) ? 1 : 0), (held.contains(.cima) ? 1 : 0) - (held.contains(.baixo) ? 1 : 0))
    }
    /// A alavanca só manda dois sinais (próximo e anterior)?
    var oneAxis: Bool { let r = Set(learned.values); return r.contains(.cima) && r.contains(.baixo) && !r.contains(.esquerda) && !r.contains(.direita) }
    var pressing: Bool { held.contains(.gatilho) || held.contains(.a) }

    func signal(_ t: String, _ down: Bool) {
        if let f = onToken { f(t, down); return }
        guard let r = down ? (learned[t] ?? Self.usual[t]) : tokens.removeValue(forKey: t) else { if down { onUnknown?() }; return }
        if down {
            tokens[t] = r
            if held.insert(r).inserted { onRole?(r, true) }
        } else if !tokens.values.contains(r), held.remove(r) != nil { onRole?(r, false) }
    }
    /// Sinal que não avisa quando solta.
    func pulse(_ t: String, _ hold: Double = 0.12) {
        ends[t]?.cancel()
        if ends[t] == nil { isPulse = true; signal(t, true); isPulse = false }
        let w = DispatchWorkItem { [weak self] in guard let self else { return }; self.ends[t] = nil; self.isPulse = true; self.signal(t, false); self.isPulse = false }
        ends[t] = w
        DispatchQueue.main.asyncAfter(deadline: .now() + hold, execute: w)
    }
    private var ends: [String: DispatchWorkItem] = [:]
    /// O sinal de agora é só um toque: o controle não conta quando solta.
    private(set) var isPulse = false

    /// Tecla vinda do Bluetooth. O mesmo aperto pode chegar por dois caminhos do iPhone: só um vale.
    func key(_ code: Int, _ down: Bool, raw: Bool, at t: Double = CACurrentMediaTime()) {
        if raw { rawAt = t } else if t - rawAt < 5 { return }
        if down == keys.contains(code) { return }
        if down { keys.insert(code) } else { keys.remove(code) }
        let was = decoder.pairs
        for (n, d) in decoder.key(code, down, at: t) { signal(n, d) }
        if decoder.pairs != was, onToken == nil { store.set(decoder.pairs, forKey: "controlePares") }
    }
    private var keys = Set<Int>(), rawAt = -99.0

    // MARK: ligar

    private weak var host: UIView?
    private var started = false
    func start(in v: UIView) {
        host = v
        watchVolume()
        guard !started else { return }
        started = true
        let n = NotificationCenter.default
        n.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { [weak self] _ in self?.hookKeyboard() }
        n.addObserver(forName: .GCMouseDidConnect, object: nil, queue: .main) { [weak self] x in if let m = x.object as? GCMouse { self?.hook(m) } }
        n.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] x in if let c = x.object as? GCController { self?.hook(c) } }
        // desligou no meio de um aperto: solta tudo
        for k in [Notification.Name.GCKeyboardDidDisconnect, .GCMouseDidDisconnect, .GCControllerDidDisconnect, UIApplication.willResignActiveNotification] {
            n.addObserver(forName: k, object: nil, queue: .main) { [weak self] _ in self?.releaseAll() }
        }
        hookKeyboard(); GCMouse.mice().forEach(hook); GCController.controllers().forEach(hook)
    }
    private func releaseAll() { keys = []; for t in Array(tokens.keys) { signal(t, false) } }
    private func hookKeyboard() {
        GCKeyboard.coalesced?.keyboardInput?.keyChangedHandler = { [weak self] _, _, code, down in self?.key(code.rawValue, down, raw: true) }
    }
    private func hook(_ m: GCMouse) {
        guard let i = m.mouseInput else { return }
        i.mouseMovedHandler = { [weak self] _, x, y in self?.onMove?(x, y) }
        i.leftButton.pressedChangedHandler = { [weak self] _, _, d in self?.signal("m1", d) }
        i.rightButton?.pressedChangedHandler = { [weak self] _, _, d in self?.signal("m2", d) }
        i.middleButton?.pressedChangedHandler = { [weak self] _, _, d in self?.signal("m3", d) }
    }
    private func hook(_ c: GCController) {
        let p = c.physicalInputProfile
        for (name, b) in p.buttons where !name.contains("Direction Pad") && !(name.contains("Thumbstick") && !name.contains("Button")) {
            b.pressedChangedHandler = { [weak self] _, _, d in self?.signal("g:\(name)", d) }
        }
        for (_, s) in p.dpads {
            var now: String?
            s.valueChangedHandler = { [weak self] _, x, y in
                let far = max(abs(x), abs(y)), next = far < (now == nil ? 0.5 : 0.35) ? nil : "s:" + (abs(x) > abs(y) ? (x > 0 ? "direita" : "esquerda") : (y > 0 ? "cima" : "baixo"))
                guard next != now else { return }
                if let o = now { self?.signal(o, false) }
                now = next
                if let o = next { self?.signal(o, true) }
            }
        }
    }

    // MARK: botões de volume e de música

    private var volume: MPVolumeView?, seen: NSKeyValueObservation?, base: Float = 0.5, media: [(MPRemoteCommand, Any)] = [], hush: AVAudioPlayer?
    /// Só mexe no volume se o controle usar esses botões, ou enquanto aprende.
    private func watchVolume() {
        let want = host != nil && (onToken != nil || learned.keys.contains { $0.hasPrefix("v") || $0.hasPrefix("r") })
        guard want != (seen != nil) else { return }
        if !want {
            seen = nil; volume?.removeFromSuperview(); volume = nil
            for (c, o) in media { c.removeTarget(o) }
            media = []
            hush?.stop(); hush = nil
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        let v = MPVolumeView(frame: CGRect(x: -400, y: -400, width: 200, height: 40))
        host?.addSubview(v); volume = v
        let s = AVAudioSession.sharedInstance()
        base = min(0.9, max(0.1, s.outputVolume))
        seen = s.observe(\.outputVolume, options: [.new]) { [weak self] _, c in
            guard let n = c.newValue else { return }
            DispatchQueue.main.async { self?.volumeChanged(n) }
        }
        // no volume mínimo ou máximo o botão não avisaria nada
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.putBack() }
        // o iPhone só entrega os botões de música para quem está tocando: toca silêncio
        hush = try? AVAudioPlayer(data: Self.silence)
        hush?.numberOfLoops = -1
        playHush()
        let r = MPRemoteCommandCenter.shared()
        for (c, t) in [(r.togglePlayPauseCommand, "r:tocar"), (r.playCommand, "r:tocar"), (r.pauseCommand, "r:tocar"), (r.nextTrackCommand, "r:proxima"), (r.previousTrackCommand, "r:anterior")] {
            media.append((c, c.addTarget { [weak self] _ in DispatchQueue.main.async { self?.pulse(t); self?.playHush() }; return .success }))
        }
        // alavanca segurada vira "avançar" e "voltar": esses avisam quando soltam
        for (c, t) in [(r.seekForwardCommand, "r:proxima"), (r.seekBackwardCommand, "r:anterior")] {
            media.append((c, c.addTarget { [weak self] e in
                let on = (e as? MPSeekCommandEvent)?.type == .beginSeeking
                DispatchQueue.main.async { self?.signal(t, on) }
                return .success
            }))
        }
    }
    private func playHush() {
        guard let h = hush else { return }
        h.play()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: "Visão", MPNowPlayingInfoPropertyPlaybackRate: 1.0]
        MPNowPlayingInfoCenter.default().playbackState = .playing
    }
    /// Dois segundos de som nenhum, em WAV.
    static let silence: Data = {
        let n: UInt32 = 32000
        var d = Data("RIFF".utf8)
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        put(36 + n); d.append(Data("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(8000)); put(UInt32(16000)); put(UInt16(2)); put(UInt16(16))
        d.append(Data("data".utf8)); put(n); d.append(Data(count: Int(n)))
        return d
    }()
    private func volumeChanged(_ n: Float) {
        guard seen != nil, abs(n - base) > 0.012 else { return }
        pulse(n > base ? "v+" : "v-", 0.25)
        putBack()
    }
    /// Devolve o volume para onde estava: o botão serve para clicar.
    private func putBack() { (volume?.subviews.compactMap { $0 as? UISlider }.first)?.setValue(base, animated: false); (volume?.subviews.compactMap { $0 as? UISlider }.first)?.sendActions(for: .valueChanged) }
}

/// Bolinha movida pela alavanca. Fica parada no quarto, não grudada no rosto, e some quando não é usada.
struct PadAim {
    private(set) var yaw: Float = 0, pitch: Float = 0
    private var held: Float = 0
    var direction: SIMD3<Float> { SIMD3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) }
    mutating func point(at d: SIMD3<Float>) { yaw = atan2(-d.x, -d.z); pitch = asin(max(-1, min(1, d.y))) }
    mutating func push(_ s: SIMD2<Float>, dt: Float) {
        guard simd_length(s) > 0 else { held = 0; return }
        held += dt
        // começa devagar, para acertar botão pequeno, e acelera
        let v = 0.16 + 0.85 * min(1, held / 0.9), n = simd_normalize(s)
        nudge(n.x * v * dt, n.y * v * dt)
    }
    mutating func nudge(_ x: Float, _ y: Float) { yaw -= x / max(0.3, cos(pitch)); pitch = max(-1.35, min(1.35, pitch + y)) }
    /// Não deixa a bolinha sair de vista quando a cabeça vira.
    mutating func keep(near f: SIMD3<Float>, within a: Float) {
        let d = direction, c = simd_dot(d, f)
        guard c < cos(a) else { return }
        let side = d - f * c, l = simd_length(side)
        point(at: l < 1e-3 ? f : f * cos(a) + side / l * sin(a))
    }
}

/// Ensina o app: aperta cada botão uma vez.
final class PadPanel: Panel {
    private let icon = UIImageView(), title = UILabel(), what = UILabel(), last = UILabel(), help = UILabel(), count = UILabel()
    private var skip: VButton!, again: VButton!
    private var at = 0, map: [String: PadRole] = [:], waiting: String?, got = 0
    private let pad: Pad
    private(set) var done = false
    private var left: NSObjectProtocol?, exits = 0
    init(pad: Pad = .shared) {
        self.pad = pad
        super.init(appID: "controle", title: "Controle", size: CGSize(width: 860, height: 656), width: 0.46)
        let w = content.bounds.width
        icon.contentMode = .center; icon.tintColor = .white
        icon.frame = CGRect(x: 0, y: 8, width: w, height: 110)
        content.addSubview(icon)
        for (l, y, h, s, k) in [(title, 122, 56, 40, UIFont.Weight.bold), (what, 180, 40, 25, .medium), (count, 226, 34, 21, .medium), (last, 268, 44, 24, .semibold), (help, 316, 88, 21, .medium)] as [(UILabel, Int, Int, Int, UIFont.Weight)] {
            l.frame = CGRect(x: 16, y: y, width: Int(w) - 32, height: h)
            l.font = Style.font(CGFloat(s), k); l.textColor = .white; l.textAlignment = .center; l.numberOfLines = 0
            l.adjustsFontSizeToFitWidth = true; l.minimumScaleFactor = 0.6
            content.addSubview(l)
        }
        what.textColor = UIColor(white: 1, alpha: 0.75); count.textColor = UIColor(white: 1, alpha: 0.55); help.textColor = UIColor(white: 1, alpha: 0.65)
        skip = VButton(text: "Não tenho esse", size: 25) { [weak self] in self?.pass() }
        again = VButton(text: "Começar de novo", size: 25) { [weak self] in self?.begin() }
        for (i, b) in [again!, skip!].enumerated() { b.frame = CGRect(x: 12 + CGFloat(i) * ((w - 36) / 2 + 12), y: 414, width: (w - 36) / 2, height: 72); content.addSubview(b) }
        begin()
        // apertou e o iPhone foi para a tela inicial: esse botão é do iPhone, segue para o próximo
        left = NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.escaped() }
    }
    deinit { if let l = left { NotificationCenter.default.removeObserver(l) } }
    func escaped() {
        guard !done, waiting == nil else { return }
        exits += 1; at += 1
        last.text = "Esse botão é do iPhone. Pulei: não aperte mais ele"
        last.textColor = .systemOrange
        show()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func begin() {
        at = 0; map = [:]; waiting = nil; done = false; got = 0; exits = 0
        pad.onToken = { [weak self] t, d in self?.heard(t, d) }
        last.text = "Nenhum sinal ainda"; last.textColor = UIColor(white: 1, alpha: 0.6)
        help.text = "O controle precisa estar conectado no Bluetooth do iPhone. Aperte e solte. Se não aparecer \"Recebi\", clique em Não tenho esse e siga em frente."
        show()
    }
    private func show() {
        let all = PadRole.allCases
        guard at < all.count else { finish(); return }
        let q = all[at].ask
        icon.image = UIImage(systemName: q.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 74, weight: .semibold))
        title.text = q.title; what.text = q.what; count.text = "\(at + 1) de \(all.count)"
        skip.label.text = "Não tenho esse"
    }
    private func heard(_ t: String, _ down: Bool) {
        guard !done else { return }
        if !down { if waiting == t { waiting = nil; at += 1; show() }; return }
        guard waiting == nil, at < PadRole.allCases.count else { return }
        got += 1
        last.textColor = Style.accent
        if let old = map[t], [.esquerda, .direita].contains(PadRole.allCases[at]), [.cima, .baixo].contains(old) {
            // alavanca de dois sinais: tudo bem, a bolinha pula de botão em botão
            waiting = t; last.text = "Tudo bem! A sua alavanca só tem dois sentidos"
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in if self?.waiting == t { self?.heard(t, false) } }
            return
        }
        if let old = map[t] { last.text = "Esse já é: \(old.name). Aperte outro, ou pule"; return }
        map[t] = PadRole.allCases[at]; waiting = t
        last.text = "Recebi! ✓  (\(Self.tell(t)))"
        Sound.shared.play("clique")
        // se o soltar não chegar, segue sozinho
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in if self?.waiting == t { self?.heard(t, false) } }
    }
    private func pass() { if done { onClose?(); return }; waiting = nil; at += 1; show() }
    private func finish() {
        done = true
        // sem nenhum botão de clicar, o que sobrou faz o clique
        var click = ""
        if !map.isEmpty, !map.values.contains(.a), !map.values.contains(.gatilho) {
            for r in [PadRole.agarrar, .d, .c, .b] { if let t = map.first(where: { $0.value == r })?.key { map[t] = .gatilho; click = r.name; break } }
        }
        if !map.isEmpty { pad.teach(map) }
        pad.onToken = nil
        let ok = !map.isEmpty
        icon.image = UIImage(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 74, weight: .semibold))
        title.text = ok ? "Controle pronto!" : "Nenhum botão chegou"
        what.text = ok ? "Botões que funcionam: \(Set(map.values).count) de \(PadRole.allCases.count)" : "O iPhone não recebeu nada do controle"
        count.text = ""; last.text = !ok ? "" : click.isEmpty ? "A clica · B volta · C menu · D centraliza" : "Quem clica agora é: \(click)"
        help.text = ok ? "Mostre a mão com o controle para a câmera e aponte. Com a mão abaixada, a alavanca move a bolinha." : "Veja no Bluetooth do iPhone se ele está Conectado. Depois desligue e ligue o controle e comece de novo."
        skip.label.text = "Fechar"
    }
    /// Que tipo de sinal chegou, para dar para contar.
    static func tell(_ t: String) -> String {
        switch t {
        case "v+": return "volume +"
        case "v-": return "volume −"
        case "r:tocar": return "tocar"
        case "r:proxima": return "próxima"
        case "r:anterior": return "anterior"
        default: return t.hasPrefix("k") ? "tecla \(t.dropFirst())" : t.hasPrefix("m") ? "mouse \(t.dropFirst())" : String(t.dropFirst(2))
        }
    }
    override func willClose() { if !done { pad.onToken = nil } }
}
extension PadRole {
    var name: String {
        switch self {
        case .gatilho: return "gatilho"
        case .agarrar: return "agarrar"
        case .a, .b, .c, .d: return "botão \(rawValue.uppercased())"
        default: return "alavanca \(rawValue)"
        }
    }
}
