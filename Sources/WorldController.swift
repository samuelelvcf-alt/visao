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
    private var progress: Float = 0
    private var cursor: SIMD3<Float>?
    private var hot: VButton? { didSet { if oldValue !== hot { oldValue?.hot = false; hot?.hot = true } } }
    private enum Grab {
        case move(Panel, dir: SIMD3<Float>, dist: Float, handDist: Float)
        case scroll(Panel, at: CGPoint, last: CGPoint, start: CGPoint)
        case nothing
    }
    private var grab: Grab?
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
        // no óculos: dois toques na tela trazem de volta o modo na mão
        let tap = UITapGestureRecognizer(target: self, action: #selector(doubleTap))
        tap.numberOfTapsRequired = 2
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
        for g in [UIPanGestureRecognizer(target: self, action: #selector(dragTouch(_:)))] {
            g.cancelsTouchesInView = false
            g.maximumNumberOfTouches = 1
            view.addGestureRecognizer(g)
        }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        tracker.onResult = { [weak self] in self?.handle($0) }
        session.delegate = self
        applyMode()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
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
        panels.forEach { $0.willClose() }
        UIApplication.shared.isIdleTimerDisabled = false
        dismiss(animated: false)
    }
    @objc private func menuButton() { showMenu() }
    @objc private func toggleMode() { vr.toggle(); applyMode() }
    @objc private func doubleTap() { if vr { toggleMode() } }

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
        for p in panels where p.appID != "menu" && angle(p.pose.position - eye) < 0.55 {
            let slots: [Float] = [0.9, -0.9, 1.7, -1.7, 2.5, -2.5]
            let free = slots.first { s in
                let v = gaze(yaw: s)
                return !panels.contains { $0 !== p && simd_dot(simd_normalize($0.pose.position - eye), v) > 0.8 }
            } ?? 3.1
            place(p, max(0.6, simd_length(p.pose.position - eye)), yaw: free)
        }
    }

    private func showMenu() {
        if let m = panels.first(where: { $0.appID == "menu" }) { place(m, 0.55); front(m); return }
        let m = MenuPanel(open: { [weak self] in self?.open($0) }, close: { [weak self] in
            if let self, let m = self.panels.first(where: { $0.appID == "menu" }) { self.close(m) }
        })
        add(m)
        place(m, 0.55)
    }

    private func open(_ a: AppInfo) {
        if let m = panels.first(where: { $0.appID == "menu" }) { close(m) }
        makeRoom()
        let p: Panel
        if let old = panels.first(where: { $0.appID == a.id }) { p = old; front(p) } else {
            switch a.id {
            case "fotos": p = PhotosPanel()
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
        place(p, 0.62)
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
        k.pose = .facing(eye, at: eye + SIMD3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p)) * min(0.46, d * 0.8))
    }

    // MARK: quadro a quadro

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        camera = frame.camera.transform
        intrinsics = frame.camera.intrinsics
        imageSize = frame.camera.imageResolution
        if !placed, case .normal = frame.camera.trackingState { placed = true; showMenu() }
        tracker.process(frame.capturedImage, time: frame.timestamp, camera: camera, intrinsics: intrinsics)
        if frame.timestamp - handSeen > 0.25 { lostHand() }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layoutWorld()
        let show = frame.timestamp - handSeen < 0.5
        var v = [(bg: left.bg, hand: left.hand, image: imageRect(left, 0))]
        if vr { v.append((bg: right.bg, hand: right.hand, image: imageRect(right, 1))) }
        renderer?.draw(frame, views: v, showHand: show)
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

    /// Onde a imagem da câmera aparece dentro de cada olho.
    private func imageRect(_ e: EyeView, _ i: Int) -> CGRect {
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
        let r = imageRect(e, i), k = Float(r.width / imageSize.width)
        var l = EyeLens(f: intrinsics[0][0] * k, cx: Float(r.minX) + intrinsics[2][0] * k, cy: Float(r.minY) + intrinsics[2][1] * k)
        guard vr else { return (l, 0) }
        let half = Settings.shared.get("ipd") / 2000 * (i == 0 ? -1 : 1)
        // a imagem da câmera é uma só: nesta distância janela, mão e quarto se encontram
        l.cx += l.f * half / (Settings.shared.get("conv") / 100)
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
            drawMarks(e, imageRect(e, i))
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
        hand = nil; cursor = nil; hot = nil; grab = nil; progress = 0
        push.reset(); tipFilter.reset(); pinchFilter.reset()
        openSince = nil; openProgress = 0
    }

    private func pick(_ o: SIMD3<Float>, _ d: SIMD3<Float>) -> (Panel, SIMD2<Float>, CGPoint)? {
        for p in panels.reversed() {
            guard let m = p.pose.hit(origin: o, direction: d) else { continue }
            let q = p.point(at: m)
            if p.isChromeless ? p.button(at: q) != nil : p.bounds.contains(q) { return (p, m, q) }
        }
        return nil
    }

    private func handle(_ s: HandSample?) {
        guard let s, let z = s.depth(handScale: Settings.shared.get("hand") / 100) else { return }
        hand = s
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

        // indicador apontado: afundar clica
        if s.isPointing || push.isPressed, let px = s.points[.indexTip] {
            openSince = nil; openProgress = 0
            let tip = tipFilter.filter(s.world(px, depth: z), at: s.time)
            cursor = tip
            guard let (p, m, q) = pick(o, simd_normalize(tip - o)) else { progress = 0; hot = nil; push.reset(); pushTarget = nil; return }
            if pushTarget != ObjectIdentifier(p) && !push.isPressed { push.reset(); pushTarget = ObjectIdentifier(p) }
            push.depth = Settings.shared.get("push") / 1000
            let d = p.pose.distance(to: tip)
            let r = push.update(t: s.time, pointing: true, distance: d, at: m, side: tip - p.pose.normal * d)
            progress = r.progress
            if !push.isPressed || r.clickAt != nil { hot = p.button(at: r.clickAt.map(p.point(at:)) ?? q) }
            if let c = r.clickAt { click(p, p.point(at: c)) }
            return
        }
        cursor = nil; hot = nil; progress = 0
        push.reset(); tipFilter.reset()

        // mão aberta e parada: menu
        if s.isOpen, let c = s.palm {
            if openSince == nil || simd_length(c - openAt) > 0.035 * (s.pixelsPerMeter ?? 1000) { openSince = s.time; openAt = c }
            let t = Float(s.time - (openSince ?? s.time))
            openProgress = openDone ? 0 : min(1, max(0, (t - 0.2) / 0.6))
            if openProgress >= 1 { openDone = true; openProgress = 0; showMenu(); UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
        } else { openSince = nil; openProgress = 0; openDone = false }
    }

    private func click(_ p: Panel, _ q: CGPoint) {
        front(p)
        if let b = p.button(at: q) { b.fire() } else { p.click(at: q) }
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
        for e in [left, right] {
            let g = CAGradientLayer()
            g.colors = [AppInfo.c(0x8A7A68).cgColor, AppInfo.c(0x4A3F36).cgColor]
            g.frame = CGRect(x: 0, y: 0, width: 2000, height: 700)
            e.bg.layer.addSublayer(g)
        }
        switch demo {
        case "youtube", "teclado": open(AppInfo.all[0])
        case "ajustes": open(AppInfo.all.last!)
        case "jogos": open(AppInfo.all[5])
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
        layoutWorld()
        CATransaction.commit()
    }
}
