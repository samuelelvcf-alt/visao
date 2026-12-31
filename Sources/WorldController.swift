import ARKit
import AVFoundation
import CoreMotion
import UIKit

/// Um olho: câmera no fundo, janelas no meio, mão por cima.
final class EyeView: UIView {
    let bg = MetalView(), windows = UIView(), hand = MetalView(), marks = UIView()
    let bones = CAShapeLayer(), ring = CAShapeLayer(), dot = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        backgroundColor = .black
        [bg, windows, hand, marks].forEach(addSubview)
        marks.isUserInteractionEnabled = false
        // o raio da mão até a janela
        bones.strokeColor = UIColor(white: 1, alpha: 0.55).cgColor
        bones.fillColor = nil
        bones.lineWidth = 2
        bones.lineCap = .round
        ring.fillColor = nil
        ring.lineWidth = 4
        ring.lineCap = .round
        dot.fillColor = Style.accent.cgColor
        [bones, ring, dot].forEach(marks.layer.addSublayer)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        [bg, windows, hand, marks].forEach { $0.frame = bounds }
        let s = window?.screen.scale ?? 3
        for m in [bg, hand] {
            // 2x já é nítido e poupa bateria
            m.metal.contentsScale = min(s, 2)
            m.metal.drawableSize = CGSize(width: max(1, bounds.width * min(s, 2)), height: max(1, bounds.height * min(s, 2)))
        }
    }

    override func hitTest(_ p: CGPoint, with e: UIEvent?) -> UIView? {
        let v = super.hitTest(p, with: e)
        return v === self || v === windows ? nil : v
    }
}

final class WorldController: UIViewController, ARSessionDelegate {
    private let session = ARSession()
    private let renderer = CameraRenderer()
    private let tracker = HandTracker()
    private let left = EyeView(), right = EyeView()
    private var mirrors: [ObjectIdentifier: UIView] = [:]
    private var panels: [Panel] = []
    private var keyboard: KeyboardPanel?
    private var vr: Bool
    private let demo: String?
    private var link: CADisplayLink?

    // último quadro
    private var camera = matrix_identity_float4x4
    private var intrinsics = simd_float3x3(SIMD3(1450, 0, 0), SIMD3(0, 1450, 0), SIMD3(960, 720, 1))
    private var imageSize = CGSize(width: 1920, height: 1440)
    private var placed = false

    // mão
    private var hand: HandSample?
    private var handSeen = 0.0
    private var tipFilter = OneEuro(), pinchFilter = OneEuro(minCutoff: 1.8, beta: 4)
    private var push = PushDetector()
    /// Clique de longe: raio da mão e onde ele bate.
    private var ray = HandRay(), rayHit: SIMD3<Float>?, palmSeen = -9.0
    /// Recorte da Apple: só fica ligado com a mão aparecendo, para poupar bateria.
    private var hasMatte = false, matteAt = -99.0, senses = Senses()
    // controle Bluetooth
    private var padAim = PadAim(), padRays = [HandRay(minCutoff: 0.8, beta: 7), HandRay(minCutoff: 0.8, beta: 7)], padSteady = [SteadyDepth(), SteadyDepth()], padRayAt = [-9.0, -9.0], padSpot: [SIMD2<Float>?] = [nil, nil], padNow = 1, padVote = 0, padAt = -999.0, padSeen = -999.0, padHand = false, padSide = false, padAsked = false, padOpen: Double?
    // trava de viagem
    private var carLock = CarLock(), carTime = 0.0
    private lazy var compass: CarCompass = { let c = CarCompass(); c.onCourse = { [weak self] in self?.carLock.gps($0, at: self?.carTime ?? 0) }; return c }()
    // cinema
    private var cine = CineState(), cineBar: CineBar?, cineUsed = 0.0, cineLooked = 0.0, cineByHand = false
    private var steady = SteadyDepth()
    /// Pinça rápida, sem arrastar: clica, como no Vision.
    private var tap: (panel: Panel, at: CGPoint, button: VButton?, start: Double, from: SIMD3<Float>)?
    // experiências
    private var arenaPanel: ArenaPanel?
    private var experience: Experience?
    private var arenaStarted = 0.0, floorAt = 0.0, aimAt = 0.0, hadSpot = true, lonely = 0.0
    /// Mundos com objetos de verdade (Lua e fundo do mar).
    private var realWorld: WorldScene?
    private var pinchOn = [false, false]
    private var pin: (id: UUID, at: SIMD3<Float>)?, lastEyeAt = 0.0, gazeAt = 0.0
    private let scanner = DepthScanner()
    // aspirador, foto de outro celular e nome do craque
    private let grabber = PhotoGrabber(), toolQueue = DispatchQueue(label: "aspirador", qos: .userInitiated)
    private var toolBusy = false, toolAt = 0.0, nameTag: TagPanel?, wasInside = false, padPlaying: Bool?
    private let recDot = UIButton(type: .custom)
    private var planesAt = 0.0
    // clima da casa e menu da mão
    private var weather = Weather(), orbs: [OrbPanel] = [], orbTime: Float = 0, houseFloor: Float = -1.35, houseAt = 0.0
    private var brightness: Float = 1, loud: Float = 1
    // rascunho na folha ou na parede
    private var sketch: SketchPanel?, sketchTools: SketchTools?, sketchBar: SketchBar?, sketchPin: ARAnchor?, sketchSwap = false
    private var seekUntil = 0.0, seekAt = 0.0, seekBusy = false, seekHits: [Sheet.Spot] = []
    private let seekQueue = DispatchQueue(label: "folha", qos: .userInitiated)
    // teclado na mesa
    private var table: TablePanel?, setup: TableSetupPanel?
    private weak var setupFor: WebPanel?
    private var setupSince: Double?, setupAt: [SIMD3<Float>] = [], setupStart = 0.0
    private var trackBuffer: (buffer: MTLBuffer, starts: [Int], cart: MTLBuffer, cartCount: Int)?
    private var sculptBuffer: MTLBuffer?, sculptVersion = -1, sculptCount = 0
    private var pushTarget: ObjectIdentifier?
    private var pointedAt = -1.0
    private var owner = HandOwner()
    private var locked: VButton?
    private var cutouts = [SIMD4<Float>](repeating: .zero, count: 4)
    private var lastEye: SIMD3<Float>?
    private var progress: Float = 0
    private var cursor: SIMD3<Float>?
    private var hot: VButton? { didSet { if oldValue !== hot { oldValue?.hot = false; hot?.hot = true } } }
    private enum Grab {
        case move(Panel, dir: SIMD3<Float>, dist: Float, handDist: Float)
        case scroll(Panel, at: CGPoint, last: CGPoint, start: CGPoint)
        case sketch(SketchGrab)
        case nothing
    }
    private var grab: Grab?
    // mundos e jogos
    private var world = WorldState()
    private var game: Game?
    private var gameFrame = LocalFrame()
    private var score: ScorePanel?
    private var gameHands: [GameHand] = []
    private var openPalm: SIMD3<Float>?
    // sono
    private var bed = Bed()
    private var night = SleepState()
    private var light: Float?
    private var marking = 0
    // tela inicial, ambiente, cinema e ligação
    private var immersion: Float = 1, immersionNow: Float = 1
    private var cinema: (panel: CineSource, pose: Pose, scale: Float)? { didSet { if (oldValue == nil) != (cinema == nil), !car { retrack() } } }
    private var dim: Float = 1
    private var pieces: [[(SIMD4<Float>, SIMD2<Float>)]] = [[], []], drawn: [HandSample?] = [nil, nil]
    private var still = StillWatch()
    private var asleepByStill = false
    private var wantsPlanes = false
    private let calls = CallWatcher()
    private weak var callPanel: CallPanel?
    private var sleeping = false
    private var resting: UIView?
    private let motion = CMMotionManager()
    private var motionToWorld: simd_quatf?
    private var goodEye: SIMD3<Float>?
    private var handDepth: Float = 0.5, handZ: Float = 0.5
    private var lastTime = 0.0
    private let started = CACurrentMediaTime()
    private weak var hintPanel: HintPanel?

    private var openSince: Double?, openAt = SIMD2<Float>(), openDone = false, openProgress: Float = 0

    private let toast = UILabel()
    private let hud = UIStackView()

