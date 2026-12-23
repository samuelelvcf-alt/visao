import ARKit
import AVFoundation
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
        bones.strokeColor = UIColor(white: 1, alpha: 0.75).cgColor
        bones.fillColor = nil
        bones.lineWidth = 1.5
        bones.lineJoin = .round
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
    private var handDepth: Float = 0.5
    private var lastTime = 0.0
    private let started = CACurrentMediaTime()
    private weak var hintPanel: HintPanel?

    // controle: a mira fica no centro da visão
    private var aim: SIMD3<Float>?
    private var carried: (panel: Panel, offset: SIMD3<Float>, dist: Float, since: Double)?
    private var remotePalm = false
    private var stickSwiped = false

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
        // no óculos: segurar o dedo na tela volta ao modo na mão; um toque clica na mira
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(holdTouch(_:)))
        hold.minimumPressDuration = 1.2
        view.addGestureRecognizer(hold)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapTouch))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
        for g in [UIPanGestureRecognizer(target: self, action: #selector(dragTouch(_:)))] {
            g.cancelsTouchesInView = false
            g.maximumNumberOfTouches = 1
            view.addGestureRecognizer(g)
        }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        tracker.onResult = { [weak self] in self?.hands($0) }
        session.delegate = self
        let remote = RemoteInput.shared
        remote.onPress = { [weak self] in self?.remotePress() }
        remote.onRelease = { [weak self] in self?.remoteRelease() }
        remote.onMenu = { [weak self] in self?.remoteMenu() }
        applyMode()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        RemoteInput.shared.start(in: view)
        UIApplication.shared.isIdleTimerDisabled = true
        if demo != nil || !ARWorldTrackingConfiguration.isSupported { startDemo(); return }
        let c = ARWorldTrackingConfiguration()
        c.worldAlignment = .gravity
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            c.frameSemantics.insert(.personSegmentationWithDepth)
        }
        session.run(c, options: [.resetTracking, .removeExistingAnchors])
        say("Mexa o iPhone devagar para ele conhecer o quarto", 5)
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
        toast.frame = CGRect(x: b.midX - 230, y: b.height - 62, width: 460, height: 40)
    }

    private func applyMode() {
        right.isHidden = !vr
        left.isUserInteractionEnabled = !vr
        RemoteInput.shared.volumeIsButton = vr
        hud.isHidden = vr
        toast.isHidden = vr
        for (_, m) in mirrors { m.removeFromSuperview() }
        mirrors = [:]
        if vr { panels.forEach(addMirror) }
        view.setNeedsLayout()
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
        link?.invalidate()
        Sound.shared.ambience(0)
        RemoteInput.shared.stop()
        panels.forEach { $0.willClose() }
        UIApplication.shared.isIdleTimerDisabled = false
        dismiss(animated: false)
    }
    @objc private func menuButton() { showMenu() }
    @objc private func toggleMode() { vr.toggle(); applyMode() }
    @objc private func holdTouch(_ g: UILongPressGestureRecognizer) { if vr && g.state == .began { toggleMode() } }
    @objc private func tapTouch() { if vr { RemoteInput.shared.tap("toque na tela") } }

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
        if p === keyboard { keyboard = nil }
        if let k = keyboard, k.target === p { close(k) }
    }

    private func front(_ p: Panel) {
        guard panels.last !== p else { return }
        panels.removeAll { $0 === p }
        panels.append(p)
        left.windows.bringSubviewToFront(p)
        if let m = mirrors[ObjectIdentifier(p)] { right.windows.bringSubviewToFront(m) }
    }

    /// Direção do olhar, sem inclinar demais para cima ou para baixo.
    private func gaze(yaw: Float = 0, pitch: Float = 0) -> SIMD3<Float> {
        let f = -camera.columns.2.xyz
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
        for p in panels where p.appID != "menu" && !p.isChromeless && p !== score && angle(p.pose.position - eye) < 0.55 {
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
        let m = MenuPanel(open: { [weak self] in self?.open($0) }, close: { [weak self] in
            if let self, let m = self.panels.first(where: { $0.appID == "menu" }) { self.close(m) }
        })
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
            case "multiverso": p = PlacesPanel { [weak self] in self?.travel($0) }
            case "relogio": p = ClockPanel()
            case "ajustes": p = SettingsPanel(toggleMode: { [weak self] in self?.toggleMode() })
            default:
                guard let s = a.url, let u = URL(string: s) else { return }
                let w = WebPanel(app: a, url: u)
                w.onNeedsKeyboard = { [weak self] in self?.showKeyboard($0) }
                p = w
            }
            add(p)
        }
        place(p, 0.86)
    }

    private var here: LocalFrame { let f = gaze(); return LocalFrame(origin: eye, yaw: atan2(-f.x, -f.z)) }

    /// Recado dentro do quarto, que aparece também no óculos.
    private func hint(_ s: String, _ t: Double = 5) {
        if let h = hintPanel { close(h) }
        let h = HintPanel(s)
        hintPanel = h
        add(h)
        place(h, 0.7, pitch: -0.2)
        DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self, weak h] in if let h, self?.hintPanel === h { self?.close(h) } }
    }

    private func travel(_ e: Int) {
        if let p = panels.first(where: { $0.appID == "multiverso" }) { close(p) }
        if e == 0 { world.leave(); Sound.shared.ambience(0); return }
        world.go(to: e, frame: here)
        if e == 1 {
            Sound.shared.ambience(0)
            hint("Abra a mão na frente da câmera e segure", 7)
        } else {
            Sound.shared.ambience(e)
            hint("Fique no lugar: você não vê os móveis. Se andar, o quarto reaparece", 5)
        }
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
        remoteStep(dt)
        if !world.wantsHand { remotePalm = false }
        world.update(dt: dt, palm: openPalm ?? (remotePalm ? eye - camera.columns.2.xyz * 0.55 - camera.columns.1.xyz * 0.12 : nil))
        if was != .cracking && world.phase == .cracking {
            Sound.shared.play("rachando")
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        if was == .cracking && world.phase == .still { Sound.shared.ambience(1); UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
        guard var g = game else { return }
        g.update(dt: dt, eye: gameFrame.local(eye), hands: gameHands.isEmpty && remoteOn && g is PongGame ? [GameHand(position: gameFrame.local(eye - camera.columns.2.xyz * 0.45), time: now, open: false)] : gameHands)
        for e in g.events {
            Sound.shared.play(e)
            if e == "bola" || e == "soco" || e == "dor" { UIImpactFeedbackGenerator(style: e == "bola" ? .light : .heavy).impactOccurred() }
        }
        g.events = []
        game = g
        score?.show(g.score)
    }

    // MARK: controle

    private var remoteOn: Bool { RemoteInput.shared.isActive || demo == "controle" }

    private func remotePress() {
        if world.wantsHand { remotePalm = true; return }
        let d = -camera.columns.2.xyz
        if let c = carried { drop(c.panel); return }
        // o placar continua clicável durante o jogo
        if let (p, _, q) = pick(eye, d) {
            if let b = p.button(at: q) { front(p); b.fire(); return }
            if p.isGrip(q) {
                front(p)
                p.gripHot = true
                let v = p.pose.position - eye, l = max(0.1, simd_length(v))
                carried = (p, v / l - d, l, CACurrentMediaTime())
                return
            }
            if game == nil { front(p); p.click(at: q); return }
        }
        if var b = game as? BoxGame { b.punch(from: gameFrame.local(eye), toward: gameFrame.localDir(d)); game = b }
    }
    private func drop(_ p: Panel) { p.gripHot = false; carried = nil }
    /// Segurou o botão: solta ao largar. Só tocou: carrega até o próximo toque.
    private func remoteRelease() { if let c = carried, CACurrentMediaTime() - c.since > 0.4 { drop(c.panel) } }
    private func remoteMenu() {
        if let s = score { close(s) }
        showMenu()
    }

    private func remoteStep(_ dt: Float) {
        guard remoteOn else { aim = nil; return }
        let d = -camera.columns.2.xyz, hit = pick(eye, d), s = RemoteInput.shared.stick
        var far: Float = 1.2
        if let (p, _, _) = hit { far = simd_dot(p.pose.position - eye, p.pose.normal) / simd_dot(d, p.pose.normal) }
        aim = eye + d * far
        if var c = carried {
            guard panels.contains(where: { $0 === c.panel }) else { carried = nil; return }
            c.dist = max(0.3, min(4, c.dist * (1 + s.y * dt)))
            carried = c
            c.panel.pose = .facing(eye, at: eye + simd_normalize(d + c.offset) * c.dist)
            return
        }
        if hand == nil { hot = hit.flatMap { $0.0.button(at: $0.2) } }
        guard let (p, _, q) = hit else { return }
        if abs(s.y) > 0.25 { p.scroll(by: CGFloat(s.y * dt * 900), at: q) }
        if abs(s.x) > 0.6 { if !stickSwiped { stickSwiped = true; p.swipe(s.x > 0 ? -200 : 200) } } else if abs(s.x) < 0.3 { stickSwiped = false }
    }

    private func worldData(_ e: EyeView, _ i: Int) -> [SIMD4<Float>] {
        guard world.isActive || game != nil else { return [] }
        let r = eyeRect(e, i), b = e.bounds, (_, off) = lens(e, i), k = Float(r.width / imageSize.width)
        let w = Float(imageSize.width), h = Float(imageSize.height), cam = imageRect(e, i)
        let o = eye + camera.columns.0.xyz * off
        _ = k
        var u = [SIMD4<Float>](repeating: .zero, count: 20)
        u[0] = SIMD4(Float(-r.minX / r.width), Float(-r.minY / r.height), Float(b.width / r.width), Float(b.height / r.height))
        u[1] = SIMD4(intrinsics[0][0] / w, intrinsics[1][1] / h, intrinsics[2][0] / w, intrinsics[2][1] / h)
        u[2] = SIMD4(Float((r.minX - cam.minX) / r.width), 0, 0, Float(CACurrentMediaTime() - started))
        for c in 0..<3 { u[3 + c] = SIMD4(camera[c].xyz, 0) }
        u[6] = SIMD4(o, Float(world.wantsHand && world.hole.w == 0 ? 0 : world.env))
        u[7] = world.hole
        u[8] = SIMD4(world.crack, world.mix, game?.id ?? 0, 0)
        u[9] = world.frame.data
        u[10] = gameFrame.data
        for (n, d) in (game?.data ?? []).enumerated() where n < 8 { u[11 + n] = d }
        return u
    }

    private func showKeyboard(_ w: WebPanel) {
        if keyboard?.target === w { return }
        let k = keyboard ?? KeyboardPanel()
        if keyboard == nil {
            keyboard = k
            add(k)
            k.onDone = { [weak self, weak k] in if let k { self?.close(k) } }
        }
        k.start(for: w)
        front(k)
        // um pouco mais perto e abaixo da janela, inclinado para o rosto
        let v = w.pose.position - eye, d = simd_length(v)
        let y = atan2(-v.x, -v.z), p = asin(max(-1, min(1, v.y / max(d, 0.01)))) - 0.42
        k.pose = .facing(eye, at: eye + SIMD3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p)) * min(0.62, d * 0.78))
    }

    // MARK: quadro a quadro

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        camera = frame.camera.transform
        intrinsics = frame.camera.intrinsics
        imageSize = frame.camera.imageResolution
        if !placed, case .normal = frame.camera.trackingState { placed = true; showMenu() }
        tracker.process(frame.capturedImage, time: frame.timestamp, camera: camera, intrinsics: intrinsics)
        if frame.timestamp - handSeen > 0.25 { lostHand() }
        // quando o ARKit se corrige, tudo dá um pulo junto: leva o mundo com ele
        if let l = lastEye, placed, simd_length(eye - l) > 0.18 { shiftWorld(eye - l) }
        lastEye = eye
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
        switch camera.trackingState {
        case .limited(.insufficientFeatures): say("Pouca luz ou parede lisa: aponte para um lugar com mais detalhes")
        case .limited(.excessiveMotion): say("Mais devagar")
        default: break
        }
    }
    func session(_ session: ARSession, didFailWithError error: Error) {
        say((error as? ARError)?.code == .cameraUnauthorized ? "Libere a câmera em Ajustes › Visão" : "Erro no ARKit: \(error.localizedDescription)", 10)
    }

    private func shiftWorld(_ d: SIMD3<Float>) {
        for p in panels { p.pose.position += d }
        world.frame.origin += d
        gameFrame.origin += d
    }

    /// Onde recortar a mão: dos dedos até o antebraço.
    private func updateCutouts(_ all: [HandSample]) {
        let w = Float(imageSize.width), h = Float(imageSize.height)
        for i in 0..<2 {
            guard i < all.count, let wrist = all[i].points[.wrist], let palm = all[i].palm, let ppm = all[i].pixelsPerMeter, simd_length(palm - wrist) > 1 else {
                cutouts[i * 2 + 1].w = -abs(cutouts[i * 2 + 1].w) // sumiu: apaga aos poucos no mesmo lugar
                continue
            }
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
        var v = [CameraRenderer.Eye(bg: left.bg, hand: left.hand, camera: imageRect(left, 0), cutout: handRect(left, 0), world: worldData(left, 0))]
        if vr { v.append(CameraRenderer.Eye(bg: right.bg, hand: right.hand, camera: imageRect(right, 1), cutout: handRect(right, 1), world: worldData(right, 1))) }
        renderer?.draw(frame, eyes: v, hands: cutouts)
    }

    /// A câmera é uma só: a imagem dela fica plana, na distância "ponto de encontro do 3D".
    private func imageRect(_ e: EyeView, _ i: Int) -> CGRect { flat(e, i, Settings.shared.get("conv") / 100) }
    /// Fora do quarto, a mão aparece na distância certa dela.
    private func handRect(_ e: EyeView, _ i: Int) -> CGRect { world.isImmersed ? flat(e, i, handDepth) : imageRect(e, i) }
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
            shift = CGFloat(s.get("lens")) * 6.04 * (i == 0 ? 1 : -1) // pontos por mm na tela do iPhone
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
            for p in panels {
                guard let v = i == 0 ? p : mirrors[ObjectIdentifier(p)] else { continue }
                if let m = Projection.transform(pose: p.pose, metersPerPoint: p.metersPerPoint, size: p.bounds.size, camera: camera, eyeOffset: off, lens: l) {
                    v.layer.transform = m
                    v.alpha = 1
                } else { v.alpha = 0 }
            }
            drawMarks(e, handRect(e, i))
            drawAim(e, l, off)
        }
    }

    private func drawMarks(_ e: EyeView, _ r: CGRect) {
        let k = r.width / imageSize.width
        func pt(_ p: SIMD2<Float>) -> CGPoint { CGPoint(x: r.minX + CGFloat(p.x) * k, y: r.minY + CGFloat(p.y) * k) }
        let path = CGMutablePath()
        if let h = hand, Settings.shared.skeleton {
            for f in HandSample.fingers {
                let q = f.compactMap { h.points[$0] }.map(pt)
                if q.count > 1 { path.addLines(between: q) }
                for c in q { path.addEllipse(in: CGRect(x: c.x - 2, y: c.y - 2, width: 4, height: 4)) }
            }
        }
        e.bones.path = path
        var ring: CGPath?, dot: CGPath?
        e.ring.strokeColor = UIColor.white.cgColor
        if let w = cursor, let c = project(w, r) {
            let rad: CGFloat = 20 - 13 * CGFloat(progress)
            ring = CGPath(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: 2 * rad, height: 2 * rad), transform: nil)
            dot = CGPath(ellipseIn: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8), transform: nil)
            if push.isPressed || grab != nil { e.ring.strokeColor = Style.accent.cgColor }
        } else if openProgress > 0.05, let h = hand, let p = h.palm {
            let a = CGMutablePath()
            a.addArc(center: pt(p), radius: 34, startAngle: -.pi / 2, endAngle: -.pi / 2 + 2 * .pi * CGFloat(openProgress), clockwise: false)
            ring = a
        }
        e.ring.path = ring
        e.dot.path = dot
    }

    /// Mira do controle, na mesma profundidade da janela.
    private func drawAim(_ e: EyeView, _ l: EyeLens, _ off: Float) {
        guard cursor == nil, openProgress < 0.05, let a = aim else { return }
        let v = a - (eye + camera.columns.0.xyz * off)
        let z = -simd_dot(v, camera.columns.2.xyz)
        guard z > 0.05 else { return }
        let x = CGFloat(l.cx + l.f * simd_dot(v, camera.columns.0.xyz) / z), y = CGFloat(l.cy - l.f * simd_dot(v, camera.columns.1.xyz) / z)
        let r: CGFloat = hot != nil ? 13 : 9
        e.ring.strokeColor = (hot != nil || carried != nil ? Style.accent : UIColor.white).cgColor
        e.ring.path = CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r), transform: nil)
        e.dot.path = CGPath(ellipseIn: CGRect(x: x - 3, y: y - 3, width: 6, height: 6), transform: nil)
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
        hand = nil; cursor = nil; hot = nil; grab = nil; progress = 0; locked = nil; pointedAt = -1
        push.reset(); tipFilter.reset(); pinchFilter.reset()
        openSince = nil; openProgress = 0
        gameHands = []; openPalm = nil
    }

    private func pick(_ o: SIMD3<Float>, _ d: SIMD3<Float>) -> (Panel, SIMD2<Float>, CGPoint)? {
        for p in panels.reversed() {
            guard let m = p.pose.hit(origin: o, direction: d) else { continue }
            let q = p.point(at: m)
            if p.isChromeless ? p.button(at: q) != nil : p.bounds.contains(q) { return (p, m, q) }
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
        let mine = owner.pick(seen.map(\.at), time: all.first?.time ?? handSeen, reach: Settings.shared.get("reach") / 100, limit: game == nil ? 1 : 2).map { seen[$0] }
        updateCutouts(mine.map(\.hand))
        gameHands = game == nil ? [] : mine.map { GameHand(position: gameFrame.local($0.at.position), time: $0.hand.time, open: $0.hand.isOpen) }
        handle(mine.first?.hand)
    }

    private func handle(_ s: HandSample?) {
        guard let s, let z = s.depth(handScale: Settings.shared.get("hand") / 100) else { return }
        hand = s
        handDepth += (z - handDepth) * 0.3
        openPalm = s.isOpen ? s.palm.map { s.world($0, depth: z) } : nil
        if world.wantsHand && openPalm != nil { handSeen = s.time; cursor = nil; openSince = nil; openProgress = 0; return }
        handSeen = s.time
        let o = s.camera.columns.3.xyz
        let gap = s.pinchGap ?? 1
        let pinching = grab != nil ? gap < 0.045 : (gap < 0.022 && !s.isPointing && !push.isPressed)

        // pinça: só arrasta
        if pinching, let px = s.pinchPoint {
            openSince = nil; openProgress = 0; progress = 0
            push.reset()
            drag(pinchFilter.filter(s.world(px, depth: z), at: s.time), from: o)
            return
        }
        if grab != nil { endGrab() }
        pinchFilter.reset()

        // indicador apontado: afundar clica. Ao afundar, o dedo encurta para a câmera e o formato
        // some por um instante; por isso continua valendo por um quarto de segundo
        if s.isPointing { pointedAt = s.time }
        if s.isPointing || push.isPressed || (s.time - pointedAt < 0.25 && !s.isOpen), let px = s.points[.indexTip] {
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
        cursor = nil; hot = nil; progress = 0; locked = nil
        push.reset(); tipFilter.reset()

        // mão aberta e parada: menu
        if s.isOpen, let c = s.palm {
            if openSince == nil || simd_length(c - openAt) > 0.035 * (s.pixelsPerMeter ?? 1000) { openSince = s.time; openAt = c }
            let t = Float(s.time - (openSince ?? s.time))
            openProgress = openDone ? 0 : min(1, max(0, (t - 0.2) / (game == nil ? 0.6 : 2)))
            if openProgress >= 1 { openDone = true; openProgress = 0; if let s = score { close(s) }; showMenu(); UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
        } else { openSince = nil; openProgress = 0; openDone = false }
    }

    private func drag(_ w: SIMD3<Float>, from o: SIMD3<Float>) {
        cursor = w
        let dir = simd_normalize(w - o), hd = simd_length(w - o)
        switch grab {
        case nil:
            guard let (p, _, q) = pick(o, dir), !p.isChromeless else { grab = .nothing; return }
            front(p)
            if p.isGrip(q) {
                p.gripHot = true
                grab = .move(p, dir: simd_normalize(p.pose.position - o) - dir, dist: simd_length(p.pose.position - o), handDist: hd)
            } else { grab = .scroll(p, at: q, last: q, start: q) }
        case .move(let p, let off, let dist, let h0):
            // esticar o braço afasta, puxar aproxima
            let k = max(0.3, min(4, dist * powf(hd / max(h0, 0.1), 2)))
            p.pose = .facing(o, at: o + simd_normalize(dir + off) * k)
        case .scroll(let p, let at, let last, let start):
            guard let m = p.pose.hit(origin: o, direction: dir) else { return }
            let q = p.point(at: m)
            p.scroll(by: q.y - last.y, at: at)
            grab = .scroll(p, at: at, last: q, start: start)
        case .nothing: break
        }
    }

    private func endGrab() {
        switch grab {
        case .move(let p, _, _, _): p.gripHot = false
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
        case "youtube", "teclado": open(AppInfo.all[0])
        case "rachando": world.go(to: 1, frame: here); world.jump(crack: 0.36, hole: SIMD4(0.10, -0.05, -0.75, 0.042))
        case let d? where d.hasPrefix("mundo"): world.go(to: Int(d.dropFirst(5)) ?? 1, frame: here); world.jump(crack: nil)
        case let d? where AppInfo.all.contains { $0.id == d }: open(AppInfo.all.first { $0.id == d }!)
        default: showMenu()
        }
        if demo == "teclado", let w = panels.last as? WebPanel { showKeyboard(w) }
        // cabeça um pouco virada, para conferir a perspectiva
        let a: Float = 0.16
        camera = simd_float4x4(simd_quatf(angle: a, axis: SIMD3(0, 1, 0)) * simd_quatf(angle: demo == "teclado" ? -0.16 : 0, axis: SIMD3(1, 0, 0)))
        camera.columns.3 = SIMD4(0.05, 0.02, 0, 1)
        link = CADisplayLink(target: self, selector: #selector(demoTick))
        link?.add(to: .main, forMode: .common)
    }
    @objc private func demoTick() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        step(CACurrentMediaTime())
        layoutWorld()
        drawEyes(nil)
        CATransaction.commit()
    }
}
