import AVFoundation
import GameController
import MediaPlayer
import UIKit

/// Traduz as letras que os controles baratos mandam fingindo ser teclado (padrão iCade).
struct ICade {
    enum Action: Equatable { case press, release, menu, stick(x: Float?, y: Float?) }
    /// Cada comando manda uma letra ao apertar e outra ao soltar.
    static func read(_ c: Character) -> Action? {
        switch c {
        case "w": return .stick(x: nil, y: 1)
        case "x": return .stick(x: nil, y: -1)
        case "e", "z": return .stick(x: nil, y: 0)
        case "d": return .stick(x: 1, y: nil)
        case "a": return .stick(x: -1, y: nil)
        case "c", "q": return .stick(x: 0, y: nil)
        case "y", "u", "i", "o", "h", "j": return .press
        case "t", "f", "m", "g", "r", "n": return .release
        case "k", "l": return .menu
        default: return nil // "p" e "v" são o soltar de "k" e "l"
        }
    }
}

/// Junta todo tipo de controle: de jogo, que finge ser teclado, mouse ou botão de volume.
final class RemoteInput: NSObject {
    static let shared = RemoteInput()

    /// Nome do último sinal, para a tela de teste.
    private(set) var lastSignal = "nenhum"
    private(set) var lastTime = 0.0
    private(set) var stick = SIMD2<Float>(repeating: 0)
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?
    var onMenu: (() -> Void)?
    var onSignal: (() -> Void)?

    /// O botão de volume só vira clique dentro do óculos.
    var volumeIsButton = false
    private var running = false
    private var volumeWatch: NSKeyValueObservation?
    private var volume: Float = 0.5
    private var restoring = 0.0
    private weak var volumeView: MPVolumeView?

    /// O controle foi usado há pouco: mostra a mira no centro.
    var isActive: Bool { lastTime > 0 && CACurrentMediaTime() - lastTime < 60 }

    func start(in view: UIView) {
        guard !running else { return }
        running = true
        let n = NotificationCenter.default
        n.addObserver(self, selector: #selector(refresh), name: .GCControllerDidConnect, object: nil)
        n.addObserver(self, selector: #selector(refresh), name: .GCKeyboardDidConnect, object: nil)
        n.addObserver(self, selector: #selector(refresh), name: .GCMouseDidConnect, object: nil)
        refresh()
        let v = MPVolumeView(frame: CGRect(x: -200, y: -200, width: 10, height: 10))
        view.addSubview(v) // com ela na tela, o iPhone não mostra a barra de volume
        volumeView = v
        volume = AVAudioSession.sharedInstance().outputVolume
        volumeWatch = AVAudioSession.sharedInstance().observe(\.outputVolume, options: [.new]) { [weak self] _, c in
            guard let new = c.newValue else { return }
            DispatchQueue.main.async { self?.volumeChanged(new) }
        }
    }

    func stop() {
        running = false
        volumeWatch = nil
        volumeView?.removeFromSuperview()
        NotificationCenter.default.removeObserver(self)
        onRelease = nil; onMenu = nil; onSignal = nil
        stick = .zero
    }

    /// Sinal de outro lugar (por exemplo, um toque na tela dentro do óculos).
    func signal(_ s: String) {
        lastSignal = s
        lastTime = CACurrentMediaTime()
        onSignal?()
    }
    private func press(_ s: String) { signal(s); onPress?() }
    private func menu(_ s: String) { signal(s); onMenu?() }
    /// Botão sem aviso de soltar.
    func tap(_ s: String) { press(s); onRelease?() }

    private func setVolume(_ v: Float) {
        restoring = CACurrentMediaTime()
        (volumeView?.subviews.first { $0 is UISlider } as? UISlider)?.value = v
    }
    private func volumeChanged(_ new: Float) {
        let old = volume
        guard volumeIsButton, Settings.shared.volumeClicks else { volume = new; return }
        if CACurrentMediaTime() - restoring < 0.25, abs(new - old) < 0.02 { return }
        guard abs(new - old) > 0.001 else { return }
        // guarda uma folga para os dois lados e volta o volume para onde estava
        volume = max(0.1, min(0.9, old))
        if new > old { tap("volume +") } else { menu("volume −") }
        setVolume(volume)
    }

    @objc private func refresh() {
        for c in GCController.controllers() {
            c.handlerQueue = .main
            let p = c.physicalInputProfile
            for (name, b) in p.buttons where !name.contains("Direction") && !name.contains("Thumbstick") {
                let isMenu = name.contains("Menu") || name.contains("Options") || name.contains("Button B") || name.contains("Home")
                b.pressedChangedHandler = { [weak self] _, _, down in
                    if isMenu { if down { self?.menu("controle: \(name)") } } else if down { self?.press("controle: \(name)") } else { self?.onRelease?() }
                }
            }
            for (_, d) in p.dpads {
                d.valueChangedHandler = { [weak self] _, x, y in
                    self?.stick = SIMD2(x, y)
                    if abs(x) + abs(y) > 0.3 { self?.signal("controle: direção") }
                }
            }
        }
        GCKeyboard.coalesced?.handlerQueue = .main
        GCKeyboard.coalesced?.keyboardInput?.keyChangedHandler = { [weak self] _, _, code, down in self?.key(code, down) }
        for m in GCMouse.mice() {
            m.handlerQueue = .main
            m.mouseInput?.leftButton.pressedChangedHandler = { [weak self] _, _, down in down ? self?.press("mouse: clique") : self?.onRelease?() }
            m.mouseInput?.rightButton?.pressedChangedHandler = { [weak self] _, _, down in if down { self?.menu("mouse: botão direito") } }
            m.mouseInput?.scroll.valueChangedHandler = { [weak self] _, _, y in self?.stick.y = max(-1, min(1, y)) }
        }
    }

    private func key(_ code: GCKeyCode, _ down: Bool) {
        switch code {
        case .returnOrEnter, .spacebar, .keypadEnter: if down { press("teclado: confirmar") } else { onRelease?() }
        case .escape, .tab: if down { menu("teclado: voltar") }
        case .upArrow: stick.y = down ? 1 : 0; signal("teclado: cima")
        case .downArrow: stick.y = down ? -1 : 0; signal("teclado: baixo")
        case .leftArrow: stick.x = down ? -1 : 0; signal("teclado: esquerda")
        case .rightArrow: stick.x = down ? 1 : 0; signal("teclado: direita")
        default:
            let first = GCKeyCode.keyA.rawValue
            guard down, code.rawValue >= first, code.rawValue < first + 26,
                  let u = UnicodeScalar(UInt32(97 + code.rawValue - first)) else {
                if down { press("teclado: tecla \(code.rawValue)"); onRelease?() }
                return
            }
            let c = Character(u)
            switch ICade.read(c) {
            case .press: press("letra \(c)")
            case .release: signal("letra \(c)"); onRelease?()
            case .menu: menu("letra \(c)")
            case .stick(let x, let y):
                if let x { stick.x = x }
                if let y { stick.y = y }
                signal("letra \(c)")
            case nil: signal("letra \(c)")
            }
        }
    }
}