    init(vr: Bool, demo: String?) {
        self.vr = vr
        self.demo = demo
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscapeRight }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.addSubview(left)
        view.addSubview(right)
        right.isUserInteractionEnabled = false
        for e in [left, right] {
            renderer?.configure(e.bg, opaque: true)
            renderer?.configure(e.hand, opaque: false)
            e.hand.isHidden = true
        }
        toast.textColor = .white
        toast.font = Style.font(17, .semibold)
        toast.textAlignment = .center
        toast.backgroundColor = UIColor(white: 0, alpha: 0.65)
        toast.layer.cornerRadius = 20
        toast.clipsToBounds = true
        toast.alpha = 0
        view.addSubview(toast)
        for (t, a) in [("Sair", #selector(quit)), ("Menu", #selector(menuButton)), ("Óculos", #selector(toggleMode))] {
            var c = UIButton.Configuration.filled()
            c.title = t
            c.baseBackgroundColor = UIColor(white: 0, alpha: 0.55)
            c.baseForegroundColor = .white
            c.cornerStyle = .capsule
            let b = UIButton(configuration: c)
            b.addTarget(self, action: a, for: .touchUpInside)
            hud.addArrangedSubview(b)
        }
        hud.spacing = 8
        view.addSubview(hud)
        recDot.titleLabel?.font = .monospacedDigitSystemFont(ofSize: 15, weight: .bold)
        recDot.setTitleColor(.white, for: .normal); recDot.backgroundColor = UIColor(red: 0.85, green: 0.12, blue: 0.14, alpha: 0.95)
        recDot.layer.cornerRadius = 15; recDot.isHidden = true
        recDot.addAction(UIAction { _ in Recorder.shared.stop() }, for: .touchUpInside)
        view.addSubview(recDot)
        Recorder.shared.onSay = { [weak self] s, t in self?.hint(s, t) }
        Recorder.shared.onChange = { [weak self] in self?.recChanged() }
        NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.watchHeat() }
        Pad.shared.onShare = { Recorder.shared.toggle() }
        // no óculos: segurar o dedo na tela volta ao modo na mão
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(holdTouch(_:)))
        hold.minimumPressDuration = 1.2
        view.addGestureRecognizer(hold)
        let tapped = UITapGestureRecognizer(target: self, action: #selector(tapScreen(_:)))
        tapped.cancelsTouchesInView = false
        view.addGestureRecognizer(tapped)
        for g in [UIPanGestureRecognizer(target: self, action: #selector(dragTouch(_:)))] {
            g.cancelsTouchesInView = false
            g.maximumNumberOfTouches = 1
            view.addGestureRecognizer(g)
        }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        Energy.shared.begin()
        calls.onChange = { [weak self] in self?.call($0) }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { n in
            if n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue { Sound.shared.resume() }
        }
        tracker.onResult = { [weak self] in self?.hands($0) }
        Pad.shared.onRole = { [weak self] in self?.padButton($0, $1) }
        Pad.shared.onMove = { [weak self] in self?.padMouse($0, $1) }
        Pad.shared.onUnknown = { [weak self] in
            // primeira vez que um controle aparece: ensina os botões
            guard let self, !self.padAsked, !Pad.shared.isTaught, self.resting == nil, !self.world.isSleep else { return }
            self.padAsked = true
            self.showPad()
        }
        Pad.shared.onKind = { [weak self] k in
            guard let self, self.resting == nil, !self.world.isSleep else { return }
            switch k {
            case .pair: self.hint("Joy-Cons prontos! Aponte com a mão e aperte ZR ou ZL", 6)
            case .half: self.hint("Falta unir os Joy-Cons: segure juntos o quadradinho do esquerdo e a casinha do direito por 3 segundos", 9)
            case .other: self.hint("Controle pronto! O gatilho clica e a alavanca move a bolinha", 5)
            case .none: break
            }
        }
        Pad.shared.start(in: view)
        session.delegate = self
        applyMode()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        UIApplication.shared.isIdleTimerDisabled = true
        becomeFirstResponder()
        if demo != nil || !ARWorldTrackingConfiguration.isSupported { startDemo(); return }
        // a trava de viagem começa sempre desligada
        Settings.shared.car = false
        renderer?.saving = Settings.shared.economy
        tracker.few = Settings.shared.saver == 2
        session.run(configuration(), options: [.resetTracking, .removeExistingAnchors])
        say("Mexa o iPhone devagar para ele conhecer o quarto", 5)
    }

    private var car: Bool { Settings.shared.car && AROrientationTrackingConfiguration.isSupported }
    /// No carro e no cinema só o giro vale: a pessoa está sentada, e nem o escuro nem a paisagem atrapalham.
    private var turnOnly: Bool { car || (cinema != nil && AROrientationTrackingConfiguration.isSupported) }
    private func configuration() -> ARConfiguration {
        if turnOnly {
            let o = AROrientationTrackingConfiguration()
            o.worldAlignment = .gravity
            return o
        }
        let c = ARWorldTrackingConfiguration(), eco = Settings.shared.economy
        c.worldAlignment = .gravity
        if wantsPlanes || game is RoomReader || game is PadArena || sketch != nil { c.planeDetection = game is RoomReader || game is PadArena || sketch != nil ? [.horizontal, .vertical] : [.horizontal] } // para achar a altura da cama, a mesa e as paredes
        // cada sensor só liga quando serve para alguma coisa: ligado à toa ele só esquenta
        senses = Senses.now(sensing)
        if senses.people, ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) { c.frameSemantics.insert(.personSegmentationWithDepth) }
        if senses.laser {
            let all = c.frameSemantics.union(.sceneDepth)
            if ARWorldTrackingConfiguration.supportsFrameSemantics(all) { c.frameSemantics = all } else { c.frameSemantics = .sceneDepth }
        }
        // 30 quadros só na mão: no óculos daria tontura
        if eco, !vr {
            let now = c.videoFormat
            let slow = ARWorldTrackingConfiguration.supportedVideoFormats.first {
                $0.framesPerSecond == 30 && $0.imageResolution == now.imageResolution && $0.captureDeviceType == now.captureDeviceType
            }
            if let slow { c.videoFormat = slow }
        }
        return c
    }
    /// Troca o jeito de seguir a cabeça: as janelas voltam para a frente no primeiro quadro.
    private func retrack() {
        guard demo == nil, resting == nil, session.currentFrame != nil else { return }
        lastEye = nil; placed = false; asleepByStill = true; matteAt = -999
        session.run(configuration(), options: [.resetTracking, .removeExistingAnchors])
    }
    /// Reconfigura a câmera sem perder o quarto.
    /// Dentro do óculos fechado o iPhone esquenta: economiza sozinho antes de travar.
    private func watchHeat() {
        let s = ProcessInfo.processInfo.thermalState
        // esquentando: corta primeiro o que não aparece; a imagem só cai no último caso
        Settings.shared.warm = s == .serious || s == .critical
        let hot = s == .critical
        guard hot != Settings.shared.hot else { return }
        Settings.shared.hot = hot
        renderer?.saving = Settings.shared.economy || sleeping
        if hot { hint("O iPhone esquentou demais: baixei a imagem até ele esfriar", 5) }
    }
    private func tuneEnergy() {
        renderer?.saving = Settings.shared.economy || sleeping
        tracker.few = Settings.shared.saver == 2
        guard demo == nil, resting == nil, session.currentFrame != nil else { return }
        session.run(configuration())
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds
        if vr {
            left.frame = CGRect(x: 0, y: 0, width: b.width / 2, height: b.height)
            right.frame = CGRect(x: b.width / 2, y: 0, width: b.width / 2, height: b.height)
        } else {
            left.frame = b
            right.frame = .zero
        }
        hud.frame = CGRect(x: view.safeAreaInsets.left + 12, y: 12, width: 290, height: 38)
        placeDot()
        toast.frame = CGRect(x: b.midX - 230, y: b.height - 62, width: 460, height: 40)
    }

    private func applyMode() {
        right.isHidden = !vr
        left.isUserInteractionEnabled = !vr
        Recorder.shared.vr = vr
        hud.isHidden = vr || Recorder.shared.state == .on
        toast.isHidden = vr
        for (_, m) in mirrors { m.removeFromSuperview() }
        mirrors = [:]
        if vr { panels.forEach(addMirror) }
        view.setNeedsLayout()
    }

    /// Liga ou desliga a trava de viagem.
    @discardableResult private func toggleCar() -> Bool {
        Settings.shared.car.toggle()
        let on = car
        if Settings.shared.car && !on { Settings.shared.car = false; hint("Este iPhone não tem o modo viagem", 4); return false }
        if on {
            if let a = arenaPanel { close(a) }; if let s = score { close(s) }
            if let t = table { close(t) }; if let s = setup { close(s) }
        }
        carLock.reset()
        tracker.few = Settings.shared.saver == 2
        if demo == nil { if on { compass.start() } else { compass.stop() } }
        if cinema == nil { retrack() }
        hint(on ? "Modo viagem ligado. Permita a localização: o GPS avisa quando o carro faz curva. Só para passageiro" : "Modo viagem desligado", on ? 7 : 3)
        return on
    }
    /// Traz tudo para a frente.
    private func recenter() {
        if cinema != nil { world.frame = here; layoutCinema() }
        if world.env != 0, !world.isSleep { world.frame = here }
        var n = 0
        for p in panels where p !== cinema?.panel && p !== keyboard && p !== table && p !== cineBar && p.appID != "recado" { place(p, p.appID == "menu" ? (vr ? 0.62 : 0.86) : 0.92, yaw: p.appID == "menu" ? 0 : [0, 0.9, -0.9, 1.7, -1.7][n % 5], pitch: p.appID == "menu" ? 0 : 0.04); if p.appID != "menu" { n += 1 } }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func say(_ s: String, _ t: Double = 3) {
        toast.text = s
        UIView.animate(withDuration: 0.2) { self.toast.alpha = 1 }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hideToast), object: nil)
        perform(#selector(hideToast), with: nil, afterDelay: t)
    }
    @objc private func hideToast() { UIView.animate(withDuration: 0.4) { self.toast.alpha = 0 } }
    @objc private func quit() {
        session.pause()
        motion.stopDeviceMotionUpdates()
        link?.invalidate()
        Sound.shared.ambience(0)
        if car { compass.stop() }
        panels.forEach { $0.willClose() }
        UIApplication.shared.isIdleTimerDisabled = false
        dismiss(animated: false)
    }
    @objc private func menuButton() { showMenu() }
    @objc private func toggleMode() { vr.toggle(); applyMode(); tuneEnergy() }
    @objc private func holdTouch(_ g: UILongPressGestureRecognizer) { if vr && g.state == .began { toggleMode() } }

    // MARK: janelas

    private func addMirror(_ p: Panel) {
        guard let m = Mirror.make(of: p) else { return }
        mirrors[ObjectIdentifier(p)] = m
        right.windows.addSubview(m)
    }

    private func add(_ p: Panel) {
        panels.append(p)
        left.windows.addSubview(p)
        if vr { addMirror(p) }
        p.onClose = { [weak self, weak p] in if let p { self?.close(p) } }
    }

    private func close(_ p: Panel) {
        if let h = hot, h.isDescendant(of: p) { hot = nil }
        p.willClose()
        p.removeFromSuperview()
        mirrors.removeValue(forKey: ObjectIdentifier(p))?.removeFromSuperview()
        panels.removeAll { $0 === p }
        if p === score { score = nil; game = nil }
        if p === arenaPanel {
            (game as? PadArena)?.leave(); if game is DanceGame { stopDance() }; if game is CreatorGame { Listener.shared.cancel(); Voice.shared.stop() }
            arenaPanel = nil; game = nil; experience = nil; trackBuffer = nil
            wantsPlanes = false
            Music.shared.stop(); PCServer.shared.stop(); OpenUpGame.address = nil
            if let n = nameTag { nameTag = nil; close(n) }
            if let c = panels.first(where: { $0.appID == "codigo" }) { close(c) }
            Sound.shared.ambience(world.env)
        }
        if p === keyboard { keyboard = nil }
        if p === sketch { sketch = nil; if let a = sketchPin { session.remove(anchor: a); sketchPin = nil }; for q in [sketchTools, sketchBar].compactMap({ $0 as Panel? }) { close(q) }; tuneEnergy() }
        if p === sketchTools { sketchTools = nil; if !sketchSwap, let s = sketch { close(s) } }
        if p === sketchBar { sketchBar = nil; if !sketchSwap, let s = sketch { close(s) } }
        if p === cinema?.panel { cinema = nil; if let b = cineBar { close(b) }; if world.isCinema { world.leave() } }
        if p === cineBar { cineBar = nil }
        if p.appID == "whatsapp", let a = panels.first(where: { $0.appID == "whatsajuda" }) { close(a) }
        if let k = keyboard, k.target === p { close(k) }
        if p === table { table = nil; wantsPlanes = false }
        if p === setup { setup = nil }
        if let t = table, t.target === p { close(t) }
    }

    private func front(_ p: Panel) {
        guard panels.last !== p, !(p is SketchPanel) else { return } // o rascunho nunca cobre os botões
        panels.removeAll { $0 === p }
        panels.append(p)
        left.windows.bringSubviewToFront(p)
        if let m = mirrors[ObjectIdentifier(p)] { right.windows.bringSubviewToFront(m) }
    }

    /// Direção do olhar, sem inclinar demais para cima ou para baixo.
    private func gaze(yaw: Float = 0, pitch: Float = 0) -> SIMD3<Float> {
        let f = -camera.columns.2.xyz
        // deitado: as janelas ficam na frente do rosto, no teto
        if abs(f.y) > 0.75 { return simd_normalize((f * cos(yaw) - camera.columns.0.xyz * sin(yaw)) * cos(pitch) + camera.columns.1.xyz * sin(pitch)) }
        let y = atan2(-f.x, -f.z) + yaw
        let p = max(-0.7, min(0.7, asin(max(-1, min(1, f.y))))) + pitch
        return SIMD3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p))
    }
    private var eye: SIMD3<Float> { camera.columns.3.xyz }

    private func place(_ p: Panel, _ d: Float, yaw: Float = 0, pitch: Float = 0) {
        p.pose = .facing(eye, at: eye + gaze(yaw: yaw, pitch: pitch) * d)
    }

    /// Abre espaço: quem estiver na frente vai para um lado livre.
    private func makeRoom() {
        let dir = gaze()
        func angle(_ v: SIMD3<Float>) -> Float { acos(max(-1, min(1, simd_dot(simd_normalize(v), dir)))) }
        for p in panels where p.appID != "menu" && !p.isChromeless && p !== score && p !== cinema?.panel && angle(p.pose.position - eye) < 0.55 {
            let slots: [Float] = [0.9, -0.9, 1.7, -1.7, 2.5, -2.5]
            let free = slots.first { s in
                let v = gaze(yaw: s)
                return !panels.contains { $0 !== p && simd_dot(simd_normalize($0.pose.position - eye), v) > 0.8 }
            } ?? 3.1
            place(p, max(0.6, simd_length(p.pose.position - eye)), yaw: free)
        }
    }

    private func showMenu() {
        if let m = panels.first(where: { $0.appID == "menu" }) { place(m, vr ? 0.62 : 0.86); front(m); return }
        let fake = ["Ana Souza", "Bruno Lima", "Carla Dias", "Diego Alves", "Elisa Rocha", "Fábio Reis", "Gabi Melo", "Hugo Nunes", "Íris Prado", "João Pires", "Lia Costa"].map { Person(name: $0, number: "(00) 90000-0000") }
        let m = HomePanel(open: { [weak self] in self?.open($0) }, go: { [weak self] in self?.travel($0) }, close: { [weak self] in
            if let self, let m = self.panels.first(where: { $0.appID == "menu" }) { self.close(m) }
        }, people: demo == nil ? nil : fake, extras: HomePanel.Extras(quick: { [weak self] in DispatchQueue.main.async { if let self { if let m = self.panels.first(where: { $0.appID == "menu" }) { self.close(m) }; self.showHandMenu(nil) } } },
                                                                     center: { [weak self] in DispatchQueue.main.async { self?.recenter() } }, car: { [weak self] in self?.toggleCar() ?? false }))
        add(m)
        place(m, vr ? 0.62 : 0.86)
    }

    private func open(_ a: AppInfo) {
        if let m = panels.first(where: { $0.appID == "menu" }) { close(m) }
        if a.id == "pingpong" || a.id == "luta" { startGame(a); return }
        makeRoom()
        let p: Panel
        if let old = panels.first(where: { $0.appID == a.id }) { p = old; front(p) } else {
            switch a.id {
            case "fotos": p = PhotosPanel()
            case "rascunhos": p = PhotosPanel(pick: { [weak self] i in DispatchQueue.main.async { self?.startSketch(i) } })
            case "multiverso": p = PlacesPanel { [weak self] in self?.travel($0) }
            case "quarto", "maos", "feras", "russa":
                guard let h = HubPanel.make(a.id, go: { [weak self] in self?.startExperience($0) }) else { return }
                p = h
            case "clima": showOrbs(); return
            case "gravar": p = RecPanel { [weak self] in DispatchQueue.main.async { guard let self else { return }; self.panels.filter { $0.appID == "gravar" }.forEach { self.close($0) }; Recorder.shared.toggle() } }
            case "futebol": p = FootballPanel { [weak self] m in DispatchQueue.main.async { FootballGame.chosen = m; self?.startExperience(38) } }
            case "danca": p = SongsPanel { [weak self] s in DispatchQueue.main.async { DanceGame.chosen = s; self?.startExperience(47) } }
            case "cinema": p = CinemaPanel { [weak self] a in DispatchQueue.main.async { self?.startCinema(a) } }
            case "sono": openedSleep(); p = sleepPanel()
            case "respirar": p = BreathPanel()
            case "relogio": p = ClockPanel()
            case "ajustes": p = SettingsPanel(toggleMode: { [weak self] in self?.toggleMode() }, economyChanged: { [weak self] in self?.tuneEnergy() }, controller: { [weak self] in DispatchQueue.main.async { self?.showPad() } })
            case let s where AppInfo.direct[s] != nil: startExperience(AppInfo.direct[a.id]!); return
            default:
                guard let s = a.url, let u = URL(string: s) else { return }
                let w = WebPanel(app: a, url: u)
                w.onNeedsKeyboard = { [weak self] in self?.showKeyboard($0) }
                w.onExtra = { [weak self] in if $0.appID == "whatsapp" { self?.linkHelp($0) } else { self?.toggleCinema($0) } }
                w.onLoggedOut = { [weak self] in self?.linkHelp($0) }
                p = w
            }
            add(p)
        }
        place(p, 0.86)
    }

    private var here: LocalFrame { let f = gaze(); return LocalFrame(origin: eye, yaw: atan2(-f.x, -f.z)) }

    /// Recado dentro do quarto, que aparece também no óculos.
    private func hint(_ s: String, _ t: Double = 5, pitch: Float = -0.2) {
        if let h = hintPanel { close(h) }
        let h = HintPanel(s)
        hintPanel = h
        add(h)
        place(h, 0.7, pitch: pitch)
        DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self, weak h] in if let h, self?.hintPanel === h { self?.close(h) } }
    }

    private func travel(_ e: Int) {
        for p in panels where ["multiverso", "sono", "menu", "girar"].contains(p.appID) { close(p) }
        marking += 1
        if cinema != nil { leaveCinema() }
        if e == PlacesPanel.sleep { openSleep(); return }
        if e == 0 { stopNight(); world.leave(); Sound.shared.ambience(0); return }
        if e > 10 { goSleep(e); return }
        stopNight()
        world.go(to: e, frame: here)
        if e == 1 {
            Sound.shared.ambience(0)
            hint("Abra a mão na frente da câmera e segure", 7)
        } else if e == 9 || e == 10 {
            weather.set(env: e)
            immersion = 1; houseFloor = -1.35; houseAt = 0; wantsPlanes = true
            tuneEnergy()
            Sound.shared.ambience(e)
            hint("Fique no lugar. Abra a mão para mexer na chuva, nos raios e nas ondas", 5)
        } else {
            Sound.shared.ambience(e)
            hint("Fique no lugar: você não vê os móveis. Para misturar com o quarto, clique na hora e use a barra Imersão", 6)
        }
    }

    // MARK: clima da casa

    /// As bolas de clima flutuam em volta da pessoa.
    private func showOrbs() {
        closeOrbs()
        if let m = panels.first(where: { $0.appID == "menumao" }) { close(m) }
        orbTime = 0
        let list = Climate.all, dir = gaze(), yaw = atan2(-dir.x, -dir.z)
        for (i, c) in list.enumerated() {
            let o = OrbPanel(c) { [weak self] in DispatchQueue.main.async { self?.choose(c.env) } }
            // três na frente, as outras dos lados
            let a = yaw + [0.42, 0, -0.42, 0.86, -0.86, 1.30][i % 6], d: Float = vr ? 0.58 : 0.72
            o.home = eye + SIMD3(-sin(a) * d, -0.05, -cos(a) * d)
            o.float(eye: eye, time: 0, seed: Float(i))
            add(o); orbs.append(o)
        }
        hint("Ponha a mão aberta dentro de uma bola e segure", 6)
    }
    private func closeOrbs() { let o = orbs; orbs = []; o.forEach(close) }
    private func choose(_ e: Int) {
        closeOrbs()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        Sound.shared.play(e == 0 ? "ponto" : "portal")
        travel(e)
    }
    private func climateStep(_ dt: Float) {
        if !orbs.isEmpty {
            orbTime += dt
            var done: OrbPanel?
            let inside = openPalm.flatMap { p in orbs.first { $0.holds(p, eye: eye) } }
            for (i, o) in orbs.enumerated() {
                o.fill = max(0, min(1, o.fill + (o === inside ? dt / 1.3 : -dt * 1.6)))
                if o.fill > 0 { orbTime = 0 }
                if o.fill >= 1 { done = o }
                o.float(eye: eye, time: Float(lastTime.truncatingRemainder(dividingBy: 3600)), seed: Float(i) * 1.7)
            }
            if let d = done { choose(d.climate.env) } else if orbTime > 45 || game != nil { closeOrbs() }
        }
        guard world.env == 9 || world.env == 10 else { return }
        let f = world.frame.localDir(-camera.columns.2.xyz)
        if weather.update(dt, ahead: atan2(f.x, -f.z)) { Sound.shared.play("trovao"); UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 0.7) }
        // chão de verdade, para a varanda nascer nele
        if demo == nil, lastTime - houseAt > 0.8 {
            houseAt = lastTime
            let q = ARRaycastQuery(origin: eye, direction: SIMD3(0, -1, 0), allowing: .existingPlaneInfinite, alignment: .horizontal)
            if let y = session.raycast(q).map({ $0.worldTransform.columns.3.y - world.frame.origin.y }).filter({ $0 < -0.65 && $0 > -2.1 }).min() { houseFloor += (y - houseFloor) * 0.5 }
        }
    }
    /// Menu que nasce em cima da mão aberta.
    private func showHandMenu(_ palm: SIMD3<Float>?) {
        if let m = panels.first(where: { $0.appID == "menumao" }) { close(m) }
        func shut() { if let m = panels.first(where: { $0.appID == "menumao" }) { close(m) } }
        var bars = [HandMenu.Bar(symbol: "speaker.wave.2.fill", name: "Som", value: loud) { [weak self] in self?.loud = $0; Sound.shared.loud($0) },
                    HandMenu.Bar(symbol: "sun.max.fill", name: "Luz", value: brightness) { [weak self] in self?.brightness = $0 }]
        if world.env == 9 || world.env == 10 {
            bars += [HandMenu.Bar(symbol: "cloud.rain.fill", name: "Chuva", value: weather.rain) { [weak self] in self?.weather.rain = $0 },
                     HandMenu.Bar(symbol: "cloud.bolt.fill", name: "Raios", value: weather.storm) { [weak self] in self?.weather.storm = $0 },
                     HandMenu.Bar(symbol: "water.waves", name: "Ondas", value: weather.waves) { [weak self] in self?.weather.waves = $0 }]
        }
        if world.env != 0, !world.isSleep { bars.append(HandMenu.Bar(symbol: "circle.lefthalf.filled", name: "Imersão", value: immersion) { [weak self] in self?.immersion = $0 }) }
        let m = HandMenu(bars: bars, apps: ["youtube", "spotify", "whatsapp", "notas"].map(AppInfo.named), open: { [weak self] a in DispatchQueue.main.async { shut(); self?.open(a) } },
                         all: { [weak self] in DispatchQueue.main.async { shut(); self?.showMenu() } }, climate: { [weak self] in DispatchQueue.main.async { self?.showOrbs() } },
                         home: world.env == 0 ? nil : { [weak self] in DispatchQueue.main.async { shut(); self?.travel(0) } }, close: { DispatchQueue.main.async { shut() } })
        add(m)
        if let p = palm {
            // em cima da mão, sem ficar perto demais do rosto
            let v = p + SIMD3(0, 0.15, 0) - eye, d = max(0.46, min(0.62, simd_length(v)))
            m.pose = .facing(eye, at: eye + simd_normalize(v) * d)
        } else { place(m, 0.62) }
    }

    // MARK: teclado na mesa

    private func startTable(_ w: WebPanel) {
        if car { hint("O teclado na mesa não funciona no modo viagem", 4); return }
        if let k = keyboard { close(k) }
        if let t = table { t.start(for: w); return }
        if let s = setup { close(s) }
        let s = TableSetupPanel { [weak self] in DispatchQueue.main.async { if let self, let s = self.setup { self.close(s); self.wantsPlanes = false; self.showKeyboard(w) } } }
        s.text = "Apoie as mãos abertas na mesa"
        setup = s; setupFor = w; setupSince = nil; setupStart = lastTime
        add(s)
        place(s, 0.62, pitch: 0.10)
        wantsPlanes = true
        tuneEnergy()
    }
    /// Onde a reta do olho até este ponto bate na mesa.
    private func tableHit(_ p: SIMD3<Float>) -> SIMD3<Float>? {
        let d = simd_normalize(p - eye)
        guard d.y < -0.1 else { return nil }
        for t in [ARRaycastQuery.Target.existingPlaneGeometry, .estimatedPlane, .existingPlaneInfinite] {
            for h in session.raycast(ARRaycastQuery(origin: eye, direction: d, allowing: t, alignment: .horizontal)) {
                let q = h.worldTransform.columns.3.xyz, near = simd_length(q - eye), hand = simd_length(p - eye)
                if near < 1.2, abs(near - hand) < 0.16 + hand * 0.12 { return q }
            }
        }
        return nil
    }
    private func watchSetup(_ mine: [HandSample], _ scale: Float) {
        guard let s = setup else { return }
        let palms = mine.compactMap { h in h.isOpen || h.points.count > 17 ? h.palm.flatMap { p in h.depth(handScale: scale).map { h.world(p, depth: $0) } } : nil }
        guard !palms.isEmpty, let now = mine.first?.time, palms.allSatisfy({ $0.y < eye.y - 0.12 }) else { setupSince = nil; s.progress = max(0, s.progress - 0.06); s.text = "Apoie as mãos abertas na mesa"; return }
        // com o iPhone na mão só sobra uma: vale também, segurando um pouco mais
        let still = setupAt.count == palms.count && palms.allSatisfy { p in setupAt.contains { simd_length($0 - p) < 0.045 } }
        if !still || setupSince == nil { setupSince = now; setupAt = palms }
        let k = Float(now - (setupSince ?? now)) / (palms.count == 2 ? 1.3 : 2.4)
        s.text = "Segure assim…"; s.progress = CGFloat(min(1, k))
        guard k >= 1 else { return }
        let hits = palms.compactMap(tableHit)
        var a = palms[0], b = palms[palms.count - 1]
        let found = hits.count == palms.count && abs(hits[0].y - hits[hits.count - 1].y) < 0.05
        if found { a = hits[0]; b = hits[hits.count - 1] } else if now - setupStart < 4 { s.text = "Procurando a mesa… mexa a cabeça devagar"; return }
        // sem achar a mesa, vale a altura das próprias mãos
        let y = min(a.y, b.y) - (found ? 0 : 0.015), w = setupFor
        close(s)
        guard let w else { return }
        let pose = Self.tablePose(a, b, y: y, eye: eye)
        let t = TablePanel(pose: pose)
        table = t
        add(t)
        t.start(for: w)
        wantsPlanes = true
        Sound.shared.play("ponto")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        hint("Levante o dedo e bata na tecla. O quadrado da direita é o mouse", 5)
    }
    static func tablePose(_ a: SIMD3<Float>, _ b: SIMD3<Float>, y: Float, eye: SIMD3<Float>) -> Pose {
        let mid = SIMD3((a.x + b.x) / 2, y, (a.z + b.z) / 2)
        var f = SIMD3(mid.x - eye.x, 0, mid.z - eye.z)
        f = simd_length(f) < 0.03 ? SIMD3(0, 0, -1) : simd_normalize(f)
        let n = SIMD3<Float>(0, 1, 0), r = simd_normalize(simd_cross(f, n))
        // as teclas ficam no meio das mãos; o mouse sobra para a direita
        return Pose(position: mid + f * 0.035 + r * (TableKeys.size.x / 2 - 550) * TableKeys.meters, right: r, up: f, normal: n)
    }
    /// Mãos sobre o teclado da mesa: digita e não mexe nas janelas.
    private func typeOnTable(_ mine: [HandSample], _ scale: Float) -> Bool {
        guard let t = table, !mine.isEmpty else { return false }
        let w = TableKeys.size
        var list: [TypingHands.Hand] = [], over = false, finger: SIMD2<Float>?
        let tips: [HandSample.Joint] = [.thumbTip, .indexTip, .middleTip, .ringTip, .littleTip], bones: [HandSample.Joint] = [.thumbMP, .indexMCP, .middleMCP, .ringMCP, .littleMCP]
        for h in mine {
            let o = h.camera.columns.3.xyz
            func at(_ j: HandSample.Joint) -> SIMD2<Float>? { h.points[j].flatMap { t.spot(eye: o, tip: h.world($0, depth: 1)) } }
            let a = tips.map(at), b = bones.map(at)
            guard let c = b[2] ?? b[1] else { continue }
            let z = h.depth(handScale: scale) ?? 0.5
            // só vale perto da mesa: mão no alto, na frente do teclado, é para as janelas
            let low = h.palm.map { t.pose.distance(to: h.world($0, depth: z)) < 0.14 } ?? false
            guard low, a.contains(where: { p in p.map { $0.x > -90 && $0.x < w.x + 60 && $0.y > -40 && $0.y < w.y + 90 } ?? false }) else { continue }
            over = true
            list.append(TypingHands.Hand(tips: a, knuckles: b, center: c))
            if let p = a[1], p.x > TableKeys.pad.x { finger = p }
        }
        guard over, let now = mine.first?.time else { t.pad(nil, at: 0); return false }
        for k in t.typing.update(list, at: now) where t.tapped(k.at) != nil { Sound.shared.play("toque"); UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        t.pad(finger, at: now)
        return true
    }

    // MARK: sono

    /// Botão de girar, embaixo e na frente: mistura o quarto com o ambiente.
    private func showDial() {
        for p in panels where p.appID == "girar" { close(p) }
        let d = DialPanel(immersion, change: { [weak self] in self?.immersion = $0 }, close: { [weak self] in
            if let self, let p = self.panels.first(where: { $0.appID == "girar" }) { self.close(p) }
        })
        add(d)
        place(d, vr ? 0.6 : 0.75, pitch: vr ? -0.3 : -0.19)
    }

    // MARK: cinema

    private func startCinema(_ a: AppInfo) {
        for p in panels where p.appID == "cinema" { close(p) }
        let p: CineSource
        if a.id == "f-meus" { p = PhotosPanel(films: true) } else {
            guard let s = a.url, let u = URL(string: s) else { return }
            let w = WebPanel(app: a, url: u, wide: true)
            w.onNeedsKeyboard = { [weak self] in self?.showKeyboard($0) }
            w.onExtra = { [weak self] in self?.toggleCinema($0) }
            p = w
            // avisa cedo se o iPhone não liberar filme protegido aqui
            if a.id != "f-youtube" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 7) { [weak self, weak w] in
                    w?.protectedOK { ok in if !ok, self?.cinema?.panel === w { self?.hint("Este iPhone não libera filme protegido dentro do Vision. Se não tocar, use o YouTube ou Meus vídeos", 8) } }
                }
            }
        }
        add(p)
        place(p, 0.86)
        enterCinema(p)
    }
    /// Leva uma janela para a tela do cinema, ou traz de volta.
    private func toggleCinema(_ w: CineSource) { if cinema?.panel === w { leaveCinema() } else { enterCinema(w) } }

    private func enterCinema(_ p: CineSource) {
        if cinema != nil { leaveCinema() }
        // na sala escura fica só o filme
        for q in panels where q !== p && q.appID != "recado" { close(q) }
        stopNight()
        cinema = (p, p.pose, p.metersPerPoint)
        cineByHand = false
        cine.lights = true
        p.setBare(true)
        immersion = 1
        world.go(to: CineState.env, frame: here)
        Sound.shared.ambience(0)
        layoutCinema()
        showCineBar()
        hint("Ponha os dedos na frente do filme e faça a pinça. Abra a palma para chamar os controles", 7, pitch: 0.2)
    }
    private func leaveCinema() {
        guard let c = cinema else { return }
        cinema = nil
        if let b = cineBar { close(b) }
        c.panel.cineFill(false)
        c.panel.setBare(false)
        c.panel.metersPerPoint = c.scale
        place(c.panel, 0.86)
        world.leave()
    }
    /// A janela no lugar exato da tela, vista da poltrona escolhida.
    private func layoutCinema() {
        guard let p = cinema?.panel else { return }
        let f = world.frame, k = min(CineState.screen.x / Float(p.content.bounds.width), CineState.screen.y / Float(p.content.bounds.height))
        p.metersPerPoint = k
        let o = f.world(.zero), r = f.world(SIMD3(1, 0, 0)) - o, n = f.world(SIMD3(0, 0, 1)) - o, u = SIMD3<Float>(0, 1, 0)
        // o miolo da janela, e não a moldura, fica centrado na tela
        let dx = Float(p.content.frame.midX - p.bounds.midX) * k, dy = Float(p.content.frame.midY - p.bounds.midY) * k
        p.pose = Pose(position: f.world(cine.center) - r * dx + u * dy, right: r, up: u, normal: n)
    }
    private func showCineBar() {
        guard let p = cinema?.panel else { return }
        cineUsed = lastTime
        if let b = cineBar { place(b, 0.85, pitch: 0.0); front(b); return }
        let b = CineBar(row: cine.row, seat: cine.seat, canFill: p.canFill, filled: (p as? WebPanel)?.filled ?? false, CineBar.Actions(
            play: { [weak p] in p?.cinePlay() }, back: { [weak p] in p?.cineSeek(-10) }, skip: { [weak p] in p?.cineSeek(10) },
            fill: { [weak self, weak p] in
                guard let w = p as? WebPanel else { return false }
                self?.cineByHand = true
                w.cineFill(!w.filled)
                return w.filled
            },
            center: { [weak self] in DispatchQueue.main.async { self?.recenter() } },
            lights: { [weak self] in self?.cine.lights.toggle(); return self?.cine.lights ?? false },
            seat: { [weak self] r, c in self?.cine.row = r; self?.cine.seat = c; self?.layoutCinema() },
            other: { [weak self] in DispatchQueue.main.async { if let self, let p = self.cinema?.panel { self.leaveCinema(); self.close(p); self.open(AppInfo.named("cinema")) } } },
            menu: { [weak self] in DispatchQueue.main.async { self?.showMenu() } },
            leave: { [weak self] in DispatchQueue.main.async { self?.leaveCinema() } }))
        cineBar = b
        add(b)
        place(b, 0.85, pitch: 0.0)
    }
    private func cinemaStep(_ dt: Float) {
        guard let p = cinema?.panel else { return }
        cine.update(dt)
        // parado, o controle some para não tampar o filme
        if let b = cineBar, demo == nil, !b.picking, lastTime - cineUsed > 9 { DispatchQueue.main.async { [weak self, weak b] in if let b, self?.cineBar === b { self?.close(b) } } }
        guard let w = p as? WebPanel, !cineByHand, lastTime - cineLooked > 2 else { return }
        cineLooked = lastTime
        if !w.filled { w.cineWatch { [weak self, weak w] on in
            guard let self, let w, on, self.cinema?.panel === w, !w.filled, !self.cineByHand else { return }
            w.cineFill(true)
            self.cine.lights = false
        } }
    }

    /// Mão de mentira para as fotos de teste: apontando de longe.
    private func fakeHand() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            let c = SIMD2<Float>(1330, 1010) - (vr ? SIMD2<Float>(260, 0) : .zero), up: [(HandSample.Joint, Float, Float)] = [
                (.wrist, 40, 330), (.thumbCMC, -70, 250), (.thumbMP, -130, 170), (.thumbIP, -150, 90), (.thumbTip, -140, 20),
                (.indexMCP, -70, 30), (.indexPIP, -90, -80), (.indexDIP, -100, -140), (.indexTip, -105, -190),
                (.middleMCP, 0, 15), (.middlePIP, -10, -100), (.middleDIP, -14, -165), (.middleTip, -16, -215),
                (.ringMCP, 65, 35), (.ringPIP, 72, -70), (.ringDIP, 74, -130), (.ringTip, 76, -175),
                (.littleMCP, 122, 75), (.littlePIP, 146, -5), (.littleDIP, 156, -50), (.littleTip, 162, -90)]
            var pts: [HandSample.Joint: SIMD2<Float>] = [:]
            for (j, x, y) in up { pts[j] = c + SIMD2(x, y) }
            self.fake = HandSample(time: 0, camera: self.camera, intrinsics: self.intrinsics, points: pts, right: true)
        }
    }

    private func linkHelp(_ w: WebPanel) {
        if let old = panels.first(where: { $0.appID == "whatsajuda" }) { front(old); return }
        let p = LinkPanel(byNumber: { [weak self, weak w] in
            w?.enterByNumber { ok in if !ok { self?.hint("Espere o WhatsApp carregar o QR code e tente de novo", 4) } }
        }, copyAndOpen: { [weak self, weak w] in
            w?.linkCode { code in
                guard let code else { self?.hint("O código ainda não apareceu. Digite o seu número primeiro", 4); return }
                UIPasteboard.general.string = code
                // segura o Vision acordado um pouco para o WhatsApp confirmar
                var task = UIBackgroundTaskIdentifier.invalid
                task = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(task) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 25) { UIApplication.shared.endBackgroundTask(task) }
                self?.hint("Código \(code.prefix(4))-\(code.suffix(4)) copiado", 60)
                Phone.open("whatsapp://")
            }
        })
        add(p)
        // as duas janelas lado a lado, na frente
        place(w, 0.92, yaw: 0.28)
        place(p, 0.92, yaw: -0.29)
    }

    private func call(_ s: CallWatcher.State) {
        if s == .none {
            callPanel?.state = .none
            let old = callPanel
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self, weak old] in if let old, old.state == .none { self?.close(old) } }
            Sound.shared.resume()
            return
        }
        let p = callPanel ?? CallPanel()
        if callPanel == nil { callPanel = p; add(p); place(p, 0.7, pitch: 0.26) }
        p.state = s
    }

    private func openedSleep() { wantsPlanes = true; tuneEnergy() }
    private func openSleep() { open(AppInfo(id: "sono", name: "Sono", symbol: "bed.double.fill", color: Style.accent)) }
    private func sleepPanel() -> SleepPanel {
        SleepPanel(SleepPanel.Actions(
            go: { [weak self] in self?.travel($0) },
            minutes: { [weak self] in self?.night.minutes ?? 30 },
            nextMinutes: { [weak self] in
                guard let self else { return }
                let o = SleepState.options, i = o.firstIndex(of: self.night.minutes) ?? 0
                self.night.minutes = o[(i + 1) % o.count]
                self.night.extend()
            },
            bed: { [weak self] in self?.bed ?? Bed() },
            change: { [weak self] f in
                guard let self else { return }
                f(&self.bed)
                if self.world.isSleep { self.world.frame = self.bed.frame }
            },
            mark: { [weak self] in
                guard let self else { return }
                for p in self.panels where p.appID == "sono" { self.close(p) }
                self.markBed { [weak self] in
                    guard let self else { return }
                    if self.world.isSleep { self.world.frame = self.bed.frame }
                    self.openSleep()
                }
            }))
    }

    /// Dá tempo de deitar e guarda onde a cama está.
    private func markBed(_ done: @escaping () -> Void) {
        marking += 1
        let turn = marking
        hint("Deite no lugar de dormir e olhe para cima. Marco a sua cama em 8 segundos", 7.5)
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let self, self.marking == turn else { return }
            let q = ARRaycastQuery(origin: self.eye, direction: SIMD3(0, -1, 0), allowing: .existingPlaneGeometry, alignment: .horizontal)
            let below = self.demo == nil ? self.session.raycast(q).map { self.eye.y - $0.worldTransform.columns.3.y }.filter { $0 > 0.12 }.min() : nil
            self.bed.mark(self.camera, below: below)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            done()
        }
    }

    private func goSleep(_ e: Int) {
        if bed.marked && bed.away(eye) < 0.2 { enterNight(e) } else { markBed { [weak self] in self?.enterNight(e) } }
    }
    private func enterNight(_ e: Int) {
        if let s = score { close(s) }
        night.begin()
        world.go(to: e, frame: bed.frame)
        sleeping = true
        tuneEnergy()
        startMotion()
        Sound.shared.ambience(e)
        hint("Boa noite. Apaga sozinho em \(night.minutes) minutos", 5)
    }
    private func stopNight() {
        let was = sleeping
        sleeping = false
        wantsPlanes = false
        if was { tuneEnergy() } else { renderer?.saving = Settings.shared.economy }
        motion.stopDeviceMotionUpdates()
        motionToWorld = nil; goodEye = nil
    }
    /// Toque no ar, fora das janelas: brilho na água, estrela cadente, vaga-lumes acendendo.
    private func sleepTouch() {
        guard world.isSleep, night.time - night.touchedAt > 1.5 else { return }
        night.touchedAt = night.time
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    /// Fim da noite: desliga câmera, imagem e som, e deixa o iPhone bloquear a tela.
    private func rest(keep: Bool = false) {
        guard resting == nil else { return }
        asleepByStill = keep
        if keep {
            session.pause()
            cover("Câmera desligada para poupar bateria\n\nToque na tela para voltar")
            return
        }
        sleeping = false // antes de tudo, para não religar a câmera
        stopNight()
        session.pause()
        Sound.shared.ambience(0)
        for p in panels { close(p) }
        world.jump(crack: nil)
        world.leave()
        cover("")
    }
    private func cover(_ s: String) {
        let v = UILabel(frame: view.bounds)
        v.text = s; v.numberOfLines = 0; v.textAlignment = .center; v.font = Style.font(20)
        v.textColor = UIColor(white: 1, alpha: 0.45)
        v.isUserInteractionEnabled = true
        v.backgroundColor = .black
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(wake)))
        view.addSubview(v)
        resting = v
        UIApplication.shared.isIdleTimerDisabled = false
    }
    @objc private func wake() {
        guard let v = resting else { return }
        v.removeFromSuperview()
        resting = nil
        lastEye = nil
        placed = false
        bed.marked = false
        UIApplication.shared.isIdleTimerDisabled = true
        still.reset()
        if demo == nil { session.run(configuration(), options: [.resetTracking, .removeExistingAnchors]) }
    }

    private func startMotion() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 100
        motion.startDeviceMotionUpdates(using: .xArbitraryZVertical)
    }
    /// No escuro o ARKit se perde: segura o lugar da cabeça e usa o giroscópio para o giro.
    private func steadyInTheDark(_ tracking: ARCamera.TrackingState) {
        guard world.isSleep else { return }
        var q: simd_quatf?
        if let a = motion.deviceMotion?.attitude.quaternion {
            // eixos da câmera (tela deitada) nos eixos do aparelho
            let axes = simd_float3x3(SIMD3(0, -1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 1))
            q = simd_quatf(ix: Float(a.x), iy: Float(a.y), iz: Float(a.z), r: Float(a.w)) * simd_quatf(axes)
        }
        if case .normal = tracking {
            goodEye = eye
            if let q { motionToWorld = simd_quatf(simd_float3x3(camera.columns.0.xyz, camera.columns.1.xyz, camera.columns.2.xyz)) * q.inverse }
            return
        }
        if let q, let m = motionToWorld {
            let r = simd_float3x3((m * q).normalized)
            for i in 0..<3 { camera[i] = SIMD4(r[i], 0) }
        }
        if let g = goodEye { camera.columns.3 = SIMD4(g, 1) }
    }
    private func nightStep(_ dt: Float) {
        guard world.isSleep, world.phase != .leaving else { return }
        let hot = ProcessInfo.processInfo.thermalState
        if hot == .serious || hot == .critical { night.hurry() } // esquentou demais: apaga antes
        let before = night.left
        let over = night.update(dt: dt, light: light, look: bed.look)
        if before > 40, night.left <= 40 { Sound.shared.fade(0, over: 38) }
        if over { rest() }
    }

    // MARK: experiências

    private func startExperience(_ id: Int, restart: Bool = false) {
        guard let e = Experience.all.first(where: { $0.id == id }) else { return }
        if car, id >= 30, id != 37 { hint("Este precisa da sala parada. Desligue o modo viagem na barra de baixo", 5); return }
        if world.isSleep || (id >= 30 && world.env != 0) { stopNight(); world.arrive(0, frame: here); Sound.shared.ambience(0) }
        if let s = score { close(s) }
        if let a = arenaPanel { close(a) }
        panels.filter { $0.appID != "recado" }.forEach(close)
        still.reset()
        gameFrame = here
        var g = Experience.make(id)
        if g is TrackGame { if let f = TrackLine.shared.frame { gameFrame = f } else { TrackLine.shared.frame = gameFrame } }
        if g is SculptGame { if let f = Sculpture.shared.frame { gameFrame = f } else { Sculpture.shared.frame = gameFrame } }
        if var p = g as? PortalGame { p.place = world.env; g = p }
        if var r = g as? RideGame {
            // no óculos, sem escolher nada, começa no modo que não enjoa
            r.forceComfort = vr && UserDefaults.standard.object(forKey: "russa.conforto") == nil
            g = r
            let m = r.track.mesh(kind: r.kind, floor: g.floor), c = Track.cart(kind: r.kind, seat: RideGame.seat)
            if let d = renderer?.device, let b = d.makeBuffer(bytes: m.vertices, length: m.vertices.count * MemoryLayout<MeshVertex>.stride), let k = d.makeBuffer(bytes: c, length: c.count * MemoryLayout<MeshVertex>.stride) {
                trackBuffer = (b, m.starts, k, c.count)
            }
        }
        game = g
        experience = e
        arenaStarted = lastTime; floorAt = 0; wasInside = false
        let shape = Int(g.id)
        if g is SceneArena { renderer?.scene.prepare() } else { renderer?.prepare(shape); if (g as? RideGame)?.kind == 5 { renderer?.scene.prepare() } }
        if g is BandGame { Music.shared.prepare() }
        padPlaying = nil
        if let k = g as? PadArena {
            if demo == nil { session.run(configuration()) } // passa a achar as paredes
            k.wallRay = { [weak self] o, d in self?.roomHit(o, d) }
            (g as? LanternGame)?.tape = demo == nil ? TunePlayer() : nil
            if let d = g as? DanceGame { startDance(d) }
        }
        if g is RoomReader { if g is LavaRunGame { scanner.prepare() }; planesAt = 0; pin = nil }
        if let f = g as? PhotoSpace { startPhoto(f) }
        if let c = g as? CreatorGame { startCreator(c) }
        FootballGame.onWatch = { [weak self] m in DispatchQueue.main.async { self?.watchMatch(m) } }
        FootballGame.onList = { [weak self] in DispatchQueue.main.async { guard let self else { return }; if let a = self.arenaPanel { self.close(a) }; self.open(AppInfo.named("futebol")) } }
        if g is OpenUpGame { startPC() }
        hadSpot = !((g as? Placeable)?.needsSpot ?? false)
        var tools: ArenaPanel.Sculpt?
        if g is SculptGame {
            func change(_ f: @escaping (inout SculptGame) -> Void) { if var s = game as? SculptGame { f(&s); game = s } }
            tools = ArenaPanel.Sculpt(color: { i in change { $0.color = i } }, width: { change { $0.width = ($0.width + 1) % SculptGame.widths.count } },
                                      mirror: { [weak self] in change { $0.mirror.toggle() }; let on = (self?.game as? SculptGame)?.mirror ?? false; self?.hint(on ? "Espelho ligado: desenha dos dois lados" : "Espelho desligado", 2); return on },
                                      undo: { Sculpture.shared.undo() }, clear: { Sculpture.shared.clear() })
        }
        let once = g is LavaRunGame || g is CleanGame || g is PhotoSpace || g is FootballGame || g is OpenUpGame || g is TrackGame || g is CityGame || g is BlockGame || g is BandGame || g is CreatorGame
        let p = (g as? Buttoned).map { b in ArenaPanel(title: e.name, game: b, again: once ? nil : { [weak self] in DispatchQueue.main.async { self?.startExperience(id, restart: true) } }) } ?? ArenaPanel(title: e.name, again: g is SculptGame ? nil : { [weak self] in DispatchQueue.main.async { self?.startExperience(id, restart: true) } }, sculpt: tools)
        arenaPanel = p
        add(p)
        let at: SIMD3<Float> = g is SculptGame ? SIMD3(0, vr ? -0.30 : -0.17, -0.85) : (g is RideGame ? SIMD3(0, vr ? 0.52 : 0.33, -1.55) : SIMD3(0, vr ? 0.62 : 0.41, -1.9))
        p.pose = .facing(eye, at: (g is SculptGame ? here : gameFrame).world(at))
        if g is SceneArena { place(p, g is GhostGame ? 1.5 : 1.0, pitch: g is GhostGame ? 0.24 : (g is BandGame ? 0.16 : 0.12)); if g is GhostGame { p.metersPerPoint *= 0.95 } } else if g is RideGame { p.metersPerPoint *= 0.72 } else if !vr { p.metersPerPoint *= g is SculptGame ? 0.8 : 0.85 }
        if g is PhotoSpace { place(p, 0.95, yaw: 0.52, pitch: 0.0); p.metersPerPoint *= 0.8 } // ao lado, para não tampar a foto
        if g is CreatorGame { place(p, 0.95, yaw: 0.55, pitch: 0.0); p.metersPerPoint *= 0.85 } // ao lado, para a criação nascer na frente
        if g is OpenUpGame { place(p, 1.35, yaw: 0.36, pitch: 0.02); p.metersPerPoint *= 0.95 } // ao lado do objeto
        if !restart, !e.help.isEmpty { hint(e.help, 6) }
        wantsPlanes = true
        tuneEnergy()
        let sound = g is SceneArena ? (g is GhostGame ? 36 : (g is CityGame ? 8 : 0)) : [10: 30, 11: 31, 13: 1, 16: 36, 18: 36, 19: 39][shape] ?? world.env
        Sound.shared.ambience(sound)
    }

    /// Chão e parede de verdade, se o ARKit achar.
    private func measureRoom() {
        guard var g = game as? Arena, demo == nil, lastTime - floorAt > 0.7 else { return }
        floorAt = lastTime
        let down = ARRaycastQuery(origin: eye, direction: SIMD3(0, -1, 0), allowing: .existingPlaneInfinite, alignment: .horizontal)
        let found = session.raycast(down).map { self.gameFrame.origin.y - $0.worldTransform.columns.3.y }.filter { $0 > 0.65 && $0 < 2.1 }.max()
        if let f = found, let r = g as? RoomReader, !r.floorSeen { r.floorSeen = true; g.floor = f; game = g; return } // a primeira medida vale inteira
        if let f = found, abs(f - g.floor) > 0.02 { g.floor += (f - g.floor) * (g.time < 1.5 ? 1 : 0.3); game = g }
    }

    /// Onde uma reta do jogo bate na sala de verdade.
    private func roomHit(_ o: SIMD3<Float>, _ d: SIMD3<Float>) -> (p: P3, n: P3)? {
        guard demo == nil else { return nil }
        let a = gameFrame.world(o), b = simd_normalize(gameFrame.world(o + d) - a)
        for t in [ARRaycastQuery.Target.existingPlaneGeometry, .estimatedPlane] {
            guard let h = session.raycast(ARRaycastQuery(origin: a, direction: b, allowing: t, alignment: .any)).first else { continue }
            let p = h.worldTransform.columns.3.xyz; var n = simd_normalize(h.worldTransform.columns.1.xyz)
            guard simd_length(p - a) < 6 else { continue }
            if simd_dot(n, b) > 0 { n = -n }
            return (gameFrame.local(p), simd_normalize(gameFrame.local(p + n) - gameFrame.local(p)))
        }
        return nil
    }
    // MARK: invente

    /// Liga o microfone, a inteligência do iPhone e a voz no aplicativo de criar.
    private func startCreator(_ c: CreatorGame) {
        guard demo == nil else { return }
        Genius.warm(); if let m = Genius.missing { c.say(m, 9) }
        c.think = { s, old, done in Genius.think(s, old, done) }
        c.speak = { t, loud in Voice.shared.say(t, loud: loud) }
        c.onTalk = { [weak c] on in
            guard let c else { return }
            guard on else { Listener.shared.stop(); return }
            Voice.shared.stop(); c.ear = .on; c.heard = ""
            Listener.shared.start(partial: { [weak c] t in c?.heard = t }, end: { [weak c] t, why in guard let c else { return }; c.ear = .off; if let why { c.say(why, 7) } else { c.hear(t ?? "") } })
        }
    }

    // MARK: dança

    private func startDance(_ d: DanceGame) {
        renderer?.scene.dress(now: demo != nil)
        guard demo == nil else { return }
        d.onPick = { [weak self] in DispatchQueue.main.async { guard let self else { return }; if let a = self.arenaPanel { self.close(a) }; self.open(AppInfo.named("danca")) } }
        switch d.song.kind {
        case .web, .search: d.deck = WebDeck(d.song) { [weak self] u in self?.danceScreen(u) ?? WebPanel(app: AppInfo.named("youtube"), url: u, wide: true) }
        default: d.deck = FileDeck(d.song)
        }
    }
    /// O telão do YouTube, atrás e acima dos dançarinos.
    private func danceScreen(_ u: URL) -> WebPanel {
        var a = AppInfo.named("youtube"); a.id = "danca-tv"
        let w = WebPanel(app: a, url: u, wide: true)
        w.onNeedsKeyboard = { [weak self] in self?.showKeyboard($0) }
        w.setBare(true); add(w)
        let search = (game as? DanceGame)?.song.kind == .search
        // para procurar, a janela vem para perto; depois ela vai para o telão
        w.pose = .facing(eye, at: gameFrame.world(search ? SIMD3(0, 0.02, -1.15) : SIMD3(0, 2.0, -5.6))); w.metersPerPoint = (search ? 0.80 : 1.8) / 1308; danceFar = !search
        return w
    }
    /// Batida ouvida, telão e avisos da dança.
    private func stepDance(_ d: DanceGame) {
        guard demo == nil else { return }
        let deck = d.deck, live = deck?.now != nil
        if d.playing, let w = deck as? WebDeck {
            if live, !danceFar, let p = w.panel { danceFar = true; panels.filter { $0.appID == "teclado" }.forEach(close); p.pose = .facing(eye, at: gameFrame.world(SIMD3(0, 2.0, -5.6))); p.metersPerPoint = 1.8 / 1308 }
            if live != danceLive { danceLive = live; if live { Ear.shared.start(near: d.song.bpm > 0 ? d.song.bpm : nil) } }
            Ear.shared.near = d.clock.locked ? d.clock.bpm : d.song.bpm > 0 ? d.song.bpm : nil
            Ear.shared.onBeat = { [weak d] bpm, at, sure in guard let d, d.playing, let t = d.deck?.now else { return }; d.heard(bpm: bpm, at: t - (CACurrentMediaTime() - at), sure: sure) }
        } else if let f = deck as? FileDeck, let t = f.now { for h in f.due(t) { d.heard(bpm: h.bpm, at: h.at, sure: h.sure) } }
        if !d.playing, danceLive { danceLive = false; Ear.shared.stop() }
    }
    private func stopDance() {
        danceLive = false; Ear.shared.stop(); Ear.shared.onBeat = nil; if let l = danceLogo { close(l); danceLogo = nil }
        panels.filter { $0.appID == "danca-tv" || $0.appID == "teclado" }.forEach(close)
        renderer?.scene.undress()
    }
    private var danceLive = false, danceFar = false, danceLogo: LogoPanel?

    /// Jogando, a janela sobe e sai da frente; parado, ela volta para dar para apertar.
    private func padPanel(_ g: PadArena) {
        guard padPlaying != g.playing, let p = arenaPanel else { return }
        padPlaying = g.playing
        // na dança ela fica do lado, para não tampar ninguém
        if g is DanceGame { p.pose = .facing(eye, at: eye + (gameFrame.world(g.playing ? SIMD3(1.35, -0.10, -1.30) : SIMD3(0.62, -0.28, -0.95)) - gameFrame.origin)); return }
        if g.playing { place(p, 2.1, pitch: vr ? 0.31 : 0.235) } else { place(p, 1.0, pitch: 0.02) }
    }

    /// Malhas do quadro: trilho, carrinho e riscos de luz.
    private func arenaMeshes(_ o: SIMD3<Float>) -> [MeshDraw] {
        guard let g = game as? Arena, let device = renderer?.device else { return [] }
        let r = simd_float3x3(camera.columns.0.xyz, camera.columns.1.xyz, camera.columns.2.xyz).transpose, t = -(r * o)
        let view = simd_float4x4(SIMD4(r[0], 0), SIMD4(r[1], 0), SIMD4(r[2], 0), SIMD4(t, 1))
        let x = gameFrame.world(SIMD3(1, 0, 0)) - gameFrame.origin, z = gameFrame.world(SIMD3(0, 0, 1)) - gameFrame.origin
        let place = simd_float4x4(SIMD4(x, 0), SIMD4(0, 1, 0, 0), SIMD4(z, 0), SIMD4(gameFrame.origin, 1))
        let m = view * place, e = gameFrame.local(o)
        var out: [MeshDraw] = []
        if let ride = g as? RideGame, let b = trackBuffer {
            let n = b.starts.count, first = max(0, min(n - 2, Int((ride.s - 7) / Track.step))), last = max(first, min(n - 2, Int((ride.s + 150) / Track.step)))
            let end = first == 0 ? b.buffer.length / MemoryLayout<MeshVertex>.stride : b.starts[first - 1]
            let a = ride.axes, at = ride.place + a.x * e.x + a.y * e.y + a.z * e.z
            let fogs: [SIMD4<Float>] = [SIMD4(0.80, 0.60, 0.46, 0.0042), SIMD4(0.24, 0.07, 0.04, 0.0065), SIMD4(0.10, 0.20, 0.28, 0.0060), SIMD4(0.02, 0.02, 0.06, 0.006), SIMD4(0.32, 0.12, 0.34, 0.0062), SIMD4(0.05, 0.30, 0.38, 0.030)]
            let land: [Float] = [0, 1, 2, -1, -1, 3]
            out.append(MeshDraw(buffer: b.buffer, range: b.starts[last]..<end, matrix: m * ride.toLocal, eye: at, fog: fogs[ride.kind], land: land[ride.kind], ground: ride.floor))
            out.append(MeshDraw(buffer: b.cart, range: 0..<b.cartCount, matrix: m, eye: e))
        }
        if g is SculptGame {
            let v = Sculpture.shared.vertices, size = MemoryLayout<MeshVertex>.stride
            if sculptBuffer == nil { sculptBuffer = device.makeBuffer(length: (Sculpture.limit + 24) * size) }
            if let b = sculptBuffer, Sculpture.shared.version != sculptVersion {
                // só copia o que é novo
                let from = v.count > sculptCount ? sculptCount : 0
                v.withUnsafeBytes { s in if s.count > from * size, let p = s.baseAddress { memcpy(b.contents() + from * size, p + from * size, s.count - from * size) } }
                sculptCount = v.count; sculptVersion = Sculpture.shared.version
            }
            if let b = sculptBuffer, !v.isEmpty { out.append(MeshDraw(buffer: b, range: 0..<v.count, matrix: m, eye: e)) }
        }
        for t in g.trails {
            let v = MeshVertex.ribbon(t.points, t.width, t.color)
            if !v.isEmpty, let b = device.makeBuffer(bytes: v, length: v.count * MemoryLayout<MeshVertex>.stride) { out.append(MeshDraw(buffer: b, range: 0..<v.count, matrix: m, eye: e)) }
        }
        return out
    }

    // MARK: cenas com objetos

    private func isReady(_ g: Game) -> Bool {
        guard let r = renderer else { return true }
        if g is DanceGame { return r.scene.ready && r.scene.dressed }
        if g is SceneArena { return r.scene.ready }
        return r.has(Int(g.id)) && ((g as? RideGame)?.kind != 5 || r.scene.ready)
    }
    /// A Lua e o fundo do mar aparecem com objetos quando não há outro jogo por cima.
    private func stepWorld(_ dt: Float) {
        guard WorldScene.has(world.env), let r = renderer else { realWorld = nil; return }
        r.scene.prepare()
        if realWorld?.env != world.env { realWorld = WorldScene(env: world.env) }
        realWorld?.update(dt: dt, eye: .zero, hands: [])
    }
    private var sceneNow: Bool { renderer?.scene.ready == true && (game is SceneArena || (game as? RideGame)?.kind == 5 || (realWorld != nil && game == nil)) }
    private func matrix(_ f: LocalFrame) -> simd_float4x4 {
        let x = f.world(SIMD3(1, 0, 0)) - f.origin, z = f.world(SIMD3(0, 0, 1)) - f.origin
        return simd_float4x4(SIMD4(x, 0), SIMD4(0, 1, 0, 0), SIMD4(z, 0), SIMD4(f.origin, 1))
    }
    private func viewMatrix(_ o: SIMD3<Float>) -> simd_float4x4 {
        let r = simd_float3x3(camera.columns.0.xyz, camera.columns.1.xyz, camera.columns.2.xyz).transpose, t = -(r * o)
        return simd_float4x4(SIMD4(r[0], 0), SIMD4(r[1], 0), SIMD4(r[2], 0), SIMD4(t, 1))
    }
    private func sceneFrame() -> SceneFrame? {
        guard sceneNow, let r = renderer else { return nil }
        if let g = game as? SceneArena {
            let e = gameFrame.local(eye)
            var f = r.scene.frame(g, eye: e, place: matrix(gameFrame))
            // a luz dos objetos acompanha a luz do quarto
            if g.look.kind < 1.5, g.look.torch == 0 { f?.brightness = max(0.45, min(1.15, (light ?? 1000) / 1000)) }
            f?.veil = SIMD4(1, 0, simd_length(SIMD2(e.x, e.z)), 0)
            return f
        }
        if let g = game as? RideGame {
            let s = RideSea(ride: g), l = gameFrame.local(eye), a = g.axes
            return r.scene.frame(s, eye: g.place + a.x * l.x + a.y * l.y + a.z * l.z, place: matrix(gameFrame) * g.toLocal)
        }
        guard let w = realWorld else { return nil }
        let e = world.frame.local(eye)
        var f = r.scene.frame(w, eye: e, place: matrix(world.frame))
        f?.veil = SIMD4(world.mix, 1 - immersionNow, simd_length(SIMD2(e.x, e.z)), 0)
        return f
    }
    /// Prende o jogo num ponto do chão: quando o ARKit se corrige, o chão do jogo acompanha.
    private func followFloor(_ f: ARFrame) {
        guard let g = game as? RoomReader, g.floorSeen, demo == nil else { pin = nil; return }
        guard let p = pin else {
            let a = ARAnchor(name: "chao", transform: simd_float4x4(SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(gameFrame.origin, 1)))
            session.add(anchor: a); pin = (a.identifier, gameFrame.origin); return
        }
        guard let a = f.anchors.first(where: { $0.identifier == p.id }) else { return }
        let now = a.transform.columns.3.xyz, d = now - p.at
        if simd_length(d) > 0.002 { gameFrame.origin += d; pin = (p.id, now) }
    }
    /// Faxina: o chão é o que a pessoa olha; aqui só se descobre o que está no caminho.
    private func watchFloor(_ f: ARFrame, _ g: CleanGame) {
        let frame = gameFrame, map = g.map, floor = gameFrame.origin.y - g.floor
        if f.timestamp - gazeAt > 0.1 {
            gazeAt = f.timestamp
            let d = simd_normalize(-camera.columns.2.xyz - camera.columns.1.xyz * 0.12)
            let hit = session.raycast(ARRaycastQuery(origin: eye, direction: d, allowing: .existingPlaneGeometry, alignment: .any)).first?.worldTransform.columns.3.xyz
            g.blocked = hit.map { $0.y > floor + 0.15 } ?? false
        }
        guard f.timestamp - planesAt > 0.5 else { return }
        planesAt = f.timestamp
        for p in f.rawFeaturePoints?.points ?? [] {
            let v = p - eye, h = p.y - floor, l = simd_length(SIMD2(v.x, v.z))
            if h > 0.14, h < 1.5, l > 0.5, l < 2.5 { map.raise(frame.local(p), 0.4) }
        }
        for case let p as ARPlaneAnchor in f.anchors where p.alignment == .horizontal {
            let y = p.transform.columns.3.y; guard y > floor + 0.15, y < eye.y - 0.1 else { continue }
            let e = p.planeExtent, turn = simd_quatf(angle: e.rotationOnYAxis, axis: SIMD3(0, 1, 0)), edge = p.geometry.boundaryVertices
            for i in 0...min(24, Int(e.width / 0.08)) { for j in 0...min(24, Int(e.height / 0.08)) {
                let q = p.center + turn.act(SIMD3<Float>((Float(i) + 0.5) * 0.08 - e.width / 2, 0, (Float(j) + 0.5) * 0.08 - e.height / 2))
                if Self.inside(q, edge) { map.raise(frame.local((p.transform * SIMD4(q, 1)).xyz), 3) }
            } }
        }
    }
    /// Lê a sala para o jogo da lava: profundidade da câmera e superfícies do ARKit.
    private func scanRoom(_ f: ARFrame) {
        guard let g = game as? RoomReader, let height = (game as? Arena)?.floor, g.wantsScan else { return }
        if planesAt == 0 { session.run(configuration()) } // passa a procurar paredes também
        guard g.floorSeen else { return }
        let laser = f.sceneDepth != nil
        if let c = game as? CleanGame { c.sees = laser; if !laser { watchFloor(f, c); return } }
        let frame = gameFrame, map = g.map, floor = gameFrame.origin.y - height
        if !laser, f.timestamp - planesAt > 0.8 {
            planesAt = f.timestamp
            for case let p as ARPlaneAnchor in f.anchors {
                // cada superfície vira pontinhos a cada 10 cm
                let e = p.planeExtent, turn = simd_quatf(angle: e.rotationOnYAxis, axis: SIMD3(0, 1, 0)), y = p.transform.columns.3.y, wallish = p.alignment == .vertical
                if !wallish, y > eye.y - 0.15 { continue }
                if !wallish, abs(y - floor) > 0.06, y < floor { continue }
                let edge = p.geometry.boundaryVertices // copiar isto a cada ponto travava a tela
                for i in 0...min(60, Int(e.width / 0.1)) { for j in 0...min(60, Int(e.height / 0.1)) {
                    let px: Float = (Float(i) + 0.5) * 0.1 - e.width / 2, pz: Float = (Float(j) + 0.5) * 0.1 - e.height / 2, q = p.center + turn.act(SIMD3<Float>(px, 0, pz))
                    guard Self.inside(q, edge) else { continue }
                    map.add(frame.local((p.transform * SIMD4(q, 1)).xyz), eye: frame.local(eye), color: SIMD3(0.55, 0.62, 0.66), weight: 0.35)
                } }
            }
        }
        let at = f.camera.transform.columns.3.xyz // guardar o quadro inteiro deixava a câmera sem memória
        scanner.read(f, floor: floor, local: { frame.local($0) }) { [weak self] list in
            guard let self, let now = self.game as? RoomReader, now === g, now.wantsScan else { return }
            let e = self.gameFrame.local(at)
            for x in list { map.add(x.p, eye: e, color: x.color, weight: x.w) }
        }
    }
    private static func inside(_ p: SIMD3<Float>, _ poly: [SIMD3<Float>]) -> Bool {
        var c = false, j = poly.count - 1
        for i in poly.indices { let a = poly[i], b = poly[j]; if (a.z > p.z) != (b.z > p.z) { let k: Float = (p.z - a.z) / (b.z - a.z), x: Float = a.x + (b.x - a.x) * k; if p.x < x { c.toggle() } }; j = i }
        return c
    }
    /// Liga o site do computador enquanto o Por Dentro está aberto.
    private func startPC() {
        PCSite.load()
        let s = PCServer.shared
        s.handle = { [weak self] p, q, d in PCSite.handle(p, q, d) { self?.game as? OpenUpGame } }
        s.changed = { OpenUpGame.address = PCServer.shared.address }
        s.start(); OpenUpGame.address = s.address
        if let g = game as? OpenUpGame, let f = OpenUpGame.sent.first { g.show(f) }
    }
    // MARK: gravação

    /// A bolinha vermelha fica onde o vídeo não pega: no olho direito, ou na beirada da tela.
    private func placeDot() {
        let b = view.bounds
        recDot.frame = vr ? CGRect(x: b.width * 0.75 - 36, y: 14, width: 72, height: 30) : CGRect(x: b.width - 72, y: b.midY - 15, width: 62, height: 30)
    }
    private func recChanged() {
        let on = Recorder.shared.state == .on
        recDot.isHidden = !on
        recDot.setTitle("● " + Recorder.clock(Recorder.shared.seconds), for: .normal)
        hud.isHidden = vr || on
        placeDot()
        if on { still.reset() }
    }

    // MARK: futebol

    private func watchMatch(_ m: Match) {
        var u = URLComponents(string: "https://www.google.com/search")!
        u.queryItems = [URLQueryItem(name: "q", value: "onde assistir ao vivo \(m.home.name) x \(m.away.name)")]
        open(AppInfo(id: "assistir", name: "Onde assistir", symbol: "tv.fill", color: AppInfo.c(0x1B8A3E), url: u.url?.absoluteString))
    }
    /// O nome anda em cima de quem está com a bola.
    private func showTag() {
        // no estádio, a janela vira o telão lá em cima
        if let g = game as? FootballGame, g.stadium != wasInside { wasInside = g.stadium; if let a = arenaPanel { if wasInside { place(a, 1.5, pitch: 0.34) } else { place(a, 1.1, pitch: 0.16) } } }
        if let d = game as? DanceGame, d.stage == .intro {
            let l = danceLogo ?? LogoPanel(song: d.song); if danceLogo == nil { danceLogo = l; add(l) }
            l.show(d.intro); l.pose = .facing(eye, at: eye - camera.columns.2.xyz * 2.35)  // sempre na frente do olhar
        } else if let l = danceLogo { close(l); danceLogo = nil }
        if let d = game as? DanceGame, let s = d.sign {
            let n = nameTag ?? TagPanel(); if nameTag == nil { nameTag = n; add(n) }
            n.show(s.text); n.metersPerPoint = 0.0021; n.pose = .facing(eye, at: gameFrame.world(s.at)); return
        }
        if let c = game as? CreatorGame, let s = c.sign {
            let n = nameTag ?? TagPanel(); if nameTag == nil { nameTag = n; add(n) }
            let w = gameFrame.world(s.at); n.show(s.text); n.metersPerPoint = 0.00085 * max(0.7, simd_length(w - eye)); n.pose = .facing(eye, at: w); return
        }
        guard let t = (game as? FootballGame)?.tag else { if let n = nameTag { nameTag = nil; close(n) }; return }
        let n = nameTag ?? TagPanel()
        if nameTag == nil { nameTag = n; add(n) }
        n.show(t.name)
        let w = gameFrame.world(t.at), d = simd_length(w - eye)
        n.metersPerPoint = 0.09 / 420 * max(0.6, d / 0.9)
        n.pose = .facing(eye, at: w)
    }

    // MARK: rascunhos

    private func startSketch(_ i: UIImage) {
        panels.filter { $0.appID == "rascunhos" }.forEach { close($0) }
        if let s = sketch { s.setImage(i); pinSketch(); if sketchTools == nil { showSketchTools() }; return }
        let s = SketchPanel(i); sketch = s; add(s); tuneEnergy()
        laySketch(); showSketchTools()
        hint("Olhe para a folha e aperte Achar a folha sozinho. Ou pegue o desenho e encaixe", 6, pitch: 0.28)
    }
    private func showSketchTools() {
        guard let s = sketch else { return }
        let t = SketchTools(s) { [weak self] a in guard let self, let s = self.sketch else { return }
            switch a {
            case .kind(let k): s.setKind(k); self.laySketch(); self.hint(k == .wall ? "Olhe para a parede e aperte Colocar onde estou olhando. Puxe as beiradas para aumentar" : "Olhe para a folha e aperte Achar a folha sozinho", 6, pitch: 0.28)
            case .find: if s.kind == .wall { self.laySketch() } else { self.seekSheet() }
            case .photo: self.open(AppInfo.named("rascunhos"))
            case .lock: self.lockSketch(true)
            case .nudge(let x, let y): let k: Float = s.kind == .wall ? 0.01 : 0.001; s.pose.position += s.pose.right * x * k + s.pose.up * y * k; s.snapped = false; self.pinSketch()
            case .spin(let r): let q = simd_quatf(angle: r * (s.kind == .wall ? 1 : 0.5) * .pi / 180, axis: s.pose.normal); s.pose.right = q.act(s.pose.right); s.pose.up = q.act(s.pose.up); s.snapped = false; self.pinSketch()
            }
        }
        sketchTools = t; add(t); place(t, 0.80, yaw: -0.62, pitch: s.kind == .wall ? 0 : 0.25)
    }
    private func lockSketch(_ on: Bool) {
        guard let s = sketch else { return }
        s.locked = on; pinSketch(); sketchSwap = true
        if on {
            if let t = sketchTools { close(t) }
            let b = SketchBar(s, unlock: { [weak self] in self?.lockSketch(false) }, find: { [weak self] in self?.seekSheet() })
            sketchBar = b; add(b); place(b, 0.80, pitch: s.kind == .wall ? 0.42 : 0.55)
        } else { if let b = sketchBar { close(b) }; showSketchTools() }
        sketchSwap = false; Sound.shared.play("clique")
    }
    /// Põe na mesa ou na parede para onde a pessoa olha.
    private func laySketch() {
        guard let s = sketch else { return }
        let f = -camera.columns.2.xyz, wall = s.kind == .wall
        func hit(_ d: SIMD3<Float>) -> (SIMD3<Float>, SIMD3<Float>)? {
            guard demo == nil else { return nil }
            for t in [ARRaycastQuery.Target.existingPlaneGeometry, .estimatedPlane] { if let h = session.raycast(ARRaycastQuery(origin: eye, direction: d, allowing: t, alignment: wall ? .vertical : .horizontal)).first { let p = h.worldTransform.columns.3.xyz; if simd_length(p - eye) < 6 { return (p, simd_normalize(h.worldTransform.columns.1.xyz)) } } }
            return nil
        }
        var a = SIMD3<Float>(f.x, 0, f.z); if simd_length(a) < 0.3 { let u = camera.columns.1.xyz; a = SIMD3(u.x, 0, u.z) }; a = simd_normalize(a)
        if wall {
            let h = hit(f); var n = h.map { SIMD3<Float>($0.1.x, 0, $0.1.z) } ?? -a; n = simd_length(n) < 0.2 ? -a : simd_normalize(n); if simd_dot(n, f) > 0 { n = -n }
            let up = SIMD3<Float>(0, 1, 0); s.pose = Pose(position: h?.0 ?? eye + a * 1.8, right: simd_normalize(simd_cross(up, n)), up: up, normal: n)
            if h == nil, demo == nil { hint("Não achei a parede. Chegue mais perto, olhe para ela e aperte Colocar onde estou olhando", 5, pitch: 0.28) }
        } else { let p = hit(f)?.0 ?? eye + a * 0.42 - SIMD3(0, 0.40, 0); s.pose = Sheet.Spot(center: p, up: a, size: s.sheet, error: 0).pose }
        s.snapped = false; pinSketch()
    }
    /// Prende num ponto do quarto: quando o iPhone corrige o mapa, o rascunho corrige junto.
    private func pinSketch() {
        guard demo == nil, let s = sketch else { return }
        if let a = sketchPin { session.remove(anchor: a) }
        let p = s.pose, a = ARAnchor(name: "rascunho", transform: simd_float4x4(SIMD4(p.right, 0), SIMD4(p.up, 0), SIMD4(p.normal, 0), SIMD4(p.position, 1))); sketchPin = a; session.add(anchor: a)
    }
    private func seekSheet() { guard sketch != nil else { return }; seekHits = []; seekUntil = lastTime + 7; seekAt = 0; hint("Procurando a folha… deixe os quatro cantos aparecendo", 3, pitch: 0.28) }
    private func followSketch(_ f: ARFrame) {
        guard let s = sketch else { return }
        var busy = false; if case .sketch? = grab { busy = true }
        if !busy, let id = sketchPin?.identifier, let a = f.anchors.first(where: { $0.identifier == id }) { let t = a.transform; s.pose = Pose(position: t.columns.3.xyz, right: t.columns.0.xyz, up: t.columns.1.xyz, normal: t.columns.2.xyz) }
        let seeking = f.timestamp < seekUntil
        if seekUntil > 0, !seeking { seekUntil = 0; hint("Não achei a folha. Tire o que estiver por cima, use uma mesa mais escura, ou encaixe com a mão", 5, pitch: 0.28) }
        guard !busy, !seekBusy, seeking || s.snapped, s.kind != .wall, f.timestamp - seekAt > (seeking ? 0.10 : Settings.shared.warm ? 1.2 : 0.5), case .normal = f.camera.trackingState else { return }
        seekAt = f.timestamp; seekBusy = true
        let b = f.capturedImage, cam = f.camera.transform, K = f.camera.intrinsics, size = f.camera.imageResolution, kind = s.kind
        seekQueue.async { [weak self] in
            let q = Sheet.find(b), o = cam.columns.3.xyz, g = -cam.columns.2.xyz, u = cam.columns.1.xyz; var a = SIMD3<Float>(g.x, 0, g.z); if simd_length(a) < 0.3 { a = SIMD3(u.x, 0, u.z) }; a = simd_normalize(a)
            let l = q.compactMap { p -> Sheet.Spot? in
                let r = p.map { c -> SIMD3<Float> in simd_normalize((cam * SIMD4((Float(c.x * size.width) - K[2][0]) / K[0][0], -(Float(c.y * size.height) - K[2][1]) / K[1][1], -1, 0)).xyz) }
                return Sheet.solve(r, eye: o, away: a, short: kind.short, long: kind.long) }.filter { $0.error < 0.14 }
            DispatchQueue.main.async { self?.sheetSeen(l, o, simd_normalize(g)) }
        }
    }
    private func sheetSeen(_ l: [Sheet.Spot], _ o: SIMD3<Float>, _ g: SIMD3<Float>) {
        seekBusy = false; guard let s = sketch, s.kind != .wall else { return }
        if seekUntil > 0 {
            // a folha mais certinha e mais perto do meio do olhar
            guard let b = l.min(by: { $0.error - simd_dot(simd_normalize($0.center - o), g) < $1.error - simd_dot(simd_normalize($1.center - o), g) }) else { return }
            if let q = seekHits.last, simd_length(q.center - b.center) > 0.02 || simd_dot(q.up, b.up) < 0.995 { seekHits = [] }
            seekHits.append(b); guard seekHits.count >= 4 else { return }
            var m = b; let n = Float(seekHits.count); m.center = seekHits.reduce(SIMD3<Float>(0, 0, 0)) { $0 + $1.center } / n; m.up = simd_normalize(seekHits.reduce(SIMD3<Float>(0, 0, 0)) { $0 + $1.up })
            seekUntil = 0; seekHits = []; s.snap(m); pinSketch(); Sound.shared.play("sino"); UINotificationFeedbackGenerator().notificationOccurred(.success); hint("Encaixado na folha. Agora é só travar e desenhar", 3, pitch: 0.28)
        } else if s.snapped, let b = l.filter({ simd_length($0.center - s.pose.position) < 0.03 && simd_dot($0.up, s.pose.up) > 0.995 && $0.error < 0.07 && $0.size == s.sheet }).min(by: { $0.error < $1.error }) {
            // a folha escorregou um pouco: vai atrás, devagar. Diferença mínima é só tremor
            let d = b.center - s.pose.position; guard simd_length(d) > 0.0025 || simd_dot(b.up, s.pose.up) < 0.99995 else { return }
            var m = b; m.center = s.pose.position + d * 0.35; m.up = simd_normalize(s.pose.up + (b.up - s.pose.up) * 0.35); s.pose = m.pose; pinSketch()
        }
    }
    private func onSketch(_ w: SIMD3<Float>) -> Bool { guard let s = sketch, !s.locked else { return false }; return abs(s.pose.distance(to: w)) < 0.002 }
    /// Colado na imagem da câmera, igual nos dois olhos: só assim ele bate com a folha de verdade.
    private func drawSketch(_ s: SketchPanel, _ e: EyeView, _ i: Int) {
        let r = imageRect(e, i), k = Float(r.width / imageSize.width), l = EyeLens(f: intrinsics[0][0] * k, cx: Float(r.minX) + intrinsics[2][0] * k, cy: Float(r.minY) + intrinsics[2][1] * k)
        for t in s.tiles {
            let v = t.views[i]; if v.superview !== e.windows { e.windows.insertSubview(v, at: 0) }
            let (p, m) = s.spot(t)
            if let x = simd_dot(eye - p.position, p.normal) > 0.01 ? Projection.transform(pose: p, metersPerPoint: m, size: v.bounds.size, camera: camera, eyeOffset: 0, lens: l) : nil { v.layer.transform = x; v.alpha = CGFloat(s.opacity) } else { v.alpha = 0 }
        }
        guard let v = i == 0 ? s : mirrors[ObjectIdentifier(s)] else { return }
        if i == 1, v.bounds.size != s.bounds.size { v.bounds = s.bounds }
        if let x = Projection.transform(pose: s.pose, metersPerPoint: s.metersPerPoint, size: s.bounds.size, camera: camera, eyeOffset: 0, lens: l) { v.layer.transform = x; v.alpha = 1 } else { v.alpha = 0 }
    }

    // MARK: aspirador

    /// Ponto do quarto → parte da imagem (0 a 1).
    private func inImage(_ w: SIMD3<Float>, _ cam: simd_float4x4, _ K: simd_float3x3, _ size: CGSize) -> CGPoint? {
        let q = cam.inverse * SIMD4(w, 1), z = -q.z
        guard z > 0.15 else { return nil }
        return CGPoint(x: CGFloat(K[0][0] * q.x / z + K[2][0]) / size.width, y: CGFloat(K[2][1] - K[1][1] * q.y / z) / size.height)
    }
    private func followTool(_ f: ARFrame) {
        guard let g = game as? CleanGame else { return }
        let floor = gameFrame.origin.y - g.floor, cam = f.camera.transform, K = f.camera.intrinsics, size = f.camera.imageResolution, frame = gameFrame, o = cam.columns.3.xyz
        func ground(_ d: SIMD3<Float>, _ h: Float) -> SIMD3<Float>? { guard d.y < -0.12 else { return nil }; let p = o + d * ((floor + h - o.y) / d.y); return simd_length(p - o) < 4 ? p : nil }
        g.gaze = ground(simd_normalize(-cam.columns.2.xyz - cam.columns.1.xyz * 0.12), 0).map { frame.local($0) }
        guard g.wantsTool, !toolBusy, f.timestamp - toolAt > 0.045, case .normal = f.camera.trackingState else { return }
        func box(_ p: SIMD3<Float>) -> CGRect? {
            let q = (0..<8).compactMap { i -> CGPoint? in let a = Float(i) * .pi / 4; return inImage(p + SIMD3(cos(a), 0.15, sin(a)) * 0.15, cam, K, size) }
            guard q.count == 8 else { return nil }
            let x = q.map(\.x), y = q.map(\.y); return CGRect(x: x.min()!, y: y.min()!, width: x.max()! - x.min()!, height: y.max()! - y.min()!)
        }
        toolBusy = true; toolAt = f.timestamp
        let image = f.capturedImage, finder = g.finder
        if let l = g.lesson {
            guard let b = box(frame.world(l)), b.minX > 0.02, b.minY > 0.02, b.maxX < 0.98, b.maxY < 0.98 else { toolBusy = false; return }
            toolQueue.async { [weak self] in
                var k = finder; let s = ToolFinder.shrink(image), odd = ToolFinder.differs(s, b); if odd > 0.42 { k.learn(s, b) }
                DispatchQueue.main.async { self?.toolBusy = false; guard let now = self?.game as? CleanGame, now === g, now.lesson != nil else { return }; if odd > 0.42 { now.finder = k; now.learned() } else { now.nothing() } }
            }
            return
        }
        let last = g.head.map { frame.world($0) }, guess = last ?? ground(-cam.columns.2.xyz, 0)
        guard let p = guess, let b = box(p) else { toolBusy = false; return }
        let near = last.flatMap { inImage($0, cam, K, size) }.flatMap { CGRect(x: 0, y: 0, width: 1, height: 1).contains($0) && !g.lost ? $0 : nil }
        toolQueue.async { [weak self] in
            let r = finder.find(ToolFinder.shrink(image), size: b.size, near: near)
            var at: SIMD3<Float>?
            if let r {
                let x = (Float(r.at.x * size.width) - K[2][0]) / K[0][0], y = -(Float(r.at.y * size.height) - K[2][1]) / K[1][1], d = simd_normalize((cam * SIMD4(x, y, -1, 0)).xyz)
                at = ground(d, 0.03)
                // colado nos pés é o sapato, não o aspirador
                if let p = at, simd_length(SIMD2(p.x - o.x, p.z - o.z)) < 0.38 { at = nil }
            }
            DispatchQueue.main.async { self?.toolBusy = false; guard let now = self?.game as? CleanGame, now === g else { return }; now.saw(at.map { var q = frame.local($0); q.y = -now.floor; return q }, sure: r?.sure ?? 0) }
        }
    }

    // MARK: foto de outro celular

    private func startPhoto(_ g: PhotoSpace) {
        grabber.prepare()
        g.onShow = { [weak self, weak g] i in self?.grabber.open(i) { i, m in guard let i, let g else { return }; self?.renderer?.scene.setPhoto(i); g.show(i, m) } }
        g.onCode = { [weak self] in DispatchQueue.main.async { guard let self else { return }; if let c = self.panels.first(where: { $0.appID == "codigo" }) { self.close(c) }; let c = CodePanel(address: PCServer.shared.address); self.makeRoom(); self.add(c); self.place(c, 0.8) } }
        let s = PCServer.shared
        s.changed = { PhotoSpace.address = PCServer.shared.address }
        s.handle = { [weak self] p, _, d in
            if p == "/foto" {
                guard let g = self?.game as? PhotoSpace, let i = UIImage(data: d) else { return (409, "text/plain", Data()) }
                if let c = self?.panels.first(where: { $0.appID == "codigo" }) { self?.close(c) }
                g.receive(i); return (200, "text/plain", Data("ok".utf8))
            }
            return p.isEmpty || p == "/" ? (200, "text/html; charset=utf-8", Data(PhotoGrabber.page.utf8)) : (404, "text/plain", Data())
        }
        s.start()
    }
    private func watchPhone(_ f: ARFrame) {
        guard let g = game as? PhotoSpace, g.stage == .look, !g.arrived else { return }
        let cam = f.camera.transform, K = f.camera.intrinsics, size = f.camera.imageResolution, image = f.capturedImage, frame = gameFrame
        if g.grabbing, grabber.quad.count == 4 {
            g.grabbed([])
            grabber.take(image, grabber.quad, colors: { [weak g] c in g?.paint(c) }) { [weak self, weak g] i, m in
                guard let g else { return }
                guard let i, i.size.width > 40, i.size.height > 40 else { g.failed("A foto saiu ruim. Chegue mais perto da tela e tente de novo"); return }
                self?.renderer?.scene.setPhoto(i); g.show(i, m)
            }
            return
        }
        let near = hand?.pinchPoint.map { CGPoint(x: CGFloat($0.x) / size.width, y: CGFloat($0.y) / size.height) }
        grabber.look(image, at: f.timestamp, near: near) { [weak g] q in
            g?.found(q.map { p in
                let x = (Float(p.x * size.width) - K[2][0]) / K[0][0], y = -(Float(p.y * size.height) - K[2][1]) / K[1][1]
                return frame.local((cam * SIMD4(SIMD3(x, y, -1) * 0.45, 1)).xyz)
            })
        }
    }

    /// Procura a mesa ou o chão para onde a pessoa aponta.
    private func findSpot(_ p: Placeable) {
        if hadSpot != !p.needsSpot {
            hadSpot = !p.needsSpot
            if hadSpot, !(p is LavaRunGame), let a = arenaPanel, let s = p.spot { // a janela vai para trás da miniatura
                let f = SIMD3(s.x - gameFrame.local(eye).x, 0, s.z - gameFrame.local(eye).z), d = simd_length(f) > 0.01 ? simd_normalize(f) : SIMD3(0, 0, -1)
                // ao lado da torre de blocos, acima do resto
                let side = p is BlockGame ? SIMD3(-d.z, 0, d.x) * 0.46 : SIMD3<Float>(repeating: 0)
                a.pose = .facing(eye, at: gameFrame.world(s + d * 0.55 + side + SIMD3(0, p is CityGame ? 0.36 : 0.30, 0)))
            }
        }
        guard p.needsSpot, demo == nil, lastTime - aimAt > 0.08 else { return }
        aimAt = lastTime
        let at = cursor ?? (gameHands.first(where: \.pointing).map { gameFrame.world($0.tip) })
        aim(p, at.map { simd_normalize($0 - eye) } ?? -camera.columns.2.xyz, quick: false)
    }
    private func aim(_ p: Placeable, _ d: SIMD3<Float>, quick: Bool) {
        for t in [ARRaycastQuery.Target.existingPlaneGeometry, .estimatedPlane] {
            guard let h = session.raycast(ARRaycastQuery(origin: eye, direction: d, allowing: t, alignment: .horizontal)).first else { continue }
            let w = h.worldTransform.columns.3.xyz
            guard w.y < eye.y - 0.12, simd_length(w - eye) < 3.5 else { continue }
            let s = gameFrame.local(w)
            p.spot = quick ? s : p.spot.map { simd_length($0 - s) > 0.25 ? s : $0 + (s - $0) * 0.4 } ?? s
            return
        }
        if !quick { p.spot = nil }
    }
    /// Toque na tela também escolhe a mesa.
    @objc private func tapScreen(_ g: UITapGestureRecognizer) {
        guard !vr, let p = game as? Placeable, p.needsSpot, !hud.frame.contains(g.location(in: view)) else { return }
        let r = imageRect(left, 0), k = Float(r.width / imageSize.width), c = g.location(in: left)
        let x = (Float(c.x - r.minX) / k - intrinsics[2][0]) / intrinsics[0][0], y = -(Float(c.y - r.minY) / k - intrinsics[2][1]) / intrinsics[1][1]
        let d = simd_normalize((camera * SIMD4(x, y, -1, 0)).xyz)
        guard pick(eye, d) == nil else { return }
        if demo == nil { aim(p, d, quick: true) }
        p.confirm(eye: gameFrame.local(eye))
    }
    /// Quem anda pela casa leva a janela junto.
    private func keepPanel(_ g: Game) {
        guard g is TrackGame || g is CleanGame || g is BlockGame || g is CityGame || g is LavaRunGame, let a = arenaPanel, grab == nil, demo == nil else { return }
        let v = a.pose.position - eye, d = simd_length(v), away = d > 2.2 || simd_dot(v / max(d, 0.01), -camera.columns.2.xyz) < 0.25
        lonely = away ? lonely + 1 : 0
        if lonely > 75 { lonely = 0; place(a, 0.95, pitch: 0.12) }
    }

    private func startGame(_ a: AppInfo) {
        if let s = score { close(s) }
        panels.filter { $0.appID != "recado" }.forEach(close)
        gameFrame = here
        let pong = a.id == "pingpong"
        game = pong ? PongGame() : BoxGame()
        let s = ScorePanel(title: a.name)
        score = s
        add(s)
        s.pose = .facing(eye, at: gameFrame.world(pong ? SIMD3(0, 0.62, -3.0) : SIMD3(0, 0.40, -1.95)))
        if !pong { s.metersPerPoint *= 0.72 }
        hint(pong ? "Deixe espaço livre em volta. Sua mão é a raquete" : "Deixe espaço livre em volta. Soque para a frente e desvie a cabeça quando a luva brilhar", 6)
    }

    /// Um passo de tudo o que se mexe.
    private func step(_ now: Double) {
        let dt = Float(min(0.05, max(0, now - lastTime)))
        lastTime = now
        let was = world.phase
        nightStep(dt)
        immersionNow += (immersion - immersionNow) * min(1, dt * 8)
        if abs(immersion - immersionNow) < 0.002 { immersionNow = immersion }
        // luz da sala: cinema, barra do menu e a mão dentro de uma bola
        let lamp: Float = 0.06 + 0.94 * (cinema == nil ? brightness : 1), orb: Float = 1 - 0.75 * (orbs.map(\.fill).max() ?? 0)
        dim += (lamp * orb - dim) * min(1, dt * 5)
        cinemaStep(dt)
        climateStep(dt)
        padStep(dt)
        world.update(dt: dt, palm: openPalm)
        if was != .cracking && world.phase == .cracking {
            Sound.shared.play("rachando")
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        if was == .cracking && world.phase == .still { Sound.shared.ambience(1); UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
        stepWorld(dt)
        guard var g = game else { return }
        still.reset()
        if g is Arena {
            // só começa quando o desenho estiver pronto
            guard isReady(g) else { arenaPanel?.show(("", "", "Preparando…")); return }
            measureRoom()
            g = game ?? g
            if let p = g as? Placeable { findSpot(p) }
            (g as? CreatorGame)?.forward = gameFrame.localDir(-camera.columns.2.xyz)
            (g as? GhostGame)?.forward = gameFrame.localDir(-camera.columns.2.xyz)
            keepPanel(g)
        }
        if let k = g as? PadArena {
            if demo == nil { k.pad = Pad.shared.state }
            padPanel(k)
            if k.usesStick, simd_length(k.pad.any) > 0.2 { still.reset() }
        }
        g.update(dt: dt, eye: gameFrame.local(eye), hands: gameHands)
        if let k = g as? PadArena { for (s, f) in k.buzz { Pad.shared.buzz(s, f) }; k.buzz = [] }
        for e in g.events {
            if e.hasPrefix("mundo:"), let n = Int(e.dropFirst(6)) {
                world.arrive(n, frame: here)
                immersion = 1; immersionNow = 1
                Sound.shared.ambience(n)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                continue
            }
            if e.hasPrefix("som:") { Sound.shared.ambience(Int(e.dropFirst(4)) ?? 0); continue }
            if e.hasPrefix("musica:") { Music.shared.play(String(e.dropFirst(7))); UIImpactFeedbackGenerator(style: .light).impactOccurred(); continue }
            Sound.shared.play(e)
            if ["desaba", "trovao", "susto"].contains(e) { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
            if e == "quebra" || e == "madeira" { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            if e == "explode" || e == "corte" || e == "toque" { UIImpactFeedbackGenerator(style: e == "explode" ? .heavy : .light).impactOccurred() }
            if e == "bola" || e == "soco" || e == "dor" { UIImpactFeedbackGenerator(style: e == "bola" ? .light : .heavy).impactOccurred() }
        }
        g.events = []
        game = g
        if let d = g as? DanceGame { stepDance(d) }
        showTag()
        score?.show(g.score)
        if g is Arena { arenaPanel?.show(g.score) }
    }

    private func worldData(_ e: EyeView, _ i: Int) -> [SIMD4<Float>] {
        guard world.isActive || game != nil || sceneNow else { return [] }
        let r = eyeRect(e, i), b = e.bounds, (_, off) = lens(e, i), k = Float(r.width / imageSize.width)
        let w = Float(imageSize.width), h = Float(imageSize.height), cam = imageRect(e, i)
        let o = eye + camera.columns.0.xyz * off
        _ = k
        var u = [SIMD4<Float>](repeating: .zero, count: game is Arena ? 64 : 24)
        u[0] = SIMD4(Float(-r.minX / r.width), Float(-r.minY / r.height), Float(b.width / r.width), Float(b.height / r.height))
        u[1] = SIMD4(intrinsics[0][0] / w, intrinsics[1][1] / h, intrinsics[2][0] / w, intrinsics[2][1] / h)
        u[2] = SIMD4(Float((r.minX - cam.minX) / r.width), 0, 0, Float(CACurrentMediaTime() - started))
        for c in 0..<3 { u[3 + c] = SIMD4(camera[c].xyz, 0) }
        u[6] = SIMD4(o, Float(world.wantsHand && world.hole.w == 0 ? 0 : world.env))
        u[7] = world.hole
        u[8] = SIMD4(world.crack, world.mix, game?.id ?? 0, world.isSleep || world.wantsHand ? 0 : 1 - immersionNow)
        u[9] = world.frame.data
        u[10] = gameFrame.data
        if let a = game as? Arena {
            u[24] = SIMD4(a.floor, a.wall, a.time, 0)
            for (n, d) in a.data.enumerated() where n < 39 { u[25 + n] = d }
        } else { for (n, d) in (game?.data ?? []).enumerated() where n < 8 { u[11 + n] = d } }
        if world.env == 9 || world.env == 10 { let d = weather.data(floor: houseFloor); u[19] = d[0]; u[20] = d[1] }
        if world.isCinema { let d = cine.data; u[19] = d[0]; u[20] = d[1] }
        if world.isSleep { for (n, d) in night.data(bed, env: world.env, mix: world.mix).enumerated() { u[19 + n] = d } }
        return u
    }

    private func showKeyboard(_ w: WebPanel) {
        if keyboard?.target === w || setup != nil { return }
        if let t = table { if t.target !== w { t.start(for: w) }; return }
        let k = keyboard ?? KeyboardPanel()
        if keyboard == nil {
            keyboard = k
            add(k)
            k.onDone = { [weak self, weak k] in if let k { self?.close(k) } }
            k.onTable = { [weak self] w in DispatchQueue.main.async { self?.startTable(w) } }
        }
        k.start(for: w)
        front(k)
        // um pouco mais perto e abaixo da janela, inclinado para o rosto
        let v = w.pose.position - eye, d = simd_length(v)
        if abs(v.y) > d * 0.75 {
            k.pose = .facing(eye, at: eye + simd_normalize(v / max(d, 0.01) - Pose.headUp * 0.45) * min(0.62, d * 0.78))
            return
        }
        let y = atan2(-v.x, -v.z), p = asin(max(-1, min(1, v.y / max(d, 0.01)))) - 0.42
        k.pose = .facing(eye, at: eye + SIMD3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p)) * min(0.62, d * 0.78))
    }

    // MARK: quadro a quadro

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        camera = frame.camera.transform
        intrinsics = frame.camera.intrinsics
        imageSize = frame.camera.imageResolution
        light = frame.lightEstimate.map { Float($0.ambientIntensity) }
        steadyInTheDark(frame.camera.trackingState)
        if turnOnly {
            let dt = Float(min(0.4, max(0, frame.timestamp - carTime)))
            camera = CarLock.fix(camera, turned: car ? carLock.update(at: frame.timestamp, dt: dt) : 0)
        }
        carTime = frame.timestamp
        hasMatte = frame.segmentationBuffer != nil && frame.estimatedDepthData != nil
        watchMatte()
        Pose.headUp = camera.columns.1.xyz
        // só com o giro, basta o sensor ter ligado
        var ready = false
        switch frame.camera.trackingState {
        case .normal: ready = true
        case .limited(let why): ready = turnOnly && why != .initializing
        default: break
        }
        if !placed, ready {
            placed = true
            if asleepByStill, !panels.isEmpty || game != nil { gather() } else { showMenu() }
            asleepByStill = false
        }
        if world.isSleep || callPanel != nil || cinema != nil || car || sketch != nil { still.reset() } else if placed, still.update(eye, -camera.columns.2.xyz, time: frame.timestamp) { rest(keep: true); return }
        tracker.gripping = Pad.shared.holding
        // na lâmina cada quadro conta; no resto, 30 leituras por segundo dão na mesma
        tracker.fast = Settings.shared.saver == 0 && !Settings.shared.warm && (game is LanternGame || game is JuiceGame)
        tracker.few = Settings.shared.saver == 2 || Pad.shared.holding // só as duas mãos: sobra tempo para ler mais vezes
        tracker.process(frame.capturedImage, time: frame.timestamp, camera: camera, intrinsics: intrinsics, depth: frame.sceneDepth?.depthMap, sure: frame.sceneDepth?.confidenceMap)
        if frame.timestamp - handSeen > 0.25 { lostHand() }
        scanRoom(frame)
        followTool(frame)
        followSketch(frame)
        watchPhone(frame)
        // quando o ARKit se corrige, tudo dá um pulo junto: leva o mundo com ele
        // andar durante um tranco não é pulo: só vale o que passa da velocidade de uma pessoa
        if let l = lastEye, placed, simd_length(eye - l) > max(0.18, 3.5 * Float(frame.timestamp - lastEyeAt)) { shiftWorld(eye - l) }
        lastEye = eye; lastEyeAt = frame.timestamp
        followFloor(frame)
        step(frame.timestamp)
        guard renderer?.isReady ?? true else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layoutWorld()
        fadeCutouts()
        drawEyes(frame)
        CATransaction.commit()
    }

    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        if world.isSleep || car || world.isCinema { return }
        switch camera.trackingState {
        case .limited(.insufficientFeatures): say("Pouca luz ou parede lisa: aponte para um lugar com mais detalhes")
        case .limited(.excessiveMotion): say("Mais devagar")
        default: break
        }
    }
    func session(_ session: ARSession, didFailWithError error: Error) {
        say((error as? ARError)?.code == .cameraUnauthorized ? "Libere a câmera em Ajustes › Vision" : "Erro no ARKit: \(error.localizedDescription)", 10)
    }

    private func shiftWorld(_ d: SIMD3<Float>) {
        for p in panels where p !== sketch { p.pose.position += d } // o rascunho fica na parede de verdade
        world.frame.origin += d
        bed.frame.origin += d
        // jogo no chão de verdade fica preso no chão, não vai junto
        if !(game is RoomReader) { gameFrame.origin += d }
        Sculpture.shared.frame?.origin += d
        TrackLine.shared.frame?.origin += d
    }

    /// Depois de acordar o iPhone está em outro lugar: traz as janelas para a frente de novo.
    private func gather() {
        world.frame = here
        if game != nil { gameFrame = here }
        if cinema != nil { layoutCinema(); if let b = cineBar { place(b, 0.85, pitch: 0.0) } }
        if sketch != nil { sketchPin = nil; laySketch() }
        for (i, p) in panels.filter({ $0 !== cinema?.panel && $0 !== cineBar && $0 !== sketch }).enumerated() { place(p, 0.86, yaw: [0, 0.9, -0.9, 1.7, -1.7][i % 5]) }
    }

    /// Fora do quarto a mão é desenhada, lisa e escura; no quarto é a sua de verdade.
    private var ghostHand: Bool { Settings.shared.skeleton && (world.isImmersed || (game as? SceneArena)?.look.kind ?? 0 > 1.5) }
    private var sensing: Senses.Why {
        Senses.Why(room: placed && !turnOnly && !sleeping && !world.isImmersed && cinema == nil && (game as? SceneArena)?.look.kind ?? 0 < 1.5,
                   hand: lastTime - matteAt < (game == nil ? 30 : 300), skeleton: Settings.shared.skeleton, saver: Settings.shared.saver, warm: Settings.shared.warm,
                   lidar: Lidar.here, game: (game as? Arena).map { Int($0.id) }, reads: game is RoomReader || game is PadArena)
    }
    /// Liga e desliga os sensores conforme o que está aberto e se há mão na frente.
    private func watchMatte() {
        guard !turnOnly, placed else { return }
        if hand != nil { matteAt = lastTime }
        if Senses.now(sensing) != senses { tuneEnergy() }
    }

    /// Os pedaços das mãos, do jeito que a placa de vídeo lê.
    private func pieceData() -> [SIMD4<Float>] {
        let ghost = ghostHand
        // no quarto, o recorte da Apple é melhor; sem ele, vale o recorte simples, sem contorno
        guard ghost || !hasMatte, cutouts[1].y > 0.01 || cutouts[3].y > 0.01 else { return [] }
        let grow: Float = ghost ? 1 : 1.16
        var out = [SIMD4<Float>(ghost ? 1 : 0, ghost ? 1 : 0, Float(imageSize.width / imageSize.height), 0)]
        for i in 0..<2 {
            let q = pieces[i]
            var box = SIMD4<Float>(9, 9, -9, -9)
            for (s, e) in q {
                let r = max(e.x, e.y) * grow
                box = SIMD4(min(box.x, min(s.x, s.z) - r * 1.2), min(box.y, min(s.y, s.w) - r * 1.2), max(box.z, max(s.x, s.z) + r * 1.2), max(box.w, max(s.y, s.w) + r * 1.2))
            }
            out += [box, SIMD4(Float(q.count), cutouts[i * 2 + 1].y, 0, 0)]
            for (n, (s, r)) in q.enumerated() { out += [s, SIMD4(r.x * grow, r.y * grow, n == q.count - 1 ? 1 : 0, 0)] }
        }
        return out
    }

    /// Onde recortar a mão: dos dedos até o antebraço.
    private func updateCutouts(_ all: [HandSample]) {
        let w = Float(imageSize.width), h = Float(imageSize.height)
        for i in 0..<2 {
            guard i < all.count, let wrist = all[i].points[.wrist], let palm = all[i].palm, let ppm = all[i].pixelsPerMeter, simd_length(palm - wrist) > 1 else {
                cutouts[i * 2 + 1].w = -abs(cutouts[i * 2 + 1].w) // sumiu: apaga aos poucos no mesmo lugar
                continue
            }
            // só alisa se for a mesma mão do quadro anterior
            let old = drawn[i].flatMap { o in o.palm.map { simd_length($0 - palm) < ppm * 0.12 } == true ? o : nil }, s = all[i].steadied(by: old)
            drawn[i] = s
            pieces[i] = s.smooth(width: w, height: h)
            let d = simd_normalize(palm - wrist), a = palm + d * ppm * 0.07, b = wrist - d * ppm * 0.30
            cutouts[i * 2] = SIMD4(a.x / w, a.y / h, b.x / w, b.y / h)
            cutouts[i * 2 + 1] = SIMD4(ppm * 0.125 / h, cutouts[i * 2 + 1].y, w / h, max(0.8, (all[i].depth(handScale: Settings.shared.get("hand") / 100) ?? 0.5) + 0.35))
        }
    }
    /// O recorte aparece e some aos poucos, sem piscar.
    private func fadeCutouts() {
        for i in [1, 3] {
            let goal: Float = cutouts[i].w > 0.5 && hand != nil ? 1 : 0
            cutouts[i].y += (goal - cutouts[i].y) * (goal > cutouts[i].y ? 0.35 : 0.18)
        }
    }

    private func drawEyes(_ frame: ARFrame?) {
        let shot = sceneFrame()
        let id = game is Arena && shot == nil ? Int(game?.id ?? 0) : 0
        func one(_ e: EyeView, _ i: Int) -> CameraRenderer.Eye {
            var v = CameraRenderer.Eye(bg: e.bg, hand: e.hand, camera: imageRect(e, i), cutout: handRect(e, i), world: worldData(e, i))
            v.arena = id
            if let s = shot { v.scene = (s, viewMatrix(eye + camera.columns.0.xyz * lens(e, i).1) * s.place) }
            if id > 0 { v.meshes = arenaMeshes(eye + camera.columns.0.xyz * lens(e, i).1) }
            return v
        }
        renderer?.draw(frame, eyes: vr ? [one(left, 0), one(right, 1)] : [one(left, 0)], hands: cutouts, pieces: pieceData(), outline: Settings.shared.skeleton, dim: dim)
    }

    /// A câmera é uma só: a imagem dela fica plana, na distância "ponto de encontro do 3D".
    private func imageRect(_ e: EyeView, _ i: Int) -> CGRect { flat(e, i, Settings.shared.get("conv") / 100) }
    /// Fora do quarto, a mão aparece na distância certa dela.
    private func handRect(_ e: EyeView, _ i: Int) -> CGRect { world.isImmersed || (game as? SceneArena)?.look.kind ?? 0 > 1.5 ? flat(e, i, handDepth) : imageRect(e, i) }
    private func flat(_ e: EyeView, _ i: Int, _ z: Float) -> CGRect {
        let r = eyeRect(e, i)
        guard vr else { return r }
        let (l, half) = lens(e, i)
        return r.offsetBy(dx: CGFloat(-l.f * half / max(0.2, z)), dy: 0)
    }

    /// Campo de visão de cada olho, com o centro na lente.
    private func eyeRect(_ e: EyeView, _ i: Int) -> CGRect {
        let b = e.bounds
        guard b.width > 0 else { return .zero }
        let s = Settings.shared
        var k = max(b.width / imageSize.width, b.height / imageSize.height)
        var shift: CGFloat = 0
        if vr {
            k *= CGFloat(s.get("zoom") / 100)
            // tela maior que a do iPhone Air: os centros se afastam, então traz de volta para as lentes
            shift = (CGFloat(s.get("lens")) * 6.04 + max(0, b.width / 2 - 228)) * (i == 0 ? 1 : -1) // pontos por mm na tela do iPhone
        }
        let w = imageSize.width * k, h = imageSize.height * k
        return CGRect(x: b.midX - w / 2 + shift, y: b.midY - h / 2, width: w, height: h)
    }

    private func lens(_ e: EyeView, _ i: Int) -> (EyeLens, Float) {
        let r = eyeRect(e, i), k = Float(r.width / imageSize.width)
        let l = EyeLens(f: intrinsics[0][0] * k, cx: Float(r.minX) + intrinsics[2][0] * k, cy: Float(r.minY) + intrinsics[2][1] * k)
        guard vr else { return (l, 0) }
        let half = Settings.shared.get("ipd") / 2000 * (i == 0 ? -1 : 1)
        return (l, half)
    }

    private func layoutWorld() {
        for (i, e) in [left, right].enumerated() where i == 0 || vr {
            guard e.bounds.width > 0 else { continue }
            let (l, off) = lens(e, i)
            for p in panels where p !== sketch {
                guard let v = i == 0 ? p : mirrors[ObjectIdentifier(p)] else { continue }
                if let m = Projection.transform(pose: p.pose, metersPerPoint: p.metersPerPoint, size: p.bounds.size, camera: camera, eyeOffset: off, lens: l) {
                    // a janela nasce crescendo, rapidinho
                    let k = min(1, (CACurrentMediaTime() - p.born) / 0.28), s = 1 - 0.18 * pow(1 - k, 3)
                    v.layer.transform = k < 1 ? CATransform3DConcat(CATransform3DMakeScale(s, s, 1), m) : m
                    v.alpha = k
                } else { v.alpha = 0 }
            }
            if let s = sketch { drawSketch(s, e, i) }
            drawMarks(e, handRect(e, i), i)
        }
    }

    private func drawMarks(_ e: EyeView, _ r: CGRect, _ i: Int) {
        let k = r.width / imageSize.width
        func pt(_ p: SIMD2<Float>) -> CGPoint { CGPoint(x: r.minX + CGFloat(p.x) * k, y: r.minY + CGFloat(p.y) * k) }
        let path = CGMutablePath()
        var ring: CGPath?, dot: CGPath?
        e.ring.strokeColor = UIColor.white.cgColor
        e.dot.fillColor = Style.accent.cgColor
        if let w = rayHit, let c = onSketch(w) ? project(w, imageRect(e, i)) : projectLens(w, e, i) {
            let from = (padOn ? padSpot[padNow] : hand?.pinchPoint) ?? hand?.points[.indexMCP]
            // um risquinho dos dedos até a bolinha
            let down = grab != nil, rad: CGFloat = down ? 7 : 11
            if let from, !padOn || padHand { let a = pt(from), d = CGPoint(x: c.x - a.x, y: c.y - a.y), l = max(1, hypot(d.x, d.y)), e0 = (l - rad - 2) / l
            if l > rad + 10 { path.move(to: CGPoint(x: a.x + d.x * 4 / l, y: a.y + d.y * 4 / l)); path.addLine(to: CGPoint(x: a.x + d.x * e0, y: a.y + d.y * e0)) } }
            ring = CGPath(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: 2 * rad, height: 2 * rad), transform: nil)
            dot = CGPath(ellipseIn: CGRect(x: c.x - (down ? 6 : 3), y: c.y - (down ? 6 : 3), width: down ? 12 : 6, height: down ? 12 : 6), transform: nil)
            e.dot.fillColor = UIColor.white.cgColor
        } else if let w = cursor, let c = project(w, r) {
            let rad: CGFloat = 20 - 13 * CGFloat(progress)
            ring = CGPath(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: 2 * rad, height: 2 * rad), transform: nil)
            dot = CGPath(ellipseIn: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8), transform: nil)
            if push.isPressed || grab != nil { e.ring.strokeColor = Style.accent.cgColor }
        } else if openProgress > 0.05, let h = hand, let p = h.palm {
            let a = CGMutablePath()
            a.addArc(center: pt(p), radius: 34, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * CGFloat(openProgress), clockwise: false)
            ring = a
        }
        e.bones.path = path
        e.ring.path = ring
        e.dot.path = dot
    }

    /// Ponto do quarto → ponto na tela deste olho, na distância certa.
    private func projectLens(_ w: SIMD3<Float>, _ e: EyeView, _ i: Int) -> CGPoint? {
        let (l, off) = lens(e, i), v = w - eye - camera.columns.0.xyz * off
        let x = simd_dot(v, camera.columns.0.xyz), y = simd_dot(v, camera.columns.1.xyz), z = -simd_dot(v, camera.columns.2.xyz)
        guard z > 0.03 else { return nil }
        return CGPoint(x: CGFloat(l.f * x / z + l.cx), y: CGFloat(l.cy - l.f * y / z))
    }
    /// Ponto do quarto → ponto na imagem da câmera.
    private func project(_ w: SIMD3<Float>, _ r: CGRect) -> CGPoint? {
        let v = w - eye
        let c = SIMD3(simd_dot(v, camera.columns.0.xyz), simd_dot(v, camera.columns.1.xyz), -simd_dot(v, camera.columns.2.xyz))
        guard c.z > 0.03 else { return nil }
        let k = r.width / imageSize.width
        return CGPoint(x: r.minX + CGFloat(intrinsics[0][0] * c.x / c.z + intrinsics[2][0]) * k,
                       y: r.minY + CGFloat(intrinsics[2][1] - intrinsics[1][1] * c.y / c.z) * k)
    }

    // MARK: mão

    private func lostHand() {
        if padOn {
            // com o controle, a mão pode sair da câmera sem largar nada
            hand = nil; gameHands = []; openPalm = nil; pinchOn = [false, false]; padOpen = nil
            steady.reset(); openSince = nil; openProgress = 0; progress = 0; cursor = nil
            return
        }
        hand = nil; cursor = nil; hot = nil; grab = nil; progress = 0; locked = nil; pointedAt = -1
        push.reset(); tipFilter.reset(); pinchFilter.reset(); steady.reset(); tap = nil
        openSince = nil; openProgress = 0
        gameHands = []; openPalm = nil; pinchOn = [false, false]
        rayHit = nil; ray.reset()
    }

    private func pick(_ o: SIMD3<Float>, _ d: SIMD3<Float>) -> (Panel, SIMD2<Float>, CGPoint)? {
        for p in panels.reversed() {
            guard let m = p.pose.hit(origin: o, direction: d) else { continue }
            let q = p.point(at: m)
            if p.isChromeless ? (p.button(at: q) != nil || (p.takesDrag && p.bounds.contains(q))) : p.bounds.contains(q) { return (p, m, q) }
        }
        return nil
    }

    private func hands(_ all: [HandSample]) {
        let scale = Settings.shared.get("hand") / 100
        // só entra a mão de quem está usando; as de quem passa ficam de fora de tudo
        let seen = all.compactMap { h -> (hand: HandSample, at: HandOwner.Candidate)? in
            guard let c = h.palm, let z = h.depth(handScale: scale) else { return nil }
            return (h, HandOwner.Candidate(position: h.world(c, depth: z), depth: z, up: h.up))
        }
        let mine = owner.pick(seen.map(\.at), time: all.first?.time ?? handSeen, reach: Settings.shared.get("reach") / 100, limit: game == nil && table == nil && setup == nil && !Pad.shared.two ? 1 : 2).map { seen[$0] }
        updateCutouts(mine.map(\.hand))
        if setup != nil { watchSetup(mine.map(\.hand), scale) }
        if typeOnTable(mine.map(\.hand), scale), let h = mine.first {
            // a mão é do teclado: nada de mira, pinça ou menu
            if grab != nil { endGrab() }
            hand = h.hand; handSeen = h.hand.time
            cursor = nil; hot = nil; tap = nil; progress = 0; locked = nil; openSince = nil; openProgress = 0; openPalm = nil
            push.reset(); steady.reset(); tipFilter.reset(); pinchFilter.reset()
            return
        }
        let held = padHands(mine.map { ($0.hand, $0.at.depth) })
        handle(mine.first?.hand)
        gameHands = game == nil ? [] : mine.enumerated().map { n, m in
            let h = m.hand, z = Pad.shared.two && n < min(2, held.count) ? padSteady[held[n]].update(h, raw: m.at.depth) : n == 0 ? handZ : m.at.depth
            var g = GameHand(position: gameFrame.local(h.palm.map { h.world($0, depth: z) } ?? m.at.position), time: h.time, open: h.isOpen)
            g.tip = gameFrame.local(h.points[.indexTip].map { h.world($0, depth: z) } ?? m.at.position)
            g.pointing = h.isPointing
            // de que lado é a mão: o controle sabe; sem ele, vale o lugar na imagem
            g.side = Pad.shared.two && n < held.count ? held[n] : mine.count > 1 ? ((h.palm?.x ?? 0) < (mine[1 - min(n, 1)].hand.palm?.x ?? 0) ? 0 : 1) : (h.right == false ? 0 : 1)
            if let a = h.points[.wrist], let b = h.knuckleRow ?? h.points[.middleMCP] { var za = z; if let w = h.wristAt, let k = h.knuckleAt { za = z + (w - k); g.deep = true }; let d = gameFrame.local(h.world(b, depth: z)) - gameFrame.local(h.world(a, depth: za)), l = simd_length(d); if l > 0.01 { g.lean = d / l } }
            if g.pointing, game is SceneArena, let t = h.points[.indexTip], pick(eye, simd_normalize(h.world(t, depth: z) - eye)) != nil { g.pointing = false }
            // a pinça só vale para o jogo se não pegou uma janela
            // nas cenas, a pinça segura até abrir bem os dedos
            let hold = game is SceneArena && n < 2 && pinchOn[n]
            defer { if n < 2 { pinchOn[n] = g.pinch != nil } }
            // segurando os Joy-Cons os dedos ficam fechados: ali só o gatilho vale
            let fist = Pad.shared.holding || (game is PadArena && Pad.shared.kind != .none)
            if !fist, let gap = h.pinchGap, gap < (hold ? 0.048 : 0.030), hold || !h.isPointing, let p = h.pinchPoint {
                let w = h.world(p, depth: z)
                var free = pick(eye, simd_normalize(w - eye)) == nil
                if n == 0, let k = grab { if case .nothing = k { free = true } else { free = false } }
                if free || (hold && n > 0) { g.pinch = gameFrame.local(w) }
            }
            // no jogo, o gatilho pega o que está na mão
            if padOn, n < held.count, g.pinch == nil, Pad.shared.two ? Pad.shared.pressing(held[n]) : n == 0 && Pad.shared.pressing {
                // a mão que está mexendo numa janela não pega nada do jogo
                var busy = false
                if let k = grab, padNow == held[n] || !Pad.shared.two { if case .nothing = k {} else { busy = true } }
                if !busy { g.pinch = gameFrame.local(h.world(h.pinchPoint ?? h.palm ?? .zero, depth: z)) }
            }
            return g
        }
    }

    // MARK: controle Bluetooth

    /// Mira de cada mão que segura um controle. Devolve de que lado é cada uma: 0 = esquerda, 1 = direita.
    private func padHands(_ all: [(HandSample, Float)]) -> [Int] {
        guard Pad.shared.kind != .none || padOn else { return all.map { _ in 1 } }
        var side = all.map { _ in 1 }
        if Pad.shared.two {
            if all.count > 1 {
                // com as duas à vista, vale o lugar de cada uma
                let q = all.prefix(2).map { $0.0.palm ?? .zero }
                side[0] = q[0].x < q[1].x ? 0 : 1
                // cruzou os braços: cada controle continua com a mão que já era dele
                if let a = padSpot[0], let b = padSpot[1], lastTime - padRayAt[0] < 0.25, lastTime - padRayAt[1] < 0.25 {
                    let keep = simd_length(q[0] - a) + simd_length(q[1] - b), swap = simd_length(q[0] - b) + simd_length(q[1] - a)
                    if abs(keep - swap) > 40 { side[0] = keep < swap ? 0 : 1 }
                }
                side[1] = 1 - side[0]; padVote = 0
            } else if let s = all.first?.0 {
                // só uma: a câmera às vezes troca direita com esquerda, vale a maioria
                if lastTime - max(padRayAt[0], padRayAt[1]) > 0.6 { padVote = 0 }
                if padVote == 0, let old = [0, 1].filter({ lastTime - padRayAt[$0] < 0.3 }).min(by: { a, b in
                    let p = s.palm ?? .zero
                    return simd_length((padSpot[a] ?? .zero) - p) < simd_length((padSpot[b] ?? .zero) - p)
                }) { padVote = old == 1 ? 6 : -6 }
                padVote = max(-12, min(12, padVote + (s.right.map { $0 ? 1 : -1 } ?? 0)))
                side[0] = padVote == 0 ? padNow : padVote > 0 ? 1 : 0
            }
        }
        for (i, (s, z)) in all.prefix(Pad.shared.two ? 2 : 1).enumerated() {
            guard let k = s.fist ?? s.palm else { continue }
            let n = side[i]
            if s.time - padRayAt[n] > 0.4 { padRays[n].reset(); padSteady[n].reset() }
            padRays[n].update(fingers: s.world(k, depth: z), eye: s.camera.columns.3.xyz, up: s.camera.columns.1.xyz, lift: 0.05, at: s.time)
            padRayAt[n] = s.time; padSpot[n] = k
        }
        return side
    }
    private func padSees(_ n: Int) -> Bool { CACurrentMediaTime() - padRayAt[n] < 0.3 && simd_length(padRays[n].origin - eye) < 0.3 && padRays[n].isReady }

    /// Controle em uso: os gestos da mão descansam até ela se abrir ou passar um minuto.
    private var padOn: Bool { CACurrentMediaTime() - padAt < 60 || (Pad.shared.holding && setup == nil && Pad.shared.onToken == nil) }
    override var canBecomeFirstResponder: Bool { true }
    override func pressesBegan(_ p: Set<UIPress>, with e: UIPressesEvent?) { if !padKeys(p, true) { super.pressesBegan(p, with: e) } }
    override func pressesEnded(_ p: Set<UIPress>, with e: UIPressesEvent?) { if !padKeys(p, false) { super.pressesEnded(p, with: e) } }
    override func pressesCancelled(_ p: Set<UIPress>, with e: UIPressesEvent?) { if !padKeys(p, false) { super.pressesCancelled(p, with: e) } }
    private func padKeys(_ p: Set<UIPress>, _ down: Bool) -> Bool {
        let k = p.compactMap(\.key)
        k.forEach { Pad.shared.key($0.keyCode.rawValue, down, raw: false) }
        return !k.isEmpty
    }
    private func showPad() {
        if let p = panels.first(where: { $0.appID == "controle" }) { close(p) }
        if let m = panels.first(where: { $0.appID == "menu" }) { close(m) }
        let p = PadPanel()
        add(p); place(p, 0.80)
        padAt = -999; rayHit = nil
    }
    /// O controle acordou: a mira aparece, sem clicar às cegas.
    private func padWake() -> Bool {
        let now = CACurrentMediaTime(), was = padOn && (padHand || now - padSeen < 4 || grab != nil)
        if !padOn { if grab != nil { endGrab() }; tap = nil; push.reset(); rayHit = nil }
        padAt = now; padSeen = now; still.reset()
        if !isFirstResponder { becomeFirstResponder() }
        if !was, !padHand { padAim.point(at: gaze(pitch: -0.08)) }
        return was
    }
    private func padButton(_ r: PadRole, _ down: Bool) {
        if resting != nil { if down { wake() }; return }
        if !down {
            guard Pad.shared.side == padNow || !Pad.shared.two else { return }
            if (r == .gatilho || r == .a), !Pad.shared.pressing(Pad.shared.side) { padRelease() }
            if r == .agarrar, !Pad.shared.isPulse, case .move? = grab { endGrab() }
            return
        }
        var ready = padWake()
        // a outra mão apertou: o raio passa para ela, sem clicar sem querer
        let n = Pad.shared.side
        if Pad.shared.two, n != padNow, grab == nil, ![.cima, .baixo, .esquerda, .direita].contains(r) {
            padNow = n
            if padSees(n) { padAim.point(at: padRays[n].direction); if r == .gatilho || r == .a || r == .agarrar { ready = game != nil } }
        }
        let dir = padAim.direction
        switch r {
        case .gatilho, .a:
            guard ready, grab == nil else { return }
            // dirigindo sem mostrar a mão, o gatilho é do carrinho
            if (game as? PadArena)?.usesStick == true, !padHand { return }
            if let (p, _, q) = pick(eye, dir) {
                let b = p.aimedButton(at: q, holding: hot)
                if b != nil || !p.isGrip(q) { tap = (p, q, b, lastTime, dir) }
                hot = b
                drag(eye, dir, reach: 1)
            } else {
                grab = .nothing
                if game == nil { if cinema != nil { showCineBar() } else if panels.isEmpty, !Pad.shared.holding { showMenu() } }
            }
        case .agarrar:
            // controle que só dá toque: um aperto agarra, o outro solta
            if case .move? = grab { endGrab(); return }
            guard ready, grab == nil, let (p, _, _) = pick(eye, dir), !p.isChromeless, p !== cinema?.panel else { return }
            front(p)
            tap = nil; hot = nil; p.gripHot = true
            grab = .move(p, dir: simd_normalize(p.pose.position - eye) - dir, dist: simd_length(p.pose.position - eye), handDist: 1)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .b: padBack()
        case .c:
            if cinema != nil { if let b = cineBar { close(b) } else { showCineBar() } }
            else if let m = panels.first(where: { $0.appID == "menu" }) { close(m) } else { showMenu() }
        case .d: recenter()
        case .cima, .baixo, .esquerda, .direita:
            let s: Float = r == .cima || r == .direita ? 1 : -1, up = r == .cima || r == .baixo
            if Pad.shared.oneAxis, up, !padHand, grab == nil { padHop(r == .cima ? -1 : 1); return }
            if Pad.shared.isPulse, !padHand { padAim.nudge(up ? 0 : s * 0.055, up ? s * 0.055 : 0); return }
            if up {
                if Pad.shared.isPulse, grab == nil, let (p, _, q) = pick(eye, dir) { p.scroll(by: CGFloat(s) * 220, at: q) }
                return
            }
            // com a mão mirando, os lados viram a página
            if padHand, grab == nil, let (p, _, _) = pick(eye, dir) { p.swipe(r == .direita ? -200 : 200) }
        default: break
        }
    }
    /// Alavanca de dois sinais: a bolinha pula para o botão seguinte.
    private func padHop(_ step: Int) {
        guard let p = pick(eye, padAim.direction)?.0 ?? panels.last(where: { $0.appID != "recado" && $0 !== cinema?.panel }) else { return }
        let q = p.pose.hit(origin: eye, direction: padAim.direction).map { p.point(at: $0) } ?? CGPoint(x: p.bounds.midX, y: p.bounds.midY)
        guard let c = p.neighbor(of: q, step) else { return }
        let x = Float(c.x - p.bounds.midX) * p.metersPerPoint, y = -Float(c.y - p.bounds.midY) * p.metersPerPoint
        padAim.point(at: simd_normalize(p.pose.position + p.pose.right * x + p.pose.up * y - eye))
        padSeen = CACurrentMediaTime()
    }
    private func padRelease() {
        guard grab != nil else { return }
        let t = tap
        tap = nil
        if t != nil { grab = .nothing } // foi clique: não é arrastar nem passar página
        endGrab()
        guard let t, panels.contains(where: { $0 === t.panel }) else { return }
        front(t.panel)
        Sound.shared.play("clique")
        if let b = t.button { b.fire() } else { t.panel.click(at: t.at) }
        hot = nil
    }
    private func padBack() {
        if grab != nil { return }
        if sketch?.locked == true { lockSketch(false); return }
        if let k = keyboard { close(k); return }
        if let b = cineBar { close(b); return }
        if let c = cinema {
            if let w = c.panel as? WebPanel, w.filled { cineByHand = true; w.cineFill(false) } else if let w = c.panel as? WebPanel, w.web.canGoBack { w.web.goBack() } else { leaveCinema() }
            return
        }
        let mine = panels.filter { $0.appID != "recado" && $0 !== score && $0 !== arenaPanel && $0 !== table && $0 !== sketch }
        guard let p = pick(eye, padAim.direction).map({ $0.0 }).flatMap({ p in mine.contains { $0 === p } ? p : nil }) ?? mine.last else { showMenu(); return }
        if let w = p as? WebPanel, w.web.canGoBack { w.web.goBack(); return }
        close(p)
        // saiu de um aplicativo: volta para a tela inicial
        if p.appID != "menu", game == nil, world.env == 0, !panels.contains(where: { $0.appID != "recado" }) { showMenu() }
    }
    /// Controle no modo mouse.
    private func padMouse(_ x: Float, _ y: Float) {
        guard resting == nil, Pad.shared.onToken == nil else { return }
        _ = padWake()
        padAim.nudge(x * 0.0016, y * 0.0016)
    }
    private func padStep(_ dt: Float) {
        guard padOn, Pad.shared.onToken == nil, setup == nil, resting == nil else { padHand = false; return }
        let s = Pad.shared.stick, now = CACurrentMediaTime()
        // mão na câmera: ela mira, como o raio dos óculos. Mão abaixada: a alavanca move a bolinha
        // só uma mão levantada: é ela que mira
        if Pad.shared.two, grab == nil, !padSees(padNow), now - padRayAt[padNow] > 0.6, padSees(1 - padNow) { padNow = 1 - padNow }
        padHand = padSees(Pad.shared.two ? padNow : 1)
        if padHand { padAim.point(at: padRays[Pad.shared.two ? padNow : 1].direction); padSeen = now }
        let moving: Bool
        if case .move? = grab { moving = true } else { moving = false }
        if simd_length(s) > 0 {
            padAt = now
            if (game as? PadArena)?.usesStick == true {} else if !padHand { padSeen = now; if !Pad.shared.oneAxis { padAim.push(s, dt: dt) } } else if case .move(let p, let d, let far, let h)? = grab {
                // segurando a janela, a alavanca afasta e aproxima
                grab = .move(p, dir: d, dist: max(0.3, min(4, far * (1 + s.y * dt * 1.2))), handDist: h)
            } else if s.y != 0, let (p, _, q) = pick(eye, padAim.direction) { p.scroll(by: CGFloat(s.y * dt * 1100), at: q) }
        } else { padAim.push(.zero, dt: dt) }
        if !padHand { padAim.keep(near: -camera.columns.2.xyz, within: moving ? 0.5 : 0.42) }
        let dir = padAim.direction
        guard padHand || now - padSeen < 4 || grab != nil else { rayHit = nil; hot = nil; return }
        if let t = tap, acos(min(1, simd_dot(t.from, dir))) > 0.045 { tap = nil; hot = nil }
        if grab != nil { if tap == nil { drag(eye, dir, reach: 1) } } else { hot = pick(eye, dir).flatMap { $0.0.aimedButton(at: $0.2, holding: hot) } }
        // nos jogos de controle o raio só aparece em cima de uma janela
        rayHit = rayEnd(eye, dir) ?? (game is PadArena ? nil : eye + dir * 1.1)
        if let b = cineBar, let (p, _, _) = pick(eye, dir), p === b { cineUsed = lastTime }
    }

    private func handle(_ s: HandSample?) {
        guard let s, let raw = s.depth(handScale: Settings.shared.get("hand") / 100) else { return }
        let z = steady.update(s, raw: raw)
        handZ = z
        hand = s
        handDepth += (z - handDepth) * 0.3
        openPalm = s.isOpen ? s.palm.map { s.world($0, depth: z) } : nil
        if world.wantsHand && openPalm != nil { handSeen = s.time; cursor = nil; openSince = nil; openProgress = 0; return }
        handSeen = s.time
        if padOn {
            // abriu bem a mão: largou o controle, voltam os gestos
            if s.isOpen, grab == nil, !Pad.shared.holding { if padOpen == nil { padOpen = s.time } } else { padOpen = nil }
            if let t = padOpen, s.time - t > 0.6 { padAt = -999; padOpen = nil; rayHit = nil } else {
                cursor = nil; openSince = nil; openProgress = 0; progress = 0
                return
            }
        }
        let o = s.camera.columns.3.xyz
        let gap = s.pinchGap ?? 1
        // raio da mão: só fora dos jogos (neles a mão mexe nas coisas de perto)
        let far = game == nil, facing = s.palmFacing
        rayHit = nil
        if far, let k = s.pinchPoint { ray.update(fingers: s.world(k, depth: z), eye: o, up: s.camera.columns.1.xyz, at: s.time) }
        // desenhando: segurar o lápis parece pinça. Só vale se apontar para um botão
        if sketch?.locked == true, grab == nil, pick(ray.origin, ray.direction) == nil {
            cursor = nil; hot = nil; tap = nil; progress = 0; locked = nil; openSince = nil; openProgress = 0; push.reset(); pinchFilter.reset(); return
        }
        // palma virada para o rosto e pinça: menu, como no botão dos óculos
        if s.isOpen, facing == true { palmSeen = s.time }
        if far, !Pad.shared.holding, grab == nil, facing != false, gap < 0.022, s.time - palmSeen < 0.45, orbs.isEmpty, setup == nil, !world.wantsHand {
            palmSeen = -9; grab = .nothing; tap = nil; hot = nil; cursor = nil; openSince = nil; openProgress = 0
            summon()
            return
        }
        let pinching = grab != nil ? gap < 0.045 : (gap < 0.022 && !s.isPointing && !push.isPressed)

        // pinça: só arrasta
        if pinching, let px = s.pinchPoint {
            openSince = nil; openProgress = 0; progress = 0
            push.reset(); locked = nil
            let w = pinchFilter.filter(s.world(px, depth: z), at: s.time)
            if far, grab == nil { ray.pinched(at: s.time) }
            let from = far ? ray.origin : o, dir = far ? ray.direction : simd_normalize(w - o)
            if grab == nil {
                tap = nil
                if let (p, _, q) = pick(from, dir) {
                    let b = p.aimedButton(at: q, holding: hot)
                    if b != nil || !p.isGrip(q) { tap = (p, q, b, s.time, w) }
                    hot = b
                }
            } else if let t = tap, simd_length(w - t.from) > 0.035 || s.time - t.start > 0.6 { tap = nil; hot = nil }
            drag(from, dir, reach: simd_length(w - o))
            cursor = far ? nil : w
            if far { rayHit = rayEnd(from, dir) }
            return
        }
        if grab != nil {
            endGrab()
            if let t = tap, s.time - t.start <= 0.65, panels.contains(where: { $0 === t.panel }) {
                tap = nil
                front(t.panel)
                Sound.shared.play("clique")
                if let b = t.button { b.fire() } else { t.panel.click(at: t.at) }
                hot = nil
                return
            }
            tap = nil
        }
        pinchFilter.reset(); ray.released()

        // indicador apontado: afundar clica. Ao afundar, o dedo encurta para a câmera e o formato
        // some por um instante; por isso continua valendo por um quarto de segundo
        if s.isPointing { pointedAt = s.time }
        if s.isPointing || push.isPressed || (s.time - pointedAt < 0.40 && !s.isOpen && gap > 0.028), let px = s.points[.indexTip] {
            openSince = nil; openProgress = 0
            let tip = tipFilter.filter(s.world(px, depth: z), at: s.time)
            cursor = tip
            guard let (p, m, q) = pick(o, simd_normalize(tip - o)) else { progress = 0; hot = nil; locked = nil; push.reset(); pushTarget = nil; return }
            if pushTarget != ObjectIdentifier(p) && !push.isPressed { push.reset(); locked = nil; pushTarget = ObjectIdentifier(p) }
            push.depth = Settings.shared.get("push") / 1000
            let d = p.pose.distance(to: tip)
            let r = push.update(t: s.time, pointing: true, distance: d, at: m, side: tip - p.pose.normal * d)
            progress = r.progress
            if let c = r.clickAt {
                Sound.shared.play("clique")
                front(p)
                // vale o botão que estava aceso quando o dedo começou a afundar
                let at = p.point(at: c), b = locked ?? p.aimedButton(at: at, holding: nil)
                locked = nil
                hot = b
                if let b { b.fire() } else { p.click(at: at) }
            } else if !push.isPressed {
                if progress < 0.2 { locked = nil }
                if locked == nil { hot = p.aimedButton(at: q, holding: hot) }
                if progress >= 0.3, locked == nil { locked = hot }
            }
            return
        }
        progress = 0; locked = nil
        push.reset(); tipFilter.reset()
        // de longe: o raio acende o que a pinça vai clicar
        if far, orbs.isEmpty, !(s.isOpen && facing == true), let (p, _, q) = pick(ray.origin, ray.direction) {
            cursor = nil
            rayHit = rayEnd(ray.origin, ray.direction)
            hot = p.aimedButton(at: q, holding: hot)
            if p === cineBar { cineUsed = lastTime }
        } else if gap < 0.055, !s.isOpen, let px = s.pinchPoint, let (p, _, q) = pick(o, simd_normalize(s.world(px, depth: z) - o)) {
            cursor = s.world(px, depth: z)
            hot = p.aimedButton(at: q, holding: hot)
        } else { cursor = nil; hot = nil }

        // mão aberta e parada: menu
        if s.isOpen, !Pad.shared.holding, !(game is Arena), orbs.isEmpty, setup == nil, let c = s.palm {
            // costas da mão apontando para uma janela não é pedido de menu
            if facing == false, rayHit != nil { openSince = nil; openProgress = 0; return }
            if openSince == nil || simd_length(c - openAt) > 0.035 * (s.pixelsPerMeter ?? 1000) { openSince = s.time; openAt = c }
            let t = Float(s.time - (openSince ?? s.time))
            openProgress = openDone ? 0 : min(1, max(0, (t - 0.2) / (game == nil ? (facing == false ? 1.6 : 0.6) : 2)))
            if openProgress >= 1 { openDone = true; openProgress = 0; if let s = score { close(s); showMenu() } else { summon() }; UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
        } else { openSince = nil; openProgress = 0; openDone = false }
    }

    /// Onde a reta encontra a janela mais próxima da pessoa.
    private func rayEnd(_ o: SIMD3<Float>, _ d: SIMD3<Float>) -> SIMD3<Float>? {
        if case .sketch? = grab, let s = sketch, let m = s.pose.hit(origin: o, direction: d) { return s.pose.position + s.pose.right * m.x + s.pose.up * m.y }
        if case .move(let p, _, _, _) = grab { return p.pose.position - p.pose.up * (Float(p.bounds.height) / 2 - 26) * p.metersPerPoint }
        guard let (p, m, _) = pick(o, d) else { return nil }
        return p.pose.position + p.pose.right * m.x + p.pose.up * m.y
    }
    /// Palma e pinça: no cinema chama os controles; fora dele, a tela inicial.
    private func summon() {
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        if cinema != nil { showCineBar() } else { showMenu() }
    }

    private func drag(_ o: SIMD3<Float>, _ dir: SIMD3<Float>, reach hd: Float) {
        switch grab {
        case nil:
            guard let (p, _, q) = pick(o, dir), !p.isChromeless || p.takesDrag else { grab = .nothing; sleepTouch(); return }
            if let s = p as? SketchPanel { grab = SketchGrab(s, o, dir).map { .sketch($0) } ?? .nothing; return }
            front(p)
            if p.isGrip(q) {
                p.gripHot = true
                grab = .move(p, dir: simd_normalize(p.pose.position - o) - dir, dist: simd_length(p.pose.position - o), handDist: hd)
            } else { grab = .scroll(p, at: q, last: q, start: q) }
        case .move(let p, let off, let dist, let h0):
            // esticar o braço afasta, puxar aproxima
            let k = max(0.3, min(4, dist * powf(hd / max(h0, 0.1), 2)))
            p.pose = .facing(eye, at: o + simd_normalize(dir + off) * k)
        case .scroll(let p, let at, let last, let start):
            guard let m = p.pose.hit(origin: o, direction: dir) else { return }
            let q = p.point(at: m)
            p.dragged(from: last, to: q, start: at)
            grab = .scroll(p, at: at, last: q, start: start)
        case .sketch(let g): if let s = sketch { g.move(s, o, dir) }
        case .nothing: break
        }
    }

    private func endGrab() {
        switch grab {
        case .move(let p, _, _, _): p.gripHot = false
        case .sketch: pinSketch()
        case .scroll(let p, _, let last, let start):
            let dx = last.x - start.x
            if abs(dx) > 90, abs(dx) > abs(last.y - start.y) * 1.5 { p.swipe(dx) }
        default: break
        }
        grab = nil
        cursor = nil
    }

    // MARK: toque na tela (modo na mão)

    private var touched: Panel?
    @objc private func dragTouch(_ g: UIPanGestureRecognizer) {
        guard !vr else { return }
        let r = imageRect(left, 0), k = Float(r.width / imageSize.width)
        let c = g.location(in: left)
        func ray(_ c: CGPoint) -> SIMD3<Float> {
            let x = (Float(c.x - r.minX) / k - intrinsics[2][0]) / intrinsics[0][0]
            let y = -(Float(c.y - r.minY) / k - intrinsics[2][1]) / intrinsics[1][1]
            return simd_normalize((camera * SIMD4(x, y, -1, 0)).xyz)
        }
        switch g.state {
        case .began:
            let t = g.translation(in: left)
            let c0 = CGPoint(x: c.x - t.x, y: c.y - t.y)
            if let (p, _, q) = pick(eye, ray(c0)), p.isGrip(q), p.button(at: q) == nil { touched = p; p.gripHot = true; front(p) }
        case .changed:
            guard let p = touched else { return }
            let old = ray(CGPoint(x: c.x - g.translation(in: left).x, y: c.y - g.translation(in: left).y))
            let v = p.pose.position - eye, d = simd_length(v)
            p.pose = .facing(eye, at: eye + simd_normalize(v / d + ray(c) - old) * d)
            g.setTranslation(.zero, in: left)
        default:
            touched?.gripHot = false
            touched = nil
        }
    }

    // MARK: demonstração (simulador, sem câmera)

    private func startDemo() {
        switch demo {
        case "youtube", "teclado": open(AppInfo.named("youtube"))
        case "pessoas": showMenu(); (panels.last as? HomePanel)?.show(.people)
        case "ambientes": showMenu(); (panels.last as? HomePanel)?.show(.places)
        case "apps2": showMenu(); (panels.last as? HomePanel)?.show(.apps, page: 1)
        case "clima": travel(0); showOrbs(); orbs.first?.fill = 0
        case "tempestade": open(AppInfo.named("spotify")); travel(9); world.jump(crack: nil); weather.strike(ahead: 0.1)
        case "mardourado": travel(10); world.jump(crack: nil); showHandMenu(nil)
        case "menumao": travel(9); world.jump(crack: nil); showHandMenu(nil)
        case "mesa":
            open(AppInfo.named("notas"))
            if let w = panels.last as? WebPanel { let t = TablePanel(pose: Self.tablePose(SIMD3(-0.12, -0.32, -0.55), SIMD3(0.12, -0.32, -0.55), y: -0.34, eye: .zero)); table = t; add(t); t.start(for: w) }
        case let d? where d.hasPrefix("exp"):
            let n = d.dropFirst(3).split(separator: "-").compactMap { Int($0) }
            let k = n.first ?? 10
            if k >= 30 || k == 25 { _ = renderer?.scene.buildNow() }
            if k < 30 { _ = renderer?.build(min(19, k)) }
            startExperience(k)
            if let t = n.dropFirst().first { demoArena(Float(t)) }
        case "girar": world.go(to: 2, frame: here); world.jump(crack: nil); immersion = 0.14; immersionNow = 0.14; showDial()
        case "filme": startCinema(AppInfo.films[0]); world.jump(crack: nil); cine.lights = false
        case "lugar": startCinema(AppInfo.films[0]); world.jump(crack: nil); cineBar?.toggleMap()
        case "raio", "maoescura":
            if demo == "maoescura" { travel(2); world.jump(crack: nil) }
            showMenu(); fakeHand()
        case "gravar": open(AppInfo.named("gravar"))
        case let d? where d.hasPrefix("rascunho"):
            // desenho de teste, feito aqui mesmo
            let t = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1200)).image { x in UIColor.white.setFill(); x.fill(CGRect(x: 0, y: 0, width: 900, height: 1200))
                for (n, c) in [UIColor.systemPink, .systemTeal, .systemYellow, .systemPurple].enumerated() { c.setFill(); UIColor.black.setStroke(); let p = UIBezierPath(ovalIn: CGRect(x: 120 + CGFloat(n % 2) * 260, y: 200 + CGFloat(n / 2) * 330, width: 400, height: 460)); p.lineWidth = 16; p.fill(); p.stroke() } }
            camera = simd_float4x4(simd_quatf(angle: d.contains("parede") ? 0 : -0.62, axis: SIMD3(1, 0, 0))); startSketch(t)
            if d.contains("parede") { sketch?.setKind(.wall); laySketch() }; if d.contains("linha") { sketch?.setLook(.lines); lockSketch(true) }
        case "controle": showPad()
        case "joycon": Pad.shared.kind = .pair; showPad()
        case "alavanca": showMenu(); padAt = CACurrentMediaTime() + 60; padSeen = padAt; padAim.point(at: simd_normalize(SIMD3(0.10, 0.06, -0.86)))
        case "whats": open(AppInfo.named("whatsapp")); if let w = panels.last as? WebPanel { linkHelp(w) }
        case "ligando": showMenu(); call(.talking)
        case "rachando": world.go(to: 1, frame: here); world.jump(crack: 0.36, hole: SIMD4(0.10, -0.05, -0.75, 0.042))
        case let d? where d.hasPrefix("sono"):
            // sono, sonocama, sonochuva ou sono<lugar>-<segundos>
            let n = d.dropFirst(4).split(separator: "-").compactMap { Int($0) }
            if let e = n.first {
                bed.mark(camera, below: 0.4)
                night.begin()
                world.go(to: e, frame: bed.frame); world.jump(crack: nil)
                if n.count > 1 { night.jump(Float(n[1])) }
            } else {
                openSleep()
                if d == "sonocama" { (panels.last as? SleepPanel)?.bedPage() }
                if d == "sonochuva" { (panels.last as? SleepPanel)?.rainChoice() }
            }
        case let d? where d.hasPrefix("pasta"): showMenu(); (panels.last as? HomePanel)?.openFolder(Int(d.dropFirst(5)) ?? 0)
        case let d? where d.hasPrefix("mundo"): _ = renderer?.scene.buildNow(); world.go(to: Int(d.dropFirst(5)) ?? 1, frame: here); world.jump(crack: nil)
        case let d? where AppInfo.all.contains { $0.id == d }: open(AppInfo.all.first { $0.id == d }!)
        default: showMenu()
        }
        if demo == "teclado", let w = panels.last as? WebPanel { showKeyboard(w) }
        // cabeça um pouco virada, para conferir a perspectiva
        let a: Float = 0.16
        camera = simd_float4x4(simd_quatf(angle: a, axis: SIMD3(0, 1, 0)) * simd_quatf(angle: demo?.hasPrefix("rascunho") == true && demo?.contains("parede") == false ? -0.62 : demo == "teclado" ? -0.16 : (demo?.hasPrefix("exp36") == true || demo?.hasPrefix("exp39") == true ? -0.62 : (demo?.hasPrefix("exp38-4") == true || demo?.hasPrefix("exp38-9") == true ? -0.42 : (demo == "mesa" ? -0.32 : 0))), axis: SIMD3(1, 0, 0)))
        camera.columns.3 = SIMD4(0.05, 0.02, 0, 1)
        link = CADisplayLink(target: self, selector: #selector(demoTick))
        link?.add(to: .main, forMode: .common)
    }
    /// Adianta a experiência e finge uma mão, para as fotos de teste.
    private func demoArena(_ t: Float) {
        guard var g = game as? Arena else { return }
        if var r = g as? RideGame { r.skip(to: t); game = r; return }
        if g is SceneArena { demoScene(t); return }
        for i in 0..<Int(t * 30) {
            let q = Float(i) / 30, c = Double(q)
            var h = GameHand(position: SIMD3(0.25, -0.12, -0.55), time: c, open: false)
            if g is PortalGame { h.pointing = q > 0.3; h.tip = SIMD3(0.10 + 0.11 * cos(q * 4), 0.02 + 0.11 * sin(q * 4), -0.5) }
            if g is SculptGame { let a = q * 2.2; h.pinch = SIMD3(0.26 * sin(a) * cos(a * 0.35), 0.16 * sin(a * 1.7), -0.75 + 0.18 * cos(a)) }
            if g is FruitGame { h.tip = SIMD3(0.35 * sin(q * 6), 0.1 * cos(q * 9), -0.5) }
            if g is InvadeGame { h.pointing = true; h.tip = SIMD3(0.12 * sin(q), 0, -0.5) }
            g.update(dt: 1 / 30, eye: .zero, hands: g is LavaGame || g is ZeroGame ? [] : [h])
        }
        game = g
    }
    private func demoScene(_ t: Float) {
        let at = SIMD3<Float>(0, -0.42, -0.72)
        (game as? CityGame)?.demo(at); (game as? RocketGame)?.demo(at); (game as? BlockGame)?.demo(at)
        if let c = game as? CityGame, t > 20 { c.toggleRain(); c.meteor() }
        if let r = game as? RocketGame, t > 8 { r.auto(); r.launch() }
        if let b = game as? BlockGame { if t > 8 { b.spiral() } else { b.tower() } }
        if let g = game as? FootballGame { g.demo(SIMD3(0, -0.42, -0.95), inside: t > 20) }
        if let g = game as? CleanGame { g.demo(t); return }
        if let g = game as? PhotoSpace {
            if let u = Bundle.main.url(forResource: "Clima9", withExtension: "jpg"), let d = try? Data(contentsOf: u), let i = UIImage(data: d) { renderer?.scene.setPhoto(i); g.demo(i, depth: DepthScanner.load().flatMap { m in i.cgImage.flatMap { PhotoGrabber.buffer($0) }.flatMap { DepthScanner.infer(m, $0) } }, stage: Int(t)) }
            return
        }
        if let g = game as? LavaRunGame { g.demo(t); if t < 4 { return } }
        if let g = game as? OpenUpGame { g.demo(Int(t) % 5, open: t >= 5 ? 1 : 0) }
        if let g = game as? GhostGame { g.add(at: -0.1, kind: 0) }
        if game is TrackGame { let l = TrackLine.shared; l.clear(); for i in 0...330 { let a = Float(i) / 330 * 6.2; let p = SIMD3<Float>(0.45 * cos(a), -0.30 + 0.14 * sin(a * 2), -1.0 + 0.30 * sin(a)); if i == 0 { l.begin(at: p) } else { l.extend(to: p) } }; l.finish(); (game as? TrackGame)?.start() }
        if let c = game as? CreatorGame {
            let l = [["um relógio que derrete", "um gato com asas", "um hambúrguer com olhos e bigode"], ["um dragão vermelho pegando fogo", "um monstro peludo roxo com chifres e um olho só", "um polvo de ouro com cartola"]]
            c.demo(l[Int(t) % 2]); for _ in 0..<150 { c.update(dt: 1 / 60, eye: .zero, hands: []); c.events = [] }; showTag(); return
        }
        if let k = game as? PadArena, var g = game {
            func two(_ q: Float) -> [GameHand] { (0..<2).map { s in var h = GameHand(position: SIMD3((s == 0 ? -0.17 : 0.17) + 0.05 * sin(q * 9), -0.16 + 0.05 * cos(q * 7), -0.45), time: Double(q), open: false); h.side = s; h.lean = simd_normalize(SIMD3(s == 0 ? -0.2 : 0.2, 1, 0)); return h } }
            if let d = g as? DanceGame { if t >= 1000 { d.open(at: t - 1000); game = d; showTag(); return }; let k = Int(t) / 100; for _ in 0..<k { d.buttons.last?.act() }; d.skip(to: t.truncatingRemainder(dividingBy: 100)); d.update(dt: 1 / 60, eye: .zero, hands: two(9)); d.events = []; gameHands = two(99); return }
            if t > 3 { (g as? LanternGame)?.start(); (g as? LanternGame)?.skip(to: Double(t)) }
            if t > 9 { (g as? RemoteGame)?.change() }
            if g is PaintGame || g is BowGame { k.pad.fire = [g is PaintGame, true] }
            if g is RemoteGame { k.pad.stick[1] = SIMD2(0.35, 0.8) }
            for i in 0..<Int(min(t, 6) * 60) { g.update(dt: 1 / 60, eye: .zero, hands: two(Float(i / 2) / 30)); g.events = [] }
            k.pad.stick[1] = .zero; gameHands = two(99); game = g; return
        }
        guard var g = game else { return }
        for i in 0..<Int(t * 60) {
            var h = GameHand(position: SIMD3(0.3, 0.2, -0.5), time: Double(i) / 60, open: false); h.tip = SIMD3(0.28, 0.2, -0.55)
            g.update(dt: 1 / 60, eye: .zero, hands: game is BandGame ? [h] : [])
            g.events = []
        }
        game = g
    }
    private var fake: HandSample?
    @objc private func demoTick() {
        if var h = fake { h.time = CACurrentMediaTime(); h.camera = camera; hands([h]) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        step(CACurrentMediaTime())
        layoutWorld()
        fadeCutouts()
        drawEyes(nil)
        CATransaction.commit()
    }
}
