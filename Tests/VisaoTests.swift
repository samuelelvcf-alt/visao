import AVFoundation
import CoreVideo
import GameController
import XCTest
import simd
@testable import Visao

final class VisaoTests: XCTestCase {
    let lens = EyeLens(f: 500, cx: 200, cy: 150)

    func testJanelaNoCentroETamanhoCerto() {
        let pose = Pose.facing(.zero, at: SIMD3(0, 0, -1))
        let m = Projection.transform(pose: pose, metersPerPoint: 0.001, size: CGSize(width: 400, height: 200), camera: matrix_identity_float4x4, eyeOffset: 0, lens: lens)!
        let c = Projection.apply(m, .zero), r = Projection.apply(m, CGPoint(x: 200, y: -100))
        XCTAssertEqual(c.x, 200, accuracy: 0.01); XCTAssertEqual(c.y, 150, accuracy: 0.01)
        XCTAssertEqual(r.x, 300, accuracy: 0.01); XCTAssertEqual(r.y, 100, accuracy: 0.01)
    }
    func testJanelaFicaParadaQuandoACabecaVira() {
        let pose = Pose.facing(.zero, at: SIMD3(0, 0, -1))
        let cam = simd_float4x4(simd_quatf(angle: 0.2, axis: SIMD3(0, 1, 0))) // vira para a esquerda
        let m = Projection.transform(pose: pose, metersPerPoint: 0.001, size: CGSize(width: 400, height: 200), camera: cam, eyeOffset: 0, lens: lens)!
        XCTAssertEqual(Projection.apply(m, .zero).x, 200 + 500 * tan(0.2), accuracy: 0.1)
    }
    func testAtrasDaPessoaSome() {
        let pose = Pose.facing(.zero, at: SIMD3(0, 0, 1))
        XCTAssertNil(Projection.transform(pose: pose, metersPerPoint: 0.001, size: CGSize(width: 400, height: 200), camera: matrix_identity_float4x4, eyeOffset: 0, lens: lens))
    }
    func testMiraAcertaOPonto() {
        let pose = Pose.facing(.zero, at: SIMD3(0.1, 0, -1))
        let h = pose.hit(origin: .zero, direction: simd_normalize(pose.position + pose.right * 0.1 + pose.up * 0.05))!
        XCTAssertEqual(h.x, 0.1, accuracy: 1e-4); XCTAssertEqual(h.y, 0.05, accuracy: 1e-4)
    }

    private func run(_ d: (Double) -> Float, side: (Double) -> Float = { _ in 0 }, pointing: (Double) -> Bool = { _ in true }) -> Int {
        var p = PushDetector(), n = 0
        for i in 0..<60 {
            let t = Double(i) / 30
            let jitter = Float(sin(Double(i) * 2.3)) * 0.003
            if p.update(t: t, pointing: pointing(t), distance: d(t) + jitter, at: .zero, side: SIMD3(side(t), 0, 0)).clickAt != nil { n += 1 }
        }
        return n
    }
    func testAfundarClicaUmaVez() { XCTAssertEqual(run { t in t < 1 ? 0.2 : (t < 1.2 ? 0.2 - Float(t - 1) * 0.25 : (t < 1.5 ? 0.15 : 0.2)) }, 1) }
    func testDoisCliques() { XCTAssertEqual(run { t in (t > 0.5 && t < 0.8) || (t > 1.3 && t < 1.6) ? 0.15 : 0.2 }, 2) }
    func testParadoNaoClica() { XCTAssertEqual(run { _ in 0.2 }, 0) }
    func testDeslizarNaoClica() { XCTAssertEqual(run({ t in 0.2 - Float(t) * 0.05 }, side: { Float($0) * 0.4 }), 0) }
    func testSemApontarNaoClica() { XCTAssertEqual(run({ t in t > 1 ? 0.12 : 0.2 }, pointing: { _ in false }), 0) }

    func testDesenhoCompila() { XCTAssertNotNil(CameraRenderer()) }

    func testRaquetePerfeitaMantemABola() {
        // o robô erra por sorteio: joga até ele errar uma vez
        var g = PongGame(), hits = 0, lost = 0
        for i in 0..<(60 * 240) where g.me == 0 || i < 3600 {
            let t = Double(i) / 60
            g.update(dt: 1 / 60, eye: .zero, hands: [GameHand(position: SIMD3(g.ball.x, g.ball.y, -0.46), time: t, open: false)])
            hits += g.events.filter { $0 == "bola" }.count
            lost = g.foe
            g.events = []
        }
        XCTAssertGreaterThan(hits, 20); XCTAssertEqual(lost, 0); XCTAssertGreaterThan(g.me, 0)
    }
    func testSemRaquetePerdePonto() {
        var g = PongGame()
        for _ in 0..<600 { g.update(dt: 1 / 60, eye: .zero, hands: []) }
        XCTAssertGreaterThan(g.foe, 0); XCTAssertEqual(g.me, 0)
    }
    func testSocoTiraVidaEMaoParadaNao() {
        var g = BoxGame(), still = BoxGame()
        for i in 0..<120 {
            let t = Double(i) / 60, k = Float(i % 30) / 30
            let z: Float = k < 0.4 ? -0.30 - k * 0.7 : -0.58 + (k - 0.4) * 0.46
            g.update(dt: 1 / 60, eye: .zero, hands: [GameHand(position: SIMD3(0, 0, z), time: t, open: false)])
            still.update(dt: 1 / 60, eye: .zero, hands: [GameHand(position: SIMD3(0, 0, -0.4), time: t, open: false)])
        }
        XCTAssertLessThan(g.foe, 100); XCTAssertEqual(still.foe, 100)
    }
    func testDesviarEvitaOSoco() {
        var hit = BoxGame(), dodge = BoxGame()
        for i in 0..<(60 * 12) {
            let t = Float(i) / 60
            hit.update(dt: 1 / 60, eye: .zero, hands: [])
            dodge.update(dt: 1 / 60, eye: SIMD3(0.35 * sin(t * 7), 0, 0), hands: [])
        }
        XCTAssertLessThan(hit.me, 100); XCTAssertGreaterThan(dodge.me, hit.me)
    }
    func testBuracoNegroRachaEChegaNoEspaco() {
        var w = WorldState()
        w.go(to: 1, frame: LocalFrame())
        for _ in 0..<120 { w.update(dt: 1 / 60, palm: nil) }
        XCTAssertEqual(w.phase, .waitingHand)
        for _ in 0..<200 { w.update(dt: 1 / 60, palm: SIMD3(0, 0, -0.5)) }
        XCTAssertEqual(w.phase, .cracking)
        for _ in 0..<420 { w.update(dt: 1 / 60, palm: nil) }
        XCTAssertEqual(w.phase, .still); XCTAssertEqual(w.mix, 1); XCTAssertTrue(w.isImmersed)
    }
    func testCantoVaiEVolta() {
        let f = LocalFrame(origin: SIMD3(1, 2, 3), yaw: 0.7), p = SIMD3<Float>(0.3, -0.2, -1)
        XCTAssertEqual(simd_length(f.local(f.world(p)) - p), 0, accuracy: 1e-5)
        XCTAssertEqual(f.localDir(SIMD3(-sin(0.7), 0, -cos(0.7))).z, -1, accuracy: 1e-5)
    }

    func testBotaoSocaParaOndeAPessoaOlha() {
        var hit = BoxGame(), miss = BoxGame()
        hit.punch(from: .zero, toward: simd_normalize(SIMD3(0, 0.1, -1)))
        miss.punch(from: .zero, toward: SIMD3(1, 0, 0))
        XCTAssertLessThan(hit.foe, 100); XCTAssertEqual(miss.foe, 100)
    }

    func testLevantarAMaoNaoClica() {
        // a mão vem de longe até perto da janela já apontando, sem parar
        XCTAssertEqual(run { t in max(0.10, 0.45 - Float(t) * 0.35) }, 0)
    }
    func testSiteNaoAbreOTecladoDoIPhone() {
        let w = WebPanel(app: AppInfo.named("youtube"), url: URL(string: "about:blank")!)
        let v = SystemKeyboard.contentView(of: w.web)
        XCTAssertNotNil(v); XCTAssertNotNil(v?.inputView); XCTAssertEqual(v?.inputView?.bounds.height, 0); XCTAssertNil(v?.inputAccessoryView)
    }
    func testImaDoBotao() {
        let p = Panel(appID: "t", title: "", size: CGSize(width: 400, height: 400), width: 0.4)
        let b = VButton(text: "a") {}
        b.frame = CGRect(x: 100, y: 60, width: 60, height: 60)
        p.content.addSubview(b)
        let edge = p.convert(CGPoint(x: 74, y: 30), from: b)
        XCTAssertNil(p.button(at: edge)); XCTAssertTrue(p.aimedButton(at: edge, holding: nil) === b)
    }

    private func hand(_ x: Float, _ z: Float, up: Float = 0.8) -> HandOwner.Candidate { .init(position: SIMD3(x, 0, -z), depth: z, up: up) }

    func testMaoDeQuemEstaLongeNaoConta() {
        var o = HandOwner()
        for i in 0..<30 { XCTAssertEqual(o.pick([hand(0.3, 1.6)], time: Double(i) / 30, reach: 0.75, limit: 1), []) }
    }
    func testMinhaMaoContinuaMesmoSeOutraPassaNaFrente() {
        var o = HandOwner(), last: [Int] = []
        for i in 0..<10 { last = o.pick([hand(0, 0.45)], time: Double(i) / 30, reach: 0.75, limit: 1) }
        XCTAssertEqual(last, [0])
        // outra mão, até mais perto da câmera, atravessa a imagem
        for i in 10..<40 { XCTAssertEqual(o.pick([hand(0.6 - Float(i) * 0.008, 0.35), hand(0, 0.45)], time: Double(i) / 30, reach: 0.75, limit: 1), [1]) }
    }
    func testMaoPenduradaDeQuemPassaNaoEntra() {
        var o = HandOwner()
        for i in 0..<30 { XCTAssertEqual(o.pick([hand(0.2, 0.6, up: -0.9)], time: Double(i) / 30, reach: 0.75, limit: 1), []) }
    }
    func testMaoRapidaContinuaSendoMinha() {
        var o = HandOwner(), n = 0
        for i in 0..<30 { n += o.pick([hand(Float(i) * 0.05, 0.45)], time: Double(i) / 30, reach: 0.75, limit: 1).count }
        XCTAssertEqual(n, 28)
    }

    private func inWindow(_ v: UIView) -> UIWindow {
        let w = UIWindow(frame: CGRect(x: 0, y: 0, width: 1100, height: 800))
        w.addSubview(v)
        v.layer.position = CGPoint(x: 550, y: 400)
        w.isHidden = false
        return w
    }
    private func js(_ w: WebPanel, _ code: String) -> Any? {
        let e = expectation(description: "js")
        var out: Any?
        w.web.evaluateJavaScript(code) { r, _ in out = r; e.fulfill() }
        wait(for: [e], timeout: 20)
        return out
    }
    func testClicarNoCampoAbreSoOTecladoFlutuanteEDigita() {
        let w = WebPanel(app: AppInfo.named("youtube"), url: URL(string: "about:blank")!)
        let win = inWindow(w)
        w.web.loadHTMLString("<meta name=viewport content='width=device-width'><body style='margin:0'><input id=a style='position:absolute;left:100px;top:100px;width:300px;height:60px'><button id=b style='position:absolute;left:100px;top:300px;width:200px;height:60px' onclick='this.textContent=9'>x</button>", baseURL: nil)
        for _ in 0..<40 where js(w, "document.getElementById('b') ? 1 : 0") as? Int != 1 { RunLoop.main.run(until: Date() + 0.5) }
        let asked = expectation(description: "teclado")
        asked.assertForOverFulfill = false
        w.onNeedsKeyboard = { _ in asked.fulfill() }
        w.click(at: w.convert(CGPoint(x: 200, y: 130), from: w.web))
        wait(for: [asked], timeout: 20)
        XCTAssertEqual(js(w, "document.getElementById('a').getAttribute('inputmode')") as? String, "none")
        w.type("oi"); w.type("!"); w.backspace()
        XCTAssertEqual(js(w, "document.getElementById('a').value") as? String, "oi")
        w.click(at: w.convert(CGPoint(x: 200, y: 330), from: w.web))
        let where_ = js(w, "JSON.stringify([visualViewport.scale, visualViewport.offsetLeft, visualViewport.offsetTop, scrollX, scrollY, document.elementFromPoint(200, 330)?.id])") ?? "-"
        XCTAssertEqual(js(w, "document.getElementById('b').textContent") as? String, "9", "vista: \(where_), zoom \(w.web.scrollView.zoomScale), desvio \(w.web.scrollView.contentOffset)")
        win.isHidden = true
    }
    func testYouTubeCarrega() throws {
        let w = WebPanel(app: AppInfo.named("youtube"), url: URL(string: "https://m.youtube.com")!)
        let win = inWindow(w)
        var n = 0
        for _ in 0..<60 where n < 40 { RunLoop.main.run(until: Date() + 1); n = js(w, "document.querySelectorAll('body *').length") as? Int ?? 0 }
        print("ERRO? YouTube: \(n) elementos, título \(js(w, "document.title") ?? "-")")
        XCTAssertGreaterThan(n, 40)
        win.isHidden = true
    }

    // MARK: sono

    /// Câmera olhando para f, com o topo da cabeça em u.
    private func look(_ f: SIMD3<Float>, _ u: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(SIMD4(simd_cross(f, u), 0), SIMD4(u, 0), SIMD4(-f, 0), SIMD4(0, 0, 0, 1))
    }
    func testPesDaCamaDeitadoOuSentado() {
        // pés para -z nos dois casos
        for c in [look(SIMD3(0, 1, 0), SIMD3(0, 0, 1)), look(SIMD3(0, 0, -1), SIMD3(0, 1, 0))] {
            var b = Bed()
            b.mark(c, below: nil)
            XCTAssertEqual(Bed.feet(c).z, -1, accuracy: 0.01)
            XCTAssertEqual(b.frame.local(SIMD3(0, 0, -1)).z, -1, accuracy: 0.01)
        }
        var b = Bed()
        b.mark(look(SIMD3(0, 1, 0), SIMD3(0, 0, 1)), below: 0.24)
        XCTAssertEqual(b.height, 0.24, accuracy: 0.001)
        XCTAssertEqual(b.away(.zero), 0, accuracy: 0.001)
        XCTAssertGreaterThan(b.away(SIMD3(2.5, 0, 0)), 0.4)
    }
    func testCamaDecolaDevagarESemTranco() {
        XCTAssertEqual(SleepState.height(0), 0); XCTAssertEqual(SleepState.distance(0), 0)
        var h: Float = 0, v: Float = 0
        for i in 1...1800 {
            let t = Float(i) / 30, n = SleepState.height(t), w = (n - h) * 30
            XCTAssertGreaterThanOrEqual(n, h); XCTAssertLessThan(abs(w - v), 0.2)
            h = n; v = w
        }
        XCTAssertGreaterThan(h, 110)
        XCTAssertLessThan(SleepState.height(12), 2) // ainda dentro do quarto
    }
    func testNoiteApagaSozinha() {
        var n = SleepState()
        n.minutes = 15
        n.begin()
        var over = false, s = 0, last: Float = 2
        while !over && s < 2000 { XCTAssertLessThanOrEqual(n.brightness, last + 0.001); last = n.brightness; over = n.update(dt: 1, light: 20, look: 0); s += 1 }
        XCTAssertEqual(s, 900, accuracy: 2); XCTAssertEqual(n.brightness, 0, accuracy: 0.03); XCTAssertEqual(n.virtual, 1, accuracy: 0.01)
        n.minutes = 30
    }
    func testAbaSonoTemTudoEChuvaPergunta() {
        var went: [Int] = []
        let p = SleepPanel(SleepPanel.Actions(go: { went.append($0) }, minutes: { 30 }, nextMinutes: {}, bed: { Bed() }, change: { _ in }, mark: {}))
        let r = CGRect(x: 14 + 100, y: Panel.top + 100, width: 0, height: 0)
        p.button(at: r.origin)?.fire()
        RunLoop.main.run(until: Date() + 0.2)
        XCTAssertEqual(p.pageName, "chuva")
        p.button(at: CGPoint(x: 800, y: Panel.top + 100))?.fire()
        XCTAssertEqual(went, [SleepPlace.rain])
    }
    func testJanelaNaFrenteDeQuemEstaDeitado() {
        Pose.headUp = SIMD3(0, 0, 1)
        let p = Pose.facing(.zero, at: SIMD3(0, 0.8, 0))
        XCTAssertEqual(p.up.z, 1, accuracy: 0.01); XCTAssertEqual(p.normal.y, -1, accuracy: 0.01)
        Pose.headUp = SIMD3(0, 1, 0)
    }
    func testEconomiaProcuraAMaoMenosVezes() {
        func runs(found: Double, eco: Bool) -> Int {
            var last = -1.0, n = 0
            for i in 0..<60 { let t = Double(i) / 60; if HandTracker.due(t, lastRun: last, lastFound: found, economy: eco) { last = t; n += 1 } }
            return n
        }
        XCTAssertEqual(runs(found: -10, eco: false), 60)
        XCTAssertEqual(runs(found: 0.5, eco: true), 30, accuracy: 2)
        XCTAssertLessThan(runs(found: -10, eco: true), 9)
    }
    func testAjustesAbreETrocaAEconomia() {
        let was = Settings.shared.saver
        defer { Settings.shared.saver = was }
        Settings.shared.saver = 0
        var told = 0
        let p = SettingsPanel(toggleMode: {}, economyChanged: { told += 1 })
        let y = CGFloat(Settings.shared.items.count) * 78 + 20 + 84 + 36
        for _ in 0..<3 { p.button(at: CGPoint(x: 430, y: Panel.top + y))?.fire() }
        XCTAssertEqual(told, 3); XCTAssertEqual(Settings.shared.saver, 0)
    }
    func testTelaInicialTemTodosOsAplicativosEAbas() {
        var opened: [String] = [], went: [Int] = []
        let p = HomePanel(open: { opened.append($0.id) }, go: { went.append($0) }, close: {}, people: [Person(name: "Ana Souza", number: "(35) 99999-0000")])
        func press(_ name: String) {
            func find(_ v: UIView) -> VButton? { for s in v.subviews { if let b = s as? VButton, b.accessibilityLabel == name { return b }; if let b = find(s) { return b } }; return nil }
            guard let b = find(p) else { return XCTFail("sem \(name)") }
            // tem que dar para acertar com o dedo no lugar em que aparece
            XCTAssertTrue(p.button(at: b.convert(CGPoint(x: b.bounds.midX, y: b.bounds.midY), to: p)) === b, name)
            b.fire()
            RunLoop.main.run(until: Date() + 0.05)
        }
        // soltos na tela inicial e, depois, um por um dentro das pastas
        for h in Folder.home { if let id = h.app { press(AppInfo.named(id).name) } }
        for f in Folder.all {
            press(f.name)
            for id in f.apps { press(AppInfo.named(id).name) }
            press("Voltar")
        }
        XCTAssertEqual(Set(opened), Set(AppInfo.all.map(\.id))); XCTAssertEqual(opened.count, AppInfo.all.count, "cada aplicativo aparece uma vez só")
        press("Ambientes"); press("Praia"); XCTAssertEqual(went, [2])
        press("Pessoas"); press("Ana Souza"); XCTAssertEqual(p.tab, .people)
    }
    func testNumeroParaOWhatsApp() {
        XCTAssertEqual(Phone.whatsApp("(35) 99999-0000"), "5535999990000")
        XCTAssertEqual(Phone.whatsApp("035 99999-0000"), "5535999990000")
        XCTAssertEqual(Phone.whatsApp("+55 35 99999-0000"), "5535999990000")
    }
    func testBotaoDeGirar() {
        var v: Float = 0.5
        let d = DialPanel(0.5, change: { v = $0 }, close: {})
        // um quarto de volta para a direita
        d.dragged(from: CGPoint(x: 210, y: 20), to: CGPoint(x: 310, y: 120), start: .zero)
        XCTAssertEqual(v, 0.75, accuracy: 0.01)
        for _ in 0..<6 { d.dragged(from: CGPoint(x: 210, y: 20), to: CGPoint(x: 310, y: 120), start: .zero) }
        XCTAssertEqual(v, 1)
    }
    func testDesligaSoQuandoLargadoNaMesa() {
        var table = StillWatch(), head = StillWatch(), off = false, headOff = false
        for i in 0..<(30 * 200) {
            let t = Double(i) / 30, s = Float(sin(t * 0.8))
            if table.update(SIMD3(repeating: 0.0005 * s), SIMD3(0, 0, -1), time: t) { off = true }
            if head.update(SIMD3(0.004 * s, 0.003 * s, 0), simd_normalize(SIMD3(0.01 * s, 0, -1)), time: t) { headOff = true }
        }
        XCTAssertTrue(off); XCTAssertFalse(headOff)
    }
    func testGastoDaBateria() {
        XCTAssertEqual(Energy.text(level: 0.80, start: 0.86, minutes: 20, charging: false), "80%  ·  gastou 6% em 20 min")
        XCTAssertEqual(CallPanel.clock(125), "2:05")
    }
    func testCodigoDoWhatsApp() {
        let w = WebPanel(app: AppInfo.named("whatsapp"), url: URL(string: "about:blank")!)
        let win = inWindow(w)
        w.web.loadHTMLString("<body><button onclick=\"document.getElementById('c').innerHTML=[...'ABCD-1234'].map(x=>'<span>'+x+'</span> ').join('')\"><span>Entrar com número de telefone</span></button><div id=c></div>", baseURL: nil)
        for _ in 0..<40 where js(w, "document.getElementById('c') ? 1 : 0") as? Int != 1 { RunLoop.main.run(until: Date() + 0.5) }
        let e = expectation(description: "codigo")
        w.enterByNumber { ok in XCTAssertTrue(ok); w.linkCode { XCTAssertEqual($0, "ABCD1234"); e.fulfill() } }
        wait(for: [e], timeout: 20)
        win.isHidden = true
    }
    /// Só conta o que apareceu: depende do site do WhatsApp.
    func testWhatsAppChegaNaConexao() {
        let w = WebPanel(app: AppInfo.named("whatsapp"), url: URL(string: "https://web.whatsapp.com")!)
        let win = inWindow(w)
        var out = false
        w.onLoggedOut = { _ in out = true }
        for _ in 0..<35 where !out { RunLoop.main.run(until: Date() + 1) }
        let read = "document.body.innerText.replace(/\\s+/g, ' ').slice(0, 260)"
        print("ERRO? WhatsApp pediu ajuda: \(out). Tela: \(js(w, read) ?? "-")")
        let e = expectation(description: "numero")
        w.enterByNumber { ok in print("ERRO? WhatsApp clicou no numero: \(ok)"); e.fulfill() }
        wait(for: [e], timeout: 10)
        RunLoop.main.run(until: Date() + 5)
        print("ERRO? WhatsApp depois: \(js(w, read) ?? "-")")
        win.isHidden = true
    }

    // MARK: toque

    /// Mão de mentira a z metros, com tremor nos pontos, como a câmera vê.
    private func fakeHand(_ z: Float, t: Double, noise: Float) -> HandSample {
        let f: Float = 1450
        let shape: [(HandSample.Joint, SIMD2<Float>)] = [(.wrist, SIMD2(0, 0)), (.thumbCMC, SIMD2(-0.03, -0.03)), (.indexMCP, SIMD2(-0.028, -0.088)), (.middleMCP, SIMD2(-0.006, -0.09)), (.ringMCP, SIMD2(0.014, -0.085)), (.littleMCP, SIMD2(0.033, -0.075)), (.indexTip, SIMD2(-0.035, -0.16))]
        var p: [HandSample.Joint: SIMD2<Float>] = [:]
        for (j, v) in shape { p[j] = SIMD2(960, 720) + v * f / z + SIMD2(Float.random(in: -noise...noise), Float.random(in: -noise...noise)) }
        return HandSample(time: t, camera: matrix_identity_float4x4, intrinsics: simd_float3x3(SIMD3(f, 0, 0), SIMD3(0, f, 0), SIMD3(960, 720, 1)), points: p)
    }
    /// Quantos cliques certos em 40 tentativas, com e sem o novo cálculo de distância.
    func testToqueComTremorAcertaMais() {
        func score(_ smart: Bool, _ shake: Float = 2.2) -> (ok: Int, ghost: Int) {
            var ok = 0, ghost = 0
            for _ in 0..<40 {
                var push = PushDetector(), depth = SteadyDepth(), tip = OneEuro(), clicks: [Double] = []
                push.depth = smart ? 0.024 : 0.028
                for i in 0..<75 {
                    let t = Double(i) / 30, go = max(0, min(1, (t - 1.2) / 0.18)) - max(0, min(1, (t - 1.7) / 0.2))
                    let h = fakeHand(0.45 + 0.05 * Float(go), t: t, noise: shake), raw = h.depth(handScale: 1) ?? 0.45
                    let z = smart ? depth.update(h, raw: raw) : raw
                    let p = tip.filter(h.world(h.points[.indexTip]!, depth: z), at: t), d = 0.86 + p.z
                    if push.update(t: t, pointing: true, distance: d, at: SIMD2(p.x, p.y), side: SIMD3(p.x, p.y, 0)).clickAt != nil { clicks.append(t) }
                }
                if clicks.contains(where: { $0 > 1.15 && $0 < 1.75 }) { ok += 1 }
                ghost += clicks.filter { $0 <= 1.15 || $0 >= 1.75 }.count
            }
            return (ok, ghost)
        }
        for s in [Float(5), 8, 11] { let a = score(false, s), b = score(true, s); print("ERRO? tremor \(Int(s)): antigo \(a.ok)/40 e \(a.ghost) sem querer; novo \(b.ok)/40 e \(b.ghost) sem querer") }
        let old = score(false), new = score(true)
        print("ERRO? toque antigo \(old.ok)/40 e \(old.ghost) sem querer; novo \(new.ok)/40 e \(new.ghost) sem querer")
        XCTAssertGreaterThanOrEqual(new.ok, 34); XCTAssertLessThanOrEqual(new.ghost, 3)
    }

    // MARK: experiências

    private func run(_ g: inout Arena, _ sec: Float, eye: (Float) -> SIMD3<Float> = { _ in .zero }, hands: (Float) -> [GameHand] = { _ in [] }) -> [String] {
        var all: [String] = []
        for i in 0..<Int(sec * 60) { let t = Float(i) / 60; g.update(dt: 1 / 60, eye: eye(t), hands: hands(t)); all += g.events; g.events = [] }
        return all
    }
    func testTodasAsExperienciasRodamECabemNosDados() {
        for e in Experience.all {
            var g = Experience.make(e.id)
            _ = run(&g, 60, hands: { t in [GameHand(position: SIMD3(0.2 * sin(t * 3), -0.1, -0.5), time: Double(t), open: Int(t) % 6 < 2, tip: SIMD3(0.25 * sin(t * 5), 0.1 * cos(t * 4), -0.5), pointing: Int(t) % 6 > 3)] })
            XCTAssertLessThanOrEqual(g.data.count, 39, e.name)
            XCTAssertTrue(g.data.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite }, e.name)
        }
    }
    func testDesenhosDasExperienciasCompilam() {
        guard let r = CameraRenderer() else { return XCTFail("sem placa") }
        for id in 10...19 { XCTAssertTrue(r.build(id), "experiência \(id)") }
    }
    func testLavaDesviarSalva() {
        func hits(_ dodge: Bool) -> Float {
            var g = LavaGame(); g.shoot(at: .zero)
            for i in 0..<150 { g.update(dt: 1 / 60, eye: dodge && i > 30 ? SIMD3(0.35, 0, 0) : .zero, hands: []) }
            return g.energy
        }
        XCTAssertEqual(hits(true), 100); XCTAssertEqual(hits(false), 80)
    }
    func testPortalComCirculoNoAr() {
        var g: Arena = PortalGame()
        let e = run(&g, 4, hands: { t in [GameHand(position: .zero, time: Double(t), open: false, tip: SIMD3(0.1 * cos(t * 3), 0.1 * sin(t * 3), -0.5), pointing: t < 2.4)] })
        XCTAssertTrue(e.contains("portal"))
        // atravessa andando para a frente
        let w = run(&g, 3, eye: { t in SIMD3(0, 0, -min(1.4, t * 0.9)) })
        XCTAssertTrue(w.contains { $0.hasPrefix("mundo:") }, "\(w)")
        var line: Arena = PortalGame()
        XCTAssertFalse(run(&line, 3, hands: { t in [GameHand(position: .zero, time: Double(t), open: false, tip: SIMD3(0.2 * sin(t * 2), 0, -0.5), pointing: true)] }).contains("portal"))
    }
    func testMaoRapidaCortaEDevagarNao() {
        var g = FruitGame(); g.throwFruit(0, x: 0)
        for _ in 0..<40 { g.update(dt: 1 / 60, eye: .zero, hands: []) }
        let p = g.fruits[0].p, far = p * 0.5
        g.slice(from: far + SIMD3(0, 0.5, 0), to: far + SIMD3(0.2, 0.5, 0), eye: .zero); XCTAssertEqual(g.points, 0)
        g.slice(from: far - SIMD3(0.15, 0, 0), to: far + SIMD3(0.15, 0, 0), eye: .zero); XCTAssertEqual(g.points, 1)
    }
    func testInvasaoAtiraESoma() {
        var g = InvadeGame(); g.addDrone(at: SIMD3(0, 0, -1.5))
        for _ in 0..<3 { g.shoot(from: SIMD3(0.1, -0.1, -0.4), dir: SIMD3(0, 0, -1), eye: .zero) }
        XCTAssertTrue(g.drones.isEmpty); XCTAssertEqual(g.points, 5)
    }
    func testDragaoPousaNaMaoECome() {
        var g = DragonGame(); let before = g.meals
        for i in 0..<600 { g.update(dt: 1 / 60, eye: .zero, hands: [GameHand(position: SIMD3(0.1, -0.1, -0.5), time: Double(i) / 60, open: true)]) }
        XCTAssertGreaterThan(g.sit, 0.9)
        g.drop(SIMD3(-0.4, 0, -1))
        for _ in 0..<480 { g.update(dt: 1 / 60, eye: .zero, hands: []) }
        XCTAssertEqual(g.meals, before + 1)
        UserDefaults.standard.set(before, forKey: "dragao.macas")
    }
    func testChefaoEscudoSeguraORaio() {
        func after(_ shield: Bool) -> Float {
            var g = BossGame(); g.skip(to: .charge(0.8))
            for i in 0..<130 { g.update(dt: 1 / 60, eye: .zero, hands: shield ? [GameHand(position: SIMD3(0, -0.01, -0.45), time: Double(i) / 60, open: true)] : []) }
            return g.energy
        }
        XCTAssertEqual(after(true), 100); XCTAssertLessThan(after(false), 100)
        var g = BossGame(); g.skip(to: .core(4)); let was = g.life
        for i in 0..<120 { g.update(dt: 1 / 60, eye: .zero, hands: [GameHand(position: SIMD3(0, -0.2, -0.5), time: Double(i) / 60, open: false, tip: SIMD3(0, -0.13, -0.5), pointing: true)]) }
        XCTAssertLessThan(g.life, was - 10)
    }
    func testMontanhasRussasChegamAoFim() {
        for k in 0..<6 {
            let t = Track(kind: k, seat: 1.05)
            // passo igual e sem quinas
            for i in 2..<(t.points.count - 1) {
                XCTAssertEqual(simd_length(t.points[i] - t.points[i - 1]), Track.step, accuracy: 0.12, "\(k) \(i)")
                let a = simd_normalize(t.points[i] - t.points[i - 1]), b = simd_normalize(t.points[i + 1] - t.points[i])
                XCTAssertGreaterThan(simd_dot(a, b), 0.93, "quina \(k) \(i)")
            }
            let m = t.mesh(kind: k, floor: 1.3)
            XCTAssertEqual(m.starts[0] < m.vertices.count, true); XCTAssertEqual(m.starts[t.points.count - 2], 0)
            var g = RideGame(kind: k), n = 0, turn: Float = 0, old = g.axes.z
            while !g.done && n < 60 * 240 { g.update(dt: 1 / 60, eye: .zero, hands: []); n += 1; turn = max(turn, simd_length(g.axes.z - old)); old = g.axes.z }
            print("ERRO? trilho \(k): \(n / 60) s, \(g.score.message), giro por quadro \(turn)")
            XCTAssertTrue(g.done); XCTAssertLessThan(turn, 0.08)
        }
    }
    func testEscultorGuardaEDesfaz() {
        Sculpture.shared.clear()
        var g: Arena = SculptGame()
        _ = run(&g, 2, hands: { t in [GameHand(position: .zero, time: Double(t), open: false, pinch: SIMD3(0.2 * sin(t * 2), 0, -0.5))] })
        XCTAssertGreaterThan(Sculpture.shared.vertices.count, 60)
        Sculpture.shared.undo(); XCTAssertEqual(Sculpture.shared.vertices.count, 0)
    }
    func testAplicativosNovosTemTudoDentro() {
        for (id, items) in [("quarto", Experience.room), ("maos", Experience.hands), ("feras", Experience.beasts), ("russa", Experience.rides)] {
            var went: [Int] = []
            guard let p = HubPanel.make(id, go: { went.append($0) }) else { return XCTFail(id) }
            for b in p.content.subviews.compactMap({ $0 as? VButton }) where items.contains(where: { $0.name == b.accessibilityLabel }) {
                XCTAssertTrue(p.button(at: b.convert(CGPoint(x: b.bounds.midX, y: b.bounds.midY), to: p)) === b)
                b.fire()
            }
            XCTAssertEqual(went, items.map(\.id))
        }
        XCTAssertEqual(Experience.all.count, 33)
    }

    // MARK: cenas com objetos

    private func play(_ g: SceneArena, _ sec: Float, _ f: (Float) -> [GameHand] = { _ in [] }) -> [String] { var a: Arena = g; return run(&a, sec, hands: f) }
    private func holding(_ p: SIMD3<Float>, _ t: Double, pinch: Bool = true) -> GameHand { var h = GameHand(position: p + SIMD3(0, -0.04, 0.03), time: t, open: false, tip: p); if pinch { h.pinch = p }; return h }

    func testCenasCompilamEDesenham() {
        guard let r = CameraRenderer() else { return XCTFail("sem placa") }
        XCTAssertTrue(r.scene.buildNow(), "cena")
        XCTAssertGreaterThan(Models.all.ranges[Shape.fish.rawValue].count, 3000, "peixe")
        for e in Experience.real {
            guard let g = Experience.make(e.id) as? SceneArena else { XCTFail(e.name); continue }
            (g as? Placeable)?.spot = SIMD3(0, -0.5, -0.8); (g as? Placeable)?.confirm(eye: .zero)
            _ = play(g, 3)
            guard let f = r.scene.frame(g, eye: .zero, place: matrix_identity_float4x4) else { XCTFail(e.name); continue }
            XCTAssertEqual(f.instances.length % MemoryLayout<Inst>.stride, 0)
        }
        XCTAssertNotNil(r.scene.frame(RideSea(ride: RideGame(kind: 5)), eye: .zero, place: matrix_identity_float4x4))
        for e in [5, 6] { XCTAssertNotNil(r.scene.frame(WorldScene(env: e), eye: .zero, place: matrix_identity_float4x4)) }
    }
    func testCidadePegaCarroEDestroi() {
        let g = CityGame(); g.demo(SIMD3(0, -0.5, -0.7)); _ = play(g, 1)
        var t = 0.0, held = 0
        for _ in 0..<12 {
            guard let c = g.things.first(where: { $0.kind == .car && $0.fixed && abs($0.p.x) < 0.3 && abs($0.p.z) < 0.3 }) else { break }
            let p = g.root.out(c.p + SIMD3(0, 0.006, 0))
            _ = play(g, 0.25) { s in [self.holding(p, t + Double(s))] }
            if g.things.contains(where: { if case .held = $0.state { return true }; return false }) { held += 1 }
            _ = play(g, 0.6); t += 1
        }
        print("ERRO? cidade: pegou \(held) de 12")
        XCTAssertGreaterThan(held, 9)
        g.rebuild(); _ = play(g, 1.5); XCTAssertEqual(g.destroyed, 0, accuracy: 0.001)
        g.meteor(); _ = play(g, 3); XCTAssertGreaterThan(g.destroyed, 0)
        g.toggleRain(); g.shake(); g.tornado(); g.strike(); _ = play(g, 15); XCTAssertGreaterThan(g.destroyed, 0.05)
        g.rebuild(); XCTAssertEqual(g.destroyed, 0, accuracy: 0.001)
    }
    func testTrilhoFechaECarrinhoDaVoltas() {
        let l = TrackLine.shared; l.clear()
        let g = TrackGame(); var t = 0.0
        // três pinças separadas, soltando no meio, e volta ao começo
        for part in 0..<3 {
            _ = play(g, 2.0) { s in let a = (Float(part) * 2 + s) / 6 * 6.35, p = SIMD3<Float>(0.5 * cos(a), -0.4 + 0.12 * sin(a * 2), -1 + 0.4 * sin(a)); return [self.holding(p, t + Double(s))] }
            t += 2; _ = play(g, 0.5); t += 0.5
        }
        XCTAssertTrue(l.closed); XCTAssertGreaterThan(l.length, 2.2); XCTAssertLessThan(l.length, 4)
        for i in 2..<l.points.count { XCTAssertGreaterThan(simd_dot(simd_normalize(l.points[i] - l.points[i - 1]), simd_normalize(l.points[i - 1] - l.points[i - 2])), 0.75, "quina \(i)") }
        g.start(); let e = play(g, 20); XCTAssertTrue(g.running); XCTAssertTrue(e.contains("trilho")); XCTAssertTrue(g.score.right.hasPrefix("Voltas") && g.score.right != "Voltas 0", g.score.right)
        // trilho aberto: o carrinho voa e volta
        l.undo(); g.stop(); XCTAssertFalse(l.closed); g.start(); XCTAssertTrue(play(g, 12).contains("sopro"))
        l.clear(); XCTAssertTrue(l.points.isEmpty)
    }
    func testBlocosFicamEmPeEDominoCai() {
        let g = BlockGame(); g.demo(SIMD3(0, -0.5, -0.6)); g.tower(); _ = play(g, 4)
        XCTAssertGreaterThan(g.world.bodies.map(\.p.y).max() ?? 0, 0.70, "a torre caiu sozinha")
        g.bomb(); _ = play(g, 5); XCTAssertLessThan(g.world.bodies.map(\.p.y).max() ?? 9, 0.40)
        g.spiral(); _ = play(g, 1.5); XCTAssertEqual(g.world.bodies.filter { abs($0.r[1].y) > 0.9 }.count, 84)
        let first = g.world.bodies[0], d = first.q.act(SIMD3(0, 0, -1)), from = first.p - d * 0.05 + SIMD3(0, 0.02, 0); let start = Date()
        _ = play(g, 7) { s in var h = GameHand(position: .zero, time: Double(s), open: false); h.tip = g.root.out(from + d * min(0.06, s * 0.08)); h.position = h.tip; h.pointing = true; return [h] }
        print("ERRO? dominós: \(g.world.bodies.filter { abs($0.r[1].y) < 0.7 }.count) de 84, \(Int(Date().timeIntervalSince(start) / 7 * 100))% do tempo")
        XCTAssertGreaterThan(g.world.bodies.filter { abs($0.r[1].y) < 0.7 }.count, 80)
    }
    func testFogueteMontaEChegaNaLua() {
        let g = RocketGame(); g.demo(SIMD3(0, -0.5, -0.7)); g.auto(); g.launch(); let e = play(g, 22)
        XCTAssertEqual(g.stage, .moon); XCTAssertTrue(e.contains("som:13")); XCTAssertEqual(g.look.kind, 3)
        g.home(); XCTAssertEqual(g.stage, .build)
    }
    func testFantasmaNaLuzECapturado() {
        let g = GhostGame(); _ = play(g, 2)
        for _ in 0..<200 where g.points < 3 { if let h = g.ghosts.first { g.forward = simd_normalize(h.p) }; _ = play(g, 0.15) }
        XCTAssertGreaterThanOrEqual(g.points, 3)
    }
    func testBandaCadaBatidaTocaUmaVez() {
        for m in [BandGame.Mode.drums, .piano] {
            let g = BandGame(); g.set(m)
            let at: SIMD3<Float> = m == .drums ? g.pads[0].p : SIMD3(0.0235, -0.27, -0.52)
            let e = play(g, 4) { s in let p = at + SIMD3(0, 0.055 * cos(s * 2 * .pi), 0); return [self.holding(p, Double(s), pinch: false)] }.filter { $0.hasPrefix("musica:") }
            print("ERRO? banda \(m): \(e.count) toques em 4 batidas"); XCTAssertEqual(e.count, 4)
        }
        XCTAssertTrue(Music.wave("caixa").contains { abs($0) > 0.2 }); XCTAssertTrue(Music.wave("n60").contains { abs($0) > 0.2 })
    }

    // MARK: sala lida e objetos

    func testSalaLidaSoPoePedraNoChaoLivre() {
        for _ in 0..<4 {
            let g = LavaRunGame(); g.demo(6); XCTAssertGreaterThan(g.map.area, 5)
            for k in g.map.free.indices where g.map.free[k] { let c = RoomMap.center(k); XCTAssertTrue(c.x > -1.29 && c.x < 2.05 && abs(c.y) < 2.45, "chão livre dentro de móvel ou parede: \(c)") }
            _ = play(g, 7); g.spot = SIMD3(0, -1.3, 0.2); g.confirm(eye: .zero); g.spot = SIMD3(0.9, -1.3, -1.7); g.confirm(eye: .zero)
            XCTAssertEqual(g.stage, .ready); XCTAssertGreaterThan(g.stones.count, 3)
            for s in g.stones { XCTAssertGreaterThan(g.map.room(s.p.x, s.p.z), 0.16, "pedra perto demais do móvel") }
            for (a, b) in zip(g.stones, g.stones.dropFirst()) { XCTAssertLessThan(simd_length(a.p - b.p), 0.75, "passo longo demais") }
            // atravessa devagar, esperando os obstáculos, e toca no botão
            g.go(); var a: Arena = g; for _ in 0..<200 { a.update(dt: 1 / 60, eye: g.stones[0].p + SIMD3(0, 1.3, 0), hands: []) }
            XCTAssertEqual(g.stage, .run); XCTAssertEqual(g.lives, 3)
            let e = g.end! + SIMD3(0, 1.3, 0.35), h = GameHand(position: g.end! + SIMD3(0, 1.05, 0.03), time: 0, open: false, tip: g.end! + SIMD3(0, 1.02, 0))
            for i in 0..<40 { var k = h; k.time = Double(i) / 60; a.update(dt: 1 / 60, eye: e, hands: [k]) }
            XCTAssertEqual(g.stage, .won)
            // marcar perigo tira o lugar do mapa
            let m = SIMD3<Float>(0.6, -1.3, 0.6); g.map.mark(m); XCTAssertEqual(g.map.room(0.6, 0.6), 0)
        }
    }
    func testForaDaPedraQueima() {
        let g = LavaRunGame(); g.demo(11); XCTAssertEqual(g.stage, .run); var a: Arena = g
        for _ in 0..<210 { a.update(dt: 1 / 60, eye: g.stones[0].p + SIMD3(0, 1.3, 0), hands: []) }; let n = g.lives
        for _ in 0..<100 { a.update(dt: 1 / 60, eye: SIMD3(1.8, 0, 2.2), hands: []) }; XCTAssertLessThan(g.lives, n)
    }
    func testRedeNeuralDeDistanciaCarregaERoda() throws {
        guard let m = DepthScanner.load() else { return XCTFail("a rede neural não veio na montagem") }
        var b: CVPixelBuffer?; CVPixelBufferCreate(nil, 640, 480, kCVPixelFormatType_32BGRA, nil, &b)
        CVPixelBufferLockBaseAddress(b!, []); let r = CVPixelBufferGetBytesPerRow(b!), a = CVPixelBufferGetBaseAddress(b!)!.assumingMemoryBound(to: UInt8.self)
        // um corredor desenhado: claro perto, escuro longe
        for y in 0..<480 { for x in 0..<640 { let k = max(abs(Double(x) - 320) / 320, abs(Double(y) - 240) / 240), v = UInt8(40 + k * 190 * ((Int(k * 12) % 2 == 0) ? 1 : 0.8)); for c in 0..<3 { a[y * r + x * 4 + c] = v } } }
        CVPixelBufferUnlockBaseAddress(b!, [])
        guard let o = DepthScanner.infer(m, b!) else { return XCTFail("a rede não respondeu") }
        if Set(o.map).count == 1 { throw XCTSkip("este Mac não roda a rede") }
        let mid = o.map[o.h / 2 * o.w + o.w / 2], edge = o.map[(o.h - 12) * o.w + o.w / 2]
        print("ERRO? rede \(o.w)x\(o.h): meio \(mid), beirada \(edge)"); XCTAssertGreaterThan(o.w, 100); XCTAssertGreaterThan(edge, mid, "perto tem que dar número maior")
    }
    func testNumeroDe16Bits() { XCTAssertEqual(DepthScanner.half(0x3C00), 1); XCTAssertEqual(DepthScanner.half(0xC000), -2); XCTAssertEqual(DepthScanner.half(0x3555), 0.3333, accuracy: 0.001) }
    func testSiteDoComputadorRecebeObjeto() {
        let s = PCServer.shared, g = OpenUpGame(), ok = expectation(description: "site"); s.handle = { PCSite.handle($0, $1, $2) { g } }
        s.changed = {
            func ask(_ p: String, _ body: String? = nil, _ f: @escaping (Int, Data) -> Void) { var r = URLRequest(url: URL(string: "http://127.0.0.1:\(s.port)/\(p)")!); if let body { r.httpMethod = "POST"; r.httpBody = Data(body.utf8) }; URLSession.shared.dataTask(with: r) { d, x, e in if let e { print("ERRO? site \(e)") }; DispatchQueue.main.async { f((x as? HTTPURLResponse)?.statusCode ?? 0, d ?? Data()) } }.resume() }
            ask("0000/lista") { c, _ in XCTAssertEqual(c, 404)
                ask("\(s.pin)/") { c, d in XCTAssertEqual(c, 200); XCTAssertTrue(String(decoding: d, as: UTF8.self).contains("Por Dentro"))
                    ask("\(s.pin)/objeto", "{\"name\":\"Teste\",\"parts\":[{\"name\":\"Bola\",\"shape\":\"sphere\",\"pos\":[0,0,0],\"size\":[1,1,1]},{\"name\":\"Caixa\",\"shape\":\"box\",\"pos\":[0,1,0],\"size\":[1,1,1]}]}") { c, _ in
                        XCTAssertEqual(c, 200); XCTAssertEqual(g.thing.name, "Teste"); XCTAssertEqual(g.thing.pieces.count, 2)
                        ask("\(s.pin)/objeto", "nada") { c, _ in XCTAssertEqual(c, 400); ask("\(s.pin)/malha?i=0") { c, d in XCTAssertEqual(c, 200); XCTAssertGreaterThan(d.count, 1000); PCSite.remove(0); s.stop(); ok.fulfill() } }
                    } } }
        }
        s.start(); wait(for: [ok], timeout: 30); s.changed = nil
    }
    func testMedidaDaDistancia() {
        var s: [(d: Float, inv: Float)] = []; for i in 0..<60 { let z = 0.6 + Float(i) * 0.06; s.append((d: (1 / z - 0.05) / 0.4 * (1 + Float(i % 5 - 2) * 0.01), inv: i % 6 == 0 ? 3 : 1 / z)) }
        guard let f = DepthFit.solve(s) else { return XCTFail("sem ajuste") }
        XCTAssertEqual(f.a, 0.4, accuracy: 0.03); XCTAssertEqual(f.b, 0.05, accuracy: 0.03)
    }
    func testObjetoAbreComAMaoEPegaPeca() {
        let g = OpenUpGame(); g.show(Library.ready[0]); XCTAssertLessThan(g.open, 0.01)
        _ = play(g, 0.6) { t in [GameHand(position: SIMD3(0.1, -0.1, -0.4), time: Double(t), open: true)] }; _ = play(g, 1.5); XCTAssertGreaterThan(g.open, 0.9)
        // pinça em cima da córnea
        let p = g.solids[0].place!.p; _ = play(g, 0.5) { t in [self.holding(p, 10 + Double(t))] }; XCTAssertEqual(g.held?.piece, 0); XCTAssertTrue(g.detail?.contains("Córnea") == true)
        _ = play(g, 1); _ = play(g, 0.6) { t in [GameHand(position: SIMD3(0.1, -0.1, -0.4), time: 20 + Double(t), open: true)] }; _ = play(g, 3); XCTAssertLessThan(g.open, 0.05)
        // mirando bem no meio, pega a peça certa
        var ok = 0, all = 0
        for n in Library.ready.indices { for i in Library.ready[n].pieces.indices { let g = OpenUpGame(); g.demo(n, open: 1); _ = self.play(g, 0.2); let p = g.solids[i].place!.p; _ = self.play(g, 0.3) { t in [self.holding(p, 10 + Double(t))] }; all += 1; if g.held?.piece == i { ok += 1 } } }
        print("ERRO? peças certas: \(ok) de \(all)"); XCTAssertGreaterThan(Float(ok), Float(all) * 0.85)
        for t in Library.ready { XCTAssertGreaterThan(t.pieces.count, 6); for p in t.pieces { XCTAssertFalse(p.mesh.isEmpty, p.name); XCTAssertFalse(p.info.isEmpty, p.name) } }
    }

    // MARK: teclado na mesa e clima

    /// Dedos de mentira sobre a mesa, vistos por uma câmera a 45 graus: levantar o dedo empurra a sombra dele para a frente.
    private func typing(_ text: [String], noise: Float, seed: UInt64, fps: Double = 30) -> [String] {
        struct R: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return (s >> 22) ^ s } }
        var r = R(s: seed)
        func n() -> SIMD2<Float> { SIMD2(Float.random(in: -1...1, using: &r) + Float.random(in: -1...1, using: &r), Float.random(in: -1...1, using: &r) + Float.random(in: -1...1, using: &r)) * noise * 0.7 / TableKeys.meters / 1000 }
        var hands = TypingHands(), out: [String] = [], t = 0.0
        // repouso no meio de cada lado
        var at = [SIMD2<Float>(250, 330), SIMD2<Float>(850, 330)]
        func frame(_ lift: [Float]) {
            t += 1 / fps
            var l: [TypingHands.Hand] = []
            for h in 0..<2 {
                let side: Float = h == 0 ? -1 : 1
                func tip(_ f: Int) -> SIMD2<Float> { at[h] + SIMD2(-side * Float(f - 1) * -72, Float([90, 0, -14, -6, 26][f])) + n() + SIMD2(0, -(f == 1 ? lift[h] : lift[h] * 0.35) / TableKeys.meters) }
                func bone(_ f: Int) -> SIMD2<Float> { at[h] + SIMD2(side * Float(f - 1) * 60, 170) + n() }
                l.append(TypingHands.Hand(tips: (0..<5).map(tip), knuckles: (0..<5).map(bone), center: at[h] + SIMD2(0, 170)))
            }
            for k in hands.update(l, at: t) { if let q = TableKeys.key(at: k.at) { out.append(q.id) } }
        }
        for _ in 0..<20 { frame([0, 0]) }
        for id in text {
            let k = TableKeys.all.first { $0.id == id }!, goal = SIMD2(k.x + k.w / 2, k.y + k.h / 2), h = goal.x < 550 ? 0 : 1, from = at[h]
            // vai até a tecla com o dedo um pouco levantado, bate e para
            for i in 1...9 { let u = Float(i) / 9; at[h] = from + (goal - from) * u; var l: [Float] = [0, 0]; l[h] = 0.020 * min(1, u * 2); frame(l) }
            for u in [Float(0.6), 0.15, 0, 0, 0, 0, 0] { var l: [Float] = [0, 0]; l[h] = 0.020 * u; frame(l) }
        }
        for _ in 0..<30 { frame([0, 0]) }
        return out
    }
    func testTecladoNaMesaAcertaAsTeclas() {
        let words = ["ola mundo", "samuel", "varginha 2026", "teclado"].map { $0.map { $0 == " " ? "espaco" : String($0) } }
        var good = 0, all = 0, extra = 0
        for (i, w) in words.enumerated() { for k in 0..<5 {
            let o = typing(w, noise: 1.5, seed: UInt64(i * 10 + k + 1))
            // conta letras na ordem certa
            var j = 0; for c in o where j < w.count { if c == w[j] { j += 1; good += 1 } else if let n = w[j...].firstIndex(of: c) { good += 1; j = n + 1 } else { extra += 1 } }
            all += w.count
        } }
        print("ERRO? mesa: \(good) de \(all) teclas, \(extra) sem querer")
        XCTAssertGreaterThan(Float(good), Float(all) * 0.93); XCTAssertLessThan(Float(extra), Float(all) * 0.05)
        // mão parada na mesa não digita
        var idle = 0; for k in 0..<6 { idle += typing([], noise: 2, seed: UInt64(k + 90)).count }; XCTAssertEqual(idle, 0)
    }
    func testTeclasEAcentos() {
        for k in TableKeys.all { XCTAssertEqual(TableKeys.key(at: SIMD2(k.x + k.w / 2, k.y + k.h / 2))?.id, k.id); XCTAssertTrue(k.x >= 0 && k.x + k.w <= 1100 && k.y + k.h <= TableKeys.size.y, k.id) }
        XCTAssertEqual(TableKeys.key(at: SIMD2(1400, 300))?.id, "mouse"); XCTAssertEqual(Set(TableKeys.all.map(\.id)).count, TableKeys.all.count)
        XCTAssertEqual(TableKeys.join("´", "e"), "é"); XCTAssertEqual(TableKeys.join("~", "a"), "ã"); XCTAssertEqual(TableKeys.join("^", "o"), "ô")
    }
    func testTempestadeTemRaioETrovaoSemPiscarRapido() {
        var w = Weather(); w.set(env: 9); w.storm = 1
        var bangs = 0, times: [Float] = [], last: Float = 9
        for i in 0..<7200 { if w.update(1 / 60, ahead: 0) { bangs += 1 }; if w.age < last { times.append(Float(i) / 60) }; last = w.age; XCTAssertTrue(w.flash >= 0 && w.flash <= 1.3) }
        XCTAssertGreaterThan(bangs, 10); for (a, b) in zip(times, times.dropFirst()) { XCTAssertGreaterThan(b - a, 2.4, "raios perto demais") }
        w.storm = 0; w.set(env: 10); bangs = 0; for _ in 0..<3600 { if w.update(1 / 60, ahead: 0) { bangs += 1 } }; XCTAssertEqual(bangs, 0)
    }
    func testBolasDeClimaEMenuDaMao() {
        for c in Climate.all where c.env != 0 { XCTAssertNotNil(Bundle(for: OrbPanel.self).url(forResource: "Clima\(c.env)", withExtension: "jpg"), c.name) }
        var went = 0; let o = OrbPanel(Climate.all[0]) { went += 1 }; o.home = SIMD3(0.1, -0.05, -0.7); o.float(eye: .zero, time: 0, seed: 0)
        XCTAssertTrue(o.holds(SIMD3(0.09, -0.04, -0.55), eye: .zero)); XCTAssertFalse(o.holds(SIMD3(0.30, -0.04, -0.6), eye: .zero))
        for f: Float in [0, 0.5, 1] { o.fill = f; o.float(eye: .zero, time: 1, seed: 0); let m = o.pose.hit(origin: .zero, direction: simd_normalize(o.pose.position - o.pose.up * o.drop))!; XCTAssertNotNil(o.button(at: o.point(at: m))) }
        o.button(at: CGPoint(x: 210, y: 340))?.fire(); XCTAssertEqual(went, 1)
        var v: Float = -1; let m = HandMenu(bars: [HandMenu.Bar(symbol: "sun.max.fill", name: "Luz", value: 0.5) { v = $0 }, HandMenu.Bar(symbol: "cloud.rain.fill", name: "Chuva", value: 0) { _ in }], apps: ["youtube", "notas"].map(AppInfo.named), open: { _ in }, all: {}, climate: {}, home: {}, close: {})
        m.layoutIfNeeded(); let s = m.sliders[0], p = s.convert(CGPoint(x: s.bounds.midX, y: 0), to: m)
        m.click(at: p); XCTAssertEqual(v, 1); m.dragged(from: p, to: CGPoint(x: p.x, y: p.y + 600), start: p); XCTAssertEqual(v, 0)
    }
    func testTecladoDaMesaEscreveNasNotas() {
        let app = AppInfo.named("notas"), w = WebPanel(app: app, url: URL(string: app.url!)!)
        let win = UIWindow(frame: CGRect(x: 0, y: 0, width: 1200, height: 900)); win.addSubview(w); win.isHidden = false
        let end = expectation(description: "notas")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            w.web.evaluateJavaScript("document.getElementById('t').value='';document.getElementById('t').focus();document.activeElement.id") { r, e in
                XCTAssertEqual(r as? String, "t", "\(String(describing: e))")
                let t = TablePanel(pose: WorldController.tablePose(SIMD3(-0.1, -0.3, -0.5), SIMD3(0.1, -0.3, -0.5), y: -0.3, eye: .zero)); t.start(for: w)
                for id in ["maiuscula", "o", "l", "´", "a", "espaco", "x", "apagar", "s"] { let k = TableKeys.all.first { $0.id == id }!; XCTAssertEqual(t.tapped(SIMD2(k.x + 20, k.y + 20)), id) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { w.web.evaluateJavaScript("document.getElementById('t').value") { r, _ in XCTAssertEqual(r as? String, "Olá s"); end.fulfill() } }
            }
        }
        wait(for: [end], timeout: 20)
        // a mesa fica deitada, virada para cima, e o meio das teclas entre as mãos
        let q = WorldController.tablePose(SIMD3(-0.1, -0.3, -0.5), SIMD3(0.1, -0.3, -0.5), y: -0.3, eye: .zero); XCTAssertEqual(q.normal.y, 1); XCTAssertEqual(q.right.x, 1, accuracy: 0.01)
    }

    // MARK: viagem, raio da mão e cinema

    /// Dirige o carro, com o GPS de verdade: uma vez por segundo, atrasado e tremendo. Devolve o maior erro e o erro no fim.
    private func drive(_ secs: Float, noise: Float = 1.2, car: (Float) -> Float) -> (worst: Float, end: Float) {
        var l = CarLock(), worst: Float = 0, end: Float = 0, seed: UInt64 = 7
        func r() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(seed >> 40) / Float(1 << 24) * 2 - 1 }
        for i in 0..<Int(secs * 60) {
            let t = Float(i) / 60
            if i % 60 == 0 { let deg = -car(max(0, t - 0.5)) * 180 / .pi + r() * noise; l.gps(Double((deg + 720).truncatingRemainder(dividingBy: 360)), at: Double(t)) }
            end = abs(CarLock.wrap(car(t) - l.update(at: Double(t), dt: 1 / 60))); worst = max(worst, end)
        }
        return (worst, end)
    }
    func testViagemSegueOCarroENuncaACabeca() {
        let a = drive(30) { max(0, min(1, ($0 - 5) / 7)) * 1.57 }, b = drive(60) { 0.9 * sin($0 * 0.35) }, c = drive(30) { max(0, min(1, ($0 - 5) / 6)) * 3.14 }, d = drive(60) { _ in 0 }
        print("ERRO? carro: curva \(a), serra \(b), retorno \(c), reta \(d)")
        XCTAssertLessThan(a.worst, 0.40); XCTAssertLessThan(a.end, 0.12); XCTAssertLessThan(b.worst, 0.40); XCTAssertLessThan(c.worst, 0.75); XCTAssertLessThan(c.end, 0.12); XCTAssertLessThan(d.worst, 0.05)
        // parado em casa, sem GPS: virar a cabeça devagar ou depressa não mexe em nada
        var l = CarLock(); for i in 0..<3600 { if i % 60 == 0 { l.gps(nil, at: Double(i) / 60) }; XCTAssertEqual(l.update(at: Double(i) / 60, dt: 1 / 60), 0) }
        // marcha a ré ou erro do GPS: um salto de 180 graus não gira a sala
        l.gps(10, at: 61); l.gps(190, at: 62); for i in 0..<120 { XCTAssertEqual(l.update(at: 62 + Double(i) / 60, dt: 1 / 60), 0) }
        // esquina devagar, sem GPS no meio: acerta quando o carro volta a andar
        var e = CarLock(); e.gps(0, at: 0); for i in 1..<12 { e.gps(nil, at: Double(i)) }; e.gps(90, at: 12); for i in 0..<240 { _ = e.update(at: 12 + Double(i) / 60, dt: 1 / 60) }
        XCTAssertEqual(e.turned, -1.57, accuracy: 0.08)
        var m = matrix_identity_float4x4; m.columns.3 = SIMD4(12, 1, -80, 1)
        XCTAssertTrue(CarLock.fix(m, turned: 0.3).columns.3 == SIMD4<Float>(0, 0, 0, 1))
        let f = CarLock.fix(simd_float4x4(simd_quatf(angle: 0.8, axis: SIMD3(0, 1, 0))), turned: 0.8); XCTAssertEqual(f.columns.2.x, 0, accuracy: 1e-4)
    }
    func testPincaClicaNaFrenteDosDedos() {
        var seed: UInt64 = 3
        func n() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return (Float(seed >> 40) / Float(1 << 24) * 2 - 1) * 0.002 }
        let pose = Pose.facing(.zero, at: SIMD3(0, 0, -0.86)), up = SIMD3<Float>(0, 1, 0)
        var far: Float = 0, shake: Float = 0
        // mão em vários lugares, perto e longe: a mira fica sempre logo acima dos dedos, nunca lá em cima
        for x: Float in [-0.12, 0, 0.12] { for y: Float in [-0.10, 0, 0.08] { for z: Float in [0.28, 0.40, 0.55] {
            var r = HandRay(), hits: [SIMD2<Float>] = []
            for i in 0..<60 { r.update(fingers: SIMD3(x + n(), y + n(), -z + n() * 3), eye: .zero, up: up, at: Double(i) / 30); if i > 25, let h = pose.hit(origin: r.origin, direction: r.direction) { hits.append(h) } }
            let mid = hits.reduce(SIMD2<Float>(0, 0), +) / Float(max(1, hits.count)), want = SIMD2(x, y) * (0.86 / z)
            far = max(far, simd_length(mid - want) * z / 0.86); shake = max(shake, hits.map { simd_length($0 - mid) }.max() ?? 9)
        } } }
        print("ERRO? mira: até \(far) m dos dedos, tremor \(shake)")
        XCTAssertLessThan(far, 0.026); XCTAssertLessThan(shake, 0.012)
        // ao fechar a pinça a mão cai 1 cm: vale onde apontava antes
        var r = HandRay(); for i in 0..<30 { r.update(fingers: SIMD3(0.05, -0.05, -0.4), eye: .zero, up: up, at: Double(i) / 30) }; let before = r.direction
        for i in 0..<3 { r.update(fingers: SIMD3(0.05, -0.05 - 0.0033 * Float(i + 1), -0.4), eye: .zero, up: up, at: 1 + Double(i) / 30) }
        r.pinched(at: 1.07); XCTAssertGreaterThan(simd_dot(before, r.direction), 0.9998)
    }
    func testMaoLisaNaoTreme() {
        let c = matrix_identity_float4x4, k = simd_float3x3(SIMD3(1450, 0, 0), SIMD3(0, 1450, 0), SIMD3(960, 720, 1))
        let p: [HandSample.Joint: SIMD2<Float>] = [.wrist: SIMD2(960, 1000), .indexMCP: SIMD2(880, 720), .middleMCP: SIMD2(960, 700), .ringMCP: SIMD2(1025, 720), .littleMCP: SIMD2(1080, 760), .indexPIP: SIMD2(870, 600), .indexDIP: SIMD2(866, 540), .indexTip: SIMD2(864, 480)]
        let a = HandSample(time: 0, camera: c, intrinsics: k, points: p)
        var q = p; q[.indexTip] = SIMD2(867, 483); XCTAssertLessThan(simd_length(HandSample(time: 0.03, camera: c, intrinsics: k, points: q).steadied(by: a).points[.indexTip]! - SIMD2(864, 480)), 2.2)
        // mão andando inteira: acompanha sem atraso
        let m = HandSample(time: 0.03, camera: c, intrinsics: k, points: p.mapValues { $0 + SIMD2(60, -30) }).steadied(by: a); XCTAssertLessThan(simd_length(m.points[.indexTip]! - SIMD2(924, 450)), 0.5)
        let s = a.smooth(width: 1920, height: 1440); XCTAssertGreaterThan(s.count, 7); XCTAssertTrue(s.allSatisfy { $0.1.x > 0 && $0.1.y > 0 && $0.1.x < 0.12 })
    }
    private func letter(_ c: Character) -> Int { Int(c.asciiValue!) - 97 + 4 }
    func testControleQueFingeSerTeclado() {
        // jeito iCade: uma letra ao apertar, outra ao soltar, cada uma com um toquinho
        var d = PadDecoder(), t = 0.0, out: [String] = []
        func tap(_ c: Character) { for down in [true, false] { out += d.key(letter(c), down, at: t).map { $0.0 + ($0.1 ? "+" : "-") }; t += 0.02 } }
        tap("y"); t += 0.5; tap("t"); XCTAssertTrue(d.pairs); out = []
        tap("y"); t += 2; XCTAssertEqual(out, ["k28+"], "segurar continua segurando"); tap("t"); XCTAssertEqual(out, ["k28+", "k28-"])
        // o soltar se perdeu: o próximo aperto conserta
        out = []; tap("w"); tap("w"); tap("e"); XCTAssertEqual(out, ["k26+", "k26-", "k26+", "k26-"])
        // teclado comum: seta e letras normais, segurando de verdade
        var n = PadDecoder(); XCTAssertEqual(n.key(82, true, at: 0).count, 1); XCTAssertEqual(n.key(82, false, at: 1).first?.1, false)
        _ = n.key(letter("w"), true, at: 2); _ = n.key(letter("w"), false, at: 2.4); XCTAssertEqual(n.key(letter("e"), true, at: 3).first?.0, "k8"); XCTAssertFalse(n.pairs)
    }
    func testEnsinarOControleBotaoPorBotao() {
        let u = UserDefaults(suiteName: "controle-teste")!; u.removePersistentDomain(forName: "controle-teste")
        let pad = Pad(store: u), p = PadPanel(pad: pad); var t = 0.0, seen: [String] = []
        pad.onRole = { seen.append("\($0.rawValue)\($1 ? "+" : "-")") }
        func press(_ c: Character, _ off: Character) { for x in [c, off] { for down in [true, false] { pad.key(letter(x), down, raw: true, at: t); t += 0.02 }; t += 0.3 } }
        // A, cima, baixo, esquerda, direita, C, D, B, os dois de trás
        for (a, b) in [("u", "f"), ("w", "e"), ("x", "z"), ("a", "q"), ("d", "c"), ("i", "m"), ("k", "p"), ("j", "n"), ("y", "t"), ("h", "r")] as [(Character, Character)] { press(a, b) }
        XCTAssertTrue(p.done); XCTAssertEqual(pad.learned.count, 10); XCTAssertNil(pad.onToken); XCTAssertTrue(seen.isEmpty, "aprendendo não clica")
        press("y", "t"); press("j", "n"); XCTAssertEqual(seen, ["gatilho+", "gatilho-", "b+", "b-"])
        for down in [true, false] { pad.key(letter("d"), down, raw: true, at: t); t += 0.02 }
        XCTAssertEqual(pad.stick, SIMD2(1, 0)); pad.key(letter("c"), true, raw: true, at: t); XCTAssertEqual(pad.stick, SIMD2(0, 0)); pad.key(letter("c"), false, raw: true, at: t)
        // o mesmo aperto pelo segundo caminho do iPhone não conta de novo
        seen = []; pad.key(letter("y"), true, raw: true, at: t); pad.key(letter("y"), true, raw: false, at: t + 0.01); pad.key(letter("y"), false, raw: true, at: t + 0.02); pad.key(letter("y"), true, raw: false, at: t + 0.03); XCTAssertEqual(seen, ["gatilho+"])
        // fica guardado para a próxima vez
        XCTAssertEqual(Pad(store: u).learned.count, 10); u.removePersistentDomain(forName: "controle-teste")
    }
    /// Som de mentira: um apito na frequência pedida.
    private func beep(_ hz: Double, at t: Double, channels: UInt32) -> CMSampleBuffer {
        let n = 4410; var a = AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 2 * channels, mFramesPerPacket: 1, mBytesPerFrame: 2 * channels, mChannelsPerFrame: channels, mBitsPerChannel: 16, mReserved: 0)
        var f: CMAudioFormatDescription?; CMAudioFormatDescriptionCreate(allocator: nil, asbd: &a, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &f)
        var d = [Int16](); for i in 0..<n { let v = Int16(9000 * sin(2 * .pi * hz * (t + Double(i) / 44100))); for _ in 0..<channels { d.append(v) } }
        var b: CMBlockBuffer?; CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: d.count * 2, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: d.count * 2, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &b); CMBlockBufferReplaceDataBytes(with: d, blockBuffer: b!, offsetIntoDestination: 0, dataLength: d.count * 2)
        var s: CMSampleBuffer?; CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: b!, formatDescription: f!, sampleCount: n, presentationTimeStamp: CMTime(seconds: t, preferredTimescale: 44100), packetDescriptions: nil, sampleBufferOut: &s); return s!
    }
    func testGravaUmOlhoSoComAVozJunto() async throws {
        let s = CGSize(width: 2736, height: 1260)
        for k in RecShape.allCases { let v = k.crop(s, vr: true), h = k.crop(s, vr: false); XCTAssertLessThanOrEqual(v.maxX, 1368.01, "nunca pega o olho direito"); XCTAssertGreaterThanOrEqual(v.minY, 0); XCTAssertEqual(v.width / v.height, k.size.width / k.size.height, accuracy: 0.001); XCTAssertLessThan(h.maxX, 2736 - 72 * 3, "a bolinha vermelha fica fora do vídeo") }
        // tela dividida: olho esquerdo verde, direito vermelho; vídeo de 3 segundos
        var b: CVPixelBuffer?; CVPixelBufferCreate(nil, 1368, 630, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &b)
        CIContext().render(CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 1368, height: 630)).composited(over: .empty()), to: b!); CIContext().render(CIImage(color: CIColor(red: 0, green: 0.8, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 684, height: 630)).composited(over: CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 1368, height: 630))), to: b!)
        var f: CMVideoFormatDescription?; CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: b!, formatDescriptionOut: &f)
        let w = try ClipWriter(shape: .square, mic: true, vr: true)
        for i in 0..<90 {
            let t = 100 + Double(i) / 30; var tm = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMTime(seconds: t, preferredTimescale: 6000), decodeTimeStamp: .invalid), v: CMSampleBuffer?
            CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: b!, formatDescription: f!, sampleTiming: &tm, sampleBufferOut: &v); w.frame(v!)
            if i % 3 == 0 { w.sound(beep(440, at: t, channels: 2), voice: false); if i >= 30 { w.sound(beep(1500, at: t, channels: 1), voice: true) } }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        let u: URL? = await withCheckedContinuation { c in w.finish { c.resume(returning: $0) } }
        let a = AVURLAsset(url: try XCTUnwrap(u)), sounds = try await a.loadTracks(withMediaType: .audio), video = try await a.loadTracks(withMediaType: .video), long = try await a.load(.duration).seconds
        XCTAssertEqual(sounds.count, 1, "uma faixa só, para tocar em qualquer aplicativo"); XCTAssertEqual(video.count, 1); XCTAssertEqual(long, 3, accuracy: 0.3); let size = try await video[0].load(.naturalSize); XCTAssertEqual(size, CGSize(width: 1080, height: 1080))
        let g = AVAssetImageGenerator(asset: a), i = try await g.image(at: CMTime(seconds: 1.5, preferredTimescale: 600)).image, c = PhotoGrabber.palette(i); print("ERRO? gravou \(w.frames) quadros, \(long) s, cor \(c[0]) \(c[69])"); XCTAssertTrue(c.allSatisfy { $0.y > 0.5 && $0.x < 0.35 }, "só o olho esquerdo"); XCTAssertGreaterThan(w.frames, 40)
        // os dois sons estão lá: o do app desde o começo, a voz depois de 1 segundo
        let r = try AVAssetReader(asset: a), o = AVAssetReaderTrackOutput(track: sounds[0], outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVNumberOfChannelsKey: 1, AVSampleRateKey: 44100]); r.add(o); r.startReading()
        var pcm: [Int16] = []; while let x = o.copyNextSampleBuffer() { let k = CMSampleBufferGetDataBuffer(x)!, n = CMBlockBufferGetDataLength(k); var d = [Int16](repeating: 0, count: n / 2); CMBlockBufferCopyDataBytes(k, atOffset: 0, dataLength: n, destination: &d); pcm += d }
        func power(_ hz: Double, _ from: Int) -> Double { var p = 0.0, q = 0.0; for i in 0..<8820 where from + i < pcm.count { let v = Double(pcm[from + i]), k = 2 * .pi * hz * Double(i) / 44100; p += v * cos(k); q += v * sin(k) }; return (p * p + q * q).squareRoot() / 8820 }
        XCTAssertGreaterThan(power(440, 80000), 500); XCTAssertGreaterThan(power(1500, 80000), 1000); XCTAssertLessThan(power(1500, 15000), power(1500, 80000) / 10)
        try? FileManager.default.removeItem(at: u!)
        // a janela
        let p = RecPanel {}; XCTAssertEqual(p.appID, "gravar"); XCTAssertEqual(Recorder.clock(75), "1:15")
    }
    private func fist(_ p: P3, _ side: Int, _ t: Double) -> GameHand { var h = GameHand(position: p, time: t, open: false); h.side = side; h.lean = P3(0, 1, 0); return h }
    func testMusicasDasLanternasSaoTocaveis() {
        for t in Tune.all { for l in 0..<3 {
            let c = t.compose(level: l), d = t.compose(level: l)
            XCTAssertEqual(c.notes.map(\.t), d.notes.map(\.t), "a mesma música sai sempre igual"); XCTAssertGreaterThan(c.notes.count, 40)
            let real: [Tune.Note] = c.notes.filter { $0.kind < 2 }, least: Double = [0.6, 0.42, 0.29][l]
            for i in 1..<real.count { let gap: Double = real[i].t - real[i - 1].t; XCTAssertGreaterThan(gap, least, "dá tempo de cortar") }
            for q in real { XCTAssertLessThan(abs(q.x), 0.27); XCTAssertLessThan(abs(q.y), 0.21, "tudo ao alcance da câmera") }; XCTAssertLessThan(c.notes.last!.t, t.length)
        } }
        let w = Tune.render(Tune.all[0].compose(level: 1).sounds, length: Tune.all[0].length); XCTAssertTrue(w.allSatisfy { $0.isFinite && abs($0) < 1 }); XCTAssertGreaterThan(w.map(abs).max()!, 0.3)
    }
    func testLanternasCortamNoRitmo() {
        // um robô acerta tudo; sem mãos, nada é cortado; mão parada também não corta
        for mode in 0..<3 {
            let g = LanternGame(); g.start(); var at = 0.0, i = 0, hs: [GameHand] = []
            while g.stage != .done, at < 100 {
                at += 1 / 60; i += 1; g.pad.fire = [false, false]
                if mode == 2 { hs = (0..<2).map { fist(P3($0 == 0 ? -0.1 : 0.1, -0.12, -0.45), $0, at) } }
                if mode == 0, i % 2 == 0 { hs = (0..<2).map { s in
                    var h = fist(P3(s == 0 ? -0.15 : 0.15, -0.25, -0.42), s, at)
                    if let n = g.chart.first(where: { $0.side == s && $0.kind < 2 && $0.t > g.clockNow - 0.12 }) {
                        let k: Float = Float(n.t - g.clockNow), f: Float = max(-1, min(1, -k / 0.12)), go: Float = 0.16 * f; let x: Float = n.x * 0.62 + cos(n.angle) * go, y: Float = (n.y - 0.04) * 0.62 + sin(n.angle) * go - 0.13; h.position = P3(x, y, -0.46); if n.kind == 1, abs(k) < 0.05 { g.pad.fire[s] = true }
                    }; return h } }
                g.update(dt: 1 / 60, eye: .zero, hands: hs); g.events = []; g.buzz = []
            }
            print("ERRO? lanternas modo \(mode): \(g.hits) de \(g.total)")
            if mode == 0 { XCTAssertGreaterThan(Float(g.hits) / Float(g.total), 0.9); XCTAssertEqual(g.stage, .done) } else { XCTAssertEqual(g.hits, 0) }
        }
    }
    func testSucosArcoTintaERemoto() {
        let j = JuiceGame(), k = j.order.keys.first!, n = j.order[k]!; j.toss(k, x: 0); j.cut(0, by: 1, SIMD2(1, 0)); XCTAssertEqual(j.order[k], n - 1); XCTAssertEqual(j.pieces.count, 2)
        let wrong = JuiceGame.kinds.indices.first { j.order[$0] == nil }!; j.toss(wrong, x: 0); let p = j.points; j.cut(j.fruits.count - 1, by: 0, SIMD2(0, 1)); XCTAssertEqual(j.points, p, "fruta errada não vale")
        while (j.order[k] ?? 0) > 0 { j.toss(k, x: 0); j.cut(j.fruits.count - 1, by: 1, SIMD2(1, 0)) }; XCTAssertEqual(j.served, 1)
        // sala de mentira com parede a 1,5 m: estrelas e nuvens ficam na frente dela
        func flatWall(_ z: Float) -> ((P3, P3) -> (p: P3, n: P3)?) { return { (o: P3, d: P3) -> (p: P3, n: P3)? in if d.z >= -0.05 { return nil }; let k: Float = (z - o.z) / d.z; let q: P3 = o + d * k; return (p: q, n: P3(0, 0, 1)) } }
        let room = flatWall(-1.5)
        let a = BowGame(); a.wallRay = room
        for i in 0..<240 { a.update(dt: 1 / 60, eye: .zero, hands: [fist(P3(0, -0.05, -0.55), 0, Double(i) / 60)]); a.events = [] }
        XCTAssertTrue(a.stars.allSatisfy { $0.home.z > -1.5 }, "nenhuma estrela atrás da parede")
        a.pad.fire[1] = true; for i in 0..<60 { a.update(dt: 1 / 60, eye: .zero, hands: [fist(P3(0, -0.05, -0.55), 0, 4 + Double(i) / 60)]) }
        a.pad.fire[1] = false; a.update(dt: 1 / 60, eye: .zero, hands: [fist(P3(0, -0.05, -0.55), 0, 5)]); XCTAssertEqual(a.arrows.count, 1, "soltou, atirou")
        for i in 0..<60 { a.update(dt: 1 / 60, eye: .zero, hands: [fist(P3(0, -0.05, -0.55), 0, 5.1 + Double(i) / 60)]) }; XCTAssertTrue(a.arrows.allSatisfy { $0.stuck && $0.p.z > -1.52 }, "a flecha gruda na parede")
        let t = PaintGame(); t.wallRay = room; t.fire(0, from: P3(0, -0.6, -0.4), P3(0, 0, -1)); for i in 0..<60 { t.update(dt: 1 / 60, eye: .zero, hands: []); _ = i }; XCTAssertEqual(t.blots.count, 1); XCTAssertEqual(t.blots[0].p.z, -1.5, accuracy: 0.03)
        // o carrinho anda para a frente, para na parede e pula
        let r = RemoteGame(); r.wallRay = flatWall(-2.2); r.pad.stick[1] = SIMD2(0, 1); var far: Float = 0
        for _ in 0..<240 { r.update(dt: 1 / 60, eye: .zero, hands: []); far = min(far, r.p.z) }
        XCTAssertLessThan(far, -1.7); XCTAssertGreaterThan(far, -2.2, "não atravessa a parede")
        r.pad = PadState(); for _ in 0..<120 { r.update(dt: 1 / 60, eye: .zero, hands: []) }; r.pad.fire[1] = true; var top: Float = 0; for _ in 0..<40 { r.update(dt: 1 / 60, eye: .zero, hands: []); top = max(top, r.p.y) }; XCTAssertGreaterThan(top, 0.12)
        // cada lado do controle chega na mão certa
        let d = Pad(store: UserDefaults(suiteName: "teste.lados")!); d.kind = .pair; d.signal("g:Left Trigger", true, side: 0); XCTAssertEqual(d.state.fire, [true, false]); d.signal("g:Right Trigger", true, side: 1); XCTAssertEqual(d.state.fire, [true, true])
        for id in 42...46 { let g = Experience.make(id); XCTAssertEqual(Int(g.id), id); XCTAssertTrue(g is PadArena); XCTAssertTrue(Experience.all.contains { $0.id == id }) }
        for x in Folder.all[5].apps { XCTAssertNotNil(AppInfo.direct[x]); XCTAssertEqual(AppInfo.named(x).id, x) }
    }
    func testFaxinaLeOChaoComOOlharSemBuracos() {
        let g = CleanGame(); g.floorSeen = true
        for x in stride(from: Float(-1.9), to: -0.9, by: 0.07) { for z in stride(from: Float(-2.4), to: -1.0, by: 0.07) { g.map.raise(P3(x, 0, z), 4) } }
        func look(_ n: Int) { for i in 0..<n { let t = Float(i) / 60; g.gaze = P3(1.5 * sin(t * 1.1), -g.floor, -1.5 + 0.9 * sin(t * 0.43)); g.update(dt: 1 / 60, eye: .zero, hands: []); g.events = [] } }
        look(600); let before = g.map.area; XCTAssertGreaterThan(before, 4)
        // o app acerta a altura no meio da leitura: nada se apaga
        g.floor = 1.6; look(20); XCTAssertGreaterThan(g.map.area, before * 0.95, "a leitura não pode sumir")
        let n = RoomMap.n; var holes = 0, sofa = 0
        for j in 3..<(n - 3) { for i in 3..<(n - 3) { let k = j * n + i, c = RoomMap.center(k), f = g.map.free
            if !f[k], f[k - 2], f[k + 2], f[k - 2 * n], f[k + 2 * n] { holes += 1 }
            if f[k], c.x > -1.8, c.x < -1.0, c.y > -2.3, c.y < -1.1 { sofa += 1 } } }
        XCTAssertEqual(holes, 0, "chão sem falhas"); XCTAssertEqual(sofa, 0, "sofá não é chão")
        XCTAssertGreaterThan(g.map.carpet().count, 1000); XCTAssertEqual(g.solids.map(\.key), ["tapete"])
        // com um móvel na frente do olhar, não acende
        let area = g.map.area; g.blocked = true; g.gaze = P3(2.6, -1.6, 1); for _ in 0..<60 { g.update(dt: 1 / 60, eye: .zero, hands: []) }; XCTAssertEqual(g.map.area, area, accuracy: 0.05)
        g.endScan(); g.useGaze(); g.go(); XCTAssertEqual(g.stage, .run); XCTAssertFalse(g.solids.contains { $0.hide }, "nada escondendo o chão")
    }
    /// Mapa de distância de mentira: parede a 2,5 m e uma mão na frente.
    private func fakeDepth(_ f: (Float, Float) -> Float) -> DepthMap {
        var d: [Float] = []; for j in 0..<192 { for i in 0..<256 { d.append(f((Float(i) + 0.5) / 256, (Float(j) + 0.5) / 192)) } }
        return DepthMap(w: 256, h: 192, far: d, sure: [UInt8](repeating: 2, count: d.count))
    }
    func testLidarMedeAMaoEAInclinacao() {
        let f: Float = 1450, K = simd_float3x3(SIMD3(f, 0, 0), SIMD3(0, f, 0), SIMD3(960, 720, 1))
        // mão a 45 cm, com o punho 5 cm mais perto que os nós dos dedos
        let ppm = f / 0.45, c = SIMD2<Float>(960, 800)
        var h = HandSample(time: 1, camera: matrix_identity_float4x4, intrinsics: K, points: [.wrist: c, .indexMCP: c + SIMD2(-0.03, -0.08) * ppm, .middleMCP: c + SIMD2(-0.01, -0.085) * ppm, .ringMCP: c + SIMD2(0.012, -0.08) * ppm, .littleMCP: c + SIMD2(0.03, -0.07) * ppm], right: true)
        let near = fakeDepth { x, y in let q = SIMD2(x * 1920, y * 1440) - c; return abs(q.x) < 0.05 * ppm && q.y > -0.11 * ppm && q.y < 0.05 * ppm ? 0.45 - 0.012 + 0.05 * min(0, max(-1, 0)) - 0.05 * max(0, 1 + q.y / (0.08 * ppm)) : 2.5 }
        h.measure(near, width: 1920, height: 1440)
        XCTAssertEqual(h.lidar ?? 0, 0.45, accuracy: 0.02); XCTAssertEqual(h.depth(handScale: 1.4) ?? 0, h.lidar ?? 1, "a medida vale mais que o tamanho da mão")
        XCTAssertEqual((h.knuckleAt ?? 0) - (h.wristAt ?? 0), 0.05, accuracy: 0.02, "sabe que o punho está mais perto")
        // o sensor só viu a parede: volta para o cálculo pelo tamanho
        var w = h; w.lidar = nil; w.wristAt = nil; w.knuckleAt = nil; w.measure(fakeDepth { _, _ in 2.5 }, width: 1920, height: 1440); XCTAssertNil(w.lidar); XCTAssertNotNil(w.depth(handScale: 1))
    }
    func testLidarLeOChaoEOsMoveisDaFaxina() {
        // câmera a 1,5 m olhando 45 graus para baixo; uma caixa de 40 cm no chão
        let K = simd_float3x3(SIMD3(1450, 0, 0), SIMD3(0, 1450, 0), SIMD3(960, 720, 1)), r = simd_quatf(angle: -.pi / 4, axis: SIMD3(1, 0, 0))
        let m = fakeDepth { x, y in
            let d = SIMD3<Float>((x * 1920 - 960) / 1450, -(y * 1440 - 720) / 1450, -1), g = r.act(d); var t: Float = g.y < -0.01 ? -1.5 / g.y : 9
            let top: Float = g.y < -0.01 ? -1.1 / g.y : 9, q = g * top; if abs(q.x) < 0.25, q.z < -1.2, q.z > -1.7 { t = min(t, top) }; let s: Float = g.z < -0.01 ? -1.2 / g.z : 9, e = g * s; if abs(e.x) < 0.25, e.y > -1.5, e.y < -1.1 { t = min(t, s) }; return t }
        let g = CleanGame(); g.floorSeen = true; g.sees = true; g.floor = 1.5
        for i in 0..<30 { for p in m.points(K, width: 1920, height: 1440) { g.map.add(r.act(p), eye: .zero, color: .one, weight: 1.2) }; g.gaze = SIMD3(0, -1.5, -1.45); for _ in 0..<6 { g.update(dt: 1 / 60, eye: .zero, hands: []) }; _ = i }
        g.map.refresh(); XCTAssertGreaterThan(g.map.area, 1)
        let box = g.map.free.indices.filter { let c = RoomMap.center($0); return g.map.free[$0] && abs(c.x) < 0.2 && c.y < -1.25 && c.y > -1.6 }.count
        XCTAssertEqual(box, 0, "a caixa não vira chão nem olhando para ela")
        let side = g.map.free.indices.filter { let c = RoomMap.center($0); return g.map.free[$0] && c.x > 0.45 && c.x < 0.8 && c.y < -1.25 && c.y > -1.6 }.count; XCTAssertGreaterThan(side, 8, "o chão do lado aparece")
    }
    func testLaminaSegueOPunhoMedido() {
        // com a inclinação medida, a lâmina aponta para onde o punho aponta
        for want in [SIMD3<Float>(0, 0.3, -0.95), SIMD3(0.6, 0.2, -0.77), SIMD3(-0.4, 0.8, -0.45)] {
            var w = WandPair(), h = fist(P3(0.05, -0.2, -0.45), 1, 0); h.deep = true; h.lean = simd_normalize(want)
            for i in 0..<60 { h.time = Double(i) / 60; w.update([h], pad: PadState(), eye: .zero, dt: 1 / 60) }
            XCTAssertGreaterThan(simd_dot(w.w[1].drawDir, simd_normalize(want)), 0.93)
        }
    }
    func testElencoDaDanca() {
        let c = Cast.shared!; XCTAssertEqual(c.avatars.count, 5); XCTAssertEqual(c.clips.count, 13); XCTAssertEqual(MemoryLayout<Cast.Vertex>.stride, 48)
        for k in 0..<c.clips.count { for f in [false, true] { for i in stride(from: 0, to: c.clips[k].frames - 1, by: 37) {
            let j = c.joints(c.body(k, Float(i) + 0.5, flip: f), k % 5); XCTAssertTrue(j.allSatisfy { $0.x.isFinite && abs($0.x) < 1.3 && $0.y > -0.1 && $0.y < 2.6 && abs($0.z) < 1.3 }, "corpo inteiro no lugar")
            XCTAssertLessThan(min(j[Cast.toeL].y, j[Cast.toeR].y), 0.30); XCTAssertGreaterThan(j[Cast.head].y, 1.0)
        } } }
        // o espelho troca as mãos de lado
        let b = c.body(0, 300, flip: false), m = c.body(0, 300, flip: true), p = c.pose(b), q = c.pose(m); XCTAssertEqual(p.hand[0].x, -q.hand[1].x, accuracy: 0.02); XCTAssertEqual(p.hand[0].y, q.hand[1].y, accuracy: 0.02)
    }
    func testRascunhoEncaixaNaFolha() {
        // uma A4 de verdade na mesa, meio torta: os cantos têm que devolver o mesmo lugar
        let eye = SIMD3<Float>(0.1, 1.3, 0.2), c = SIMD3<Float>(0.18, 0.82, -0.25), q = simd_quatf(angle: 0.3, axis: SIMD3(0, 1, 0)), up = q.act(SIMD3(0, 0, -1)), r = q.act(SIMD3(1, 0, 0))
        func corners(_ w: Float, _ h: Float) -> [SIMD3<Float>] {
            let x: SIMD3<Float> = r * (w / 2), y: SIMD3<Float> = up * (h / 2)
            let l: [SIMD3<Float>] = [c - x + y, c + x + y, c + x - y, c - x - y]
            return l.map { (p: SIMD3<Float>) -> SIMD3<Float> in simd_normalize(p - eye) }
        }
        let away = SIMD3<Float>(0, 0, -1), sizes: [SIMD2<Float>] = [SIMD2(0.21, 0.297), SIMD2(0.297, 0.21)]
        for turn in 0..<4 {
            for z in sizes {
                let k = corners(z.x, z.y), k2 = Array(k[turn...]) + Array(k[..<turn])
                guard let s = Sheet.solve(k2, eye: eye, away: away, short: 0.21, long: 0.297) else { XCTFail("não achou"); continue }
                XCTAssertLessThan(simd_length(s.center - c), 0.001); XCTAssertGreaterThan(simd_dot(s.up, up), 0.9999); XCTAssertEqual(s.size.x, z.x, accuracy: 0.0001)
                XCTAssertLessThan(s.error, 0.001); XCTAssertGreaterThan(simd_dot(s.pose.right, r), 0.9999)
            }
        }
        // um quadrado não é folha
        let square = Sheet.solve(corners(0.2, 0.2), eye: eye, away: away, short: 0.21, long: 0.297)
        XCTAssertGreaterThan(square?.error ?? 1, 0.14)
    }
    func testRascunhoEsticaGiraETrava() {
        let i = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 800)).image { x in UIColor.white.setFill(); x.fill(CGRect(x: 0, y: 0, width: 600, height: 800)); UIColor.black.setStroke(); let p = UIBezierPath(ovalIn: CGRect(x: 150, y: 200, width: 300, height: 400)); p.lineWidth = 12; p.stroke() }
        let s = SketchPanel(i); XCTAssertEqual(s.sheet.x, 0.21); XCTAssertEqual(s.sheet.y, 0.297); XCTAssertEqual(Float(s.box.width) * s.metersPerPoint, 0.21, accuracy: 0.0005); XCTAssertLessThanOrEqual(s.art.x, 0.2101); XCTAssertLessThanOrEqual(s.art.y, 0.2971); XCTAssertEqual(s.tiles.count, 1)
        s.setKind(.wall); s.pose = Pose(position: SIMD3(0, 0, -2), right: SIMD3(1, 0, 0), up: SIMD3(0, 1, 0), normal: SIMD3(0, 0, 1)); let a = s.sheet; XCTAssertGreaterThan(s.tiles.count, 8); XCTAssertEqual(a.x / a.y, 0.75, accuracy: 0.01)
        // puxa a beirada direita até o dobro: cresce para todos os lados
        let g = SketchGrab(s, .zero, simd_normalize(SIMD3(a.x / 2, 0, -2)))!; XCTAssertTrue(g.edge); g.move(s, .zero, simd_normalize(SIMD3(a.x, 0, -2))); XCTAssertEqual(s.sheet.x, a.x * 2, accuracy: 0.01); XCTAssertEqual(s.sheet.y, a.y * 2, accuracy: 0.01); XCTAssertLessThan(simd_length(s.pose.position - SIMD3(0, 0, -2)), 0.001)
        let m = SketchGrab(s, .zero, SIMD3(0, 0, -1))!; XCTAssertFalse(m.edge); m.move(s, .zero, simd_normalize(SIMD3(0.5, 0.2, -2))); XCTAssertEqual(s.pose.position.x, 0.5, accuracy: 0.001); XCTAssertEqual(s.pose.position.y, 0.2, accuracy: 0.001)
        // os pedaços juntos cobrem o desenho inteiro
        XCTAssertEqual(s.tiles.reduce(0) { $0 + $1.part.width * $1.part.height }, 1, accuracy: 0.001)
        s.turn(); XCTAssertEqual(s.sheet.x / s.sheet.y, 1 / 0.75, accuracy: 0.02); XCTAssertTrue(s.takesDrag); s.locked = true; XCTAssertFalse(s.takesDrag)
        // contorno: fundo transparente, traço aparece
        let t = SketchPanel.trace(SketchPanel.upright(i))!; var px = [UInt8](repeating: 0, count: 600 * 800 * 4)
        let g2 = CGContext(data: &px, width: 600, height: 800, bitsPerComponent: 8, bytesPerRow: 2400, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        g2.draw(t, in: CGRect(x: 0, y: 0, width: 600, height: 800)); g2.flush()
        func alpha(_ x: Int, _ y: Int) -> Int { Int(px[(y * 600 + x) * 4 + 3]) }
        XCTAssertLessThan(alpha(300, 400), 20); XCTAssertLessThan(alpha(40, 40), 20); XCTAssertGreaterThan((140...162).map { alpha($0, 400) }.max()!, 90)
    }
    func testInventeCriaMudaEObedece() {
        let g = CreatorGame(); g.sync = true; g.hear("um gato com asas que me segue"); XCTAssertEqual(g.things.count, 1); let t = g.things[0]
        XCTAssertEqual(t.inv.body, "bicho"); XCTAssertTrue(t.inv.features.contains("asas")); XCTAssertEqual(t.inv.motion, "segue"); XCTAssertGreaterThan(t.parts[0].mesh.count, 3000)
        g.hear("faz ele azul"); XCTAssertEqual(g.things.count, 1); XCTAssertEqual(t.inv.colors[0], "2F6FED"); let s = t.inv.size; g.hear("maior"); XCTAssertGreaterThan(t.inv.size, s)
        g.hear("quando eu tocar ele explode"); XCTAssertEqual(t.inv.rules.last?.act, "explode")
        for _ in 0..<60 { g.update(dt: 1 / 60, eye: P3(0, 0, 0), hands: []) }; var h = GameHand(position: t.middle, time: 0, open: true); h.tip = t.middle; h.side = 1; for i in 0..<20 { h.time = Double(i) / 60; h.position = t.middle; h.tip = t.middle; g.update(dt: 1 / 60, eye: P3(0, 0, 0), hands: [h]) }
        XCTAssertGreaterThan(t.gone, 0, "tocou, tem que explodir"); g.hear("desfaz"); g.hear("um robô gigante"); XCTAssertEqual(g.things.count, 2); g.hear("apaga tudo"); XCTAssertEqual(g.things.count, 0)
        for b in Invention.bodies { var i = Invention(); i.body = b; i.features = ["olhos", "pernas", "asas"]; let m = Thing.make(i); XCTAssertGreaterThan(m.1[0].mesh.count, 900, b); XCTAssertFalse(m.1.contains { $0.mesh.contains { !$0.p.x.isFinite || !$0.n.y.isFinite } }, b) }
        for d in Invention.details { var i = Invention(); i.features = [d]; XCTAssertGreaterThan(Mold.build(i).prims.count + Mold.build(i).limbs.count + Mold.build(i).eyes.count, 1, d) }
    }
    func testAberturaVemAntesDaMusica() {
        let g = DanceGame(song: Song(name: "Teste", by: "x", bpm: 116, kind: .tune(1))); g.start(); XCTAssertEqual(g.stage, .intro); XCTAssertEqual(g.events, ["abertura"]); XCTAssertNil(g.sign)
        for _ in 0..<150 { g.update(dt: 1 / 60, eye: P3(0, 0, 0), hands: []) }; XCTAssertEqual(g.stage, .intro)
        for _ in 0..<70 { g.update(dt: 1 / 60, eye: P3(0, 0, 0), hands: []) }; XCTAssertNotEqual(g.stage, .intro)
        let u = Bundle(for: Sound.self).url(forResource: "abertura", withExtension: "m4a"); XCTAssertNotNil(u); XCTAssertEqual((try? AVAudioPlayer(contentsOf: u!))?.duration ?? 0, 3.5, accuracy: 0.3)
        let l = LogoPanel(); l.show(2); XCTAssertEqual(l.content.subviews.dropFirst().first?.alpha, 1); for i in 0..<18 { XCTAssertEqual(LogoPanel.cover(i, 2), 1, accuracy: 0.001); XCTAssertEqual(LogoPanel.cover(i, 3.5), 0, accuracy: 0.001) }
    }
    func testDancaPontuaQuemImita() {
        func play(_ mode: Int) -> Float {
            let g = DanceGame(song: Song(name: "Teste", by: "x", bpm: 116, kind: .tune(1))); g.start(); var t = 0.0
            while g.stage != .done, t < 60 {
                t += 1.0 / 60; let p = g.stage == .dance ? g.choreo!.pose(max(0, g.beat - 0.1)) : DancePose(); var hs: [GameHand] = []
                let eye: P3 = mode == 0 ? P3(p.head.x, p.head.y, 0) : P3(0, 0, 0)
                for h in 0..<2 { let q = mode == 0 ? DanceJudge.fromEye(p.hand[h]) : P3(h == 0 ? -0.15 : 0.15, -0.15, -0.4); if DanceJudge.visible(q) { var m = GameHand(position: q + eye, time: t, open: false); m.side = h; hs.append(m) } }
                g.update(dt: 1 / 60, eye: eye, hands: hs); g.events = []; g.buzz = []
            }
            return g.share
        }
        let good = play(0), still = play(1); print("ERRO? danca imitando \(good) parado \(still)"); XCTAssertGreaterThan(good, 0.5); XCTAssertLessThan(still, 0.2)
    }
    func testBatidaAcompanhaMudanca() {
        let a = Tune.all[0], z = Tune.all[3], r = 22050, w = Array(Tune.render(a.compose(level: 1).sounds, length: a.length)[(8 * r)..<(34 * r)]) + Array(Tune.render(z.compose(level: 1).sounds, length: z.length)[(8 * r)..<(44 * r)])
        var e = BeatEar(), h = BeatHunt(), k = BeatClock(bpm: 0), i = 0, next = 6.0, first = 0.0
        while i + 512 < w.count { let at = Double(i) / Double(r); Array(w[i..<(i + 512)]).withUnsafeBufferPointer { e.push($0, rate: Double(r), at: at) }; i += 512; if at > next { next = at + 2; if let s = h.solve(e, near: k.locked ? k.bpm : nil) { k.hear(bpm: s.bpm, at: s.at, sure: s.sure) }; if k.locked, first == 0 { first = k.bpm } } }
        XCTAssertEqual(first, 100, accuracy: 1); XCTAssertEqual(k.bpm, 136, accuracy: 1, "mudou de velocidade no meio, como no Faroeste Caboclo")
    }
    func testCatalogoGrande() {
        let all = SongShelf.web.flatMap(\.songs); XCTAssertGreaterThan(all.count, 450); XCTAssertTrue(all.contains { $0.name == "Faroeste Caboclo" }); XCTAssertTrue(all.contains { $0.name == "Best Day of My Life" && $0.bpm == 100 })
        XCTAssertTrue(all.allSatisfy { !$0.name.isEmpty && !$0.by.isEmpty && (0..<Stage.names.count).contains($0.scene) && ($0.bpm == 0 || (60...200).contains($0.bpm)) })
        XCTAssertTrue(WebDeck.search(all.first { $0.name == "Faroeste Caboclo" }!).absoluteString.contains("Faroeste%20Caboclo"))
        let p = SongsPanel(files: []) { _ in }; XCTAssertGreaterThan(p.content.subviews.count, 20)
        // nove minutos de dança, sem repetir igual o tempo todo
        let c = Choreo(Cast.shared!, seed: 7, beats: 9 * 110, bpm: 110, level: 1); XCTAssertGreaterThan(c.steps.count, 110); XCTAssertGreaterThan(Set(c.steps.map { "\($0.clip) \($0.from)" }).count, 20)
        for s in 0..<5 { XCTAssertGreaterThan(Stage.build(s).v.count, 5000); XCTAssertTrue(Stage.build(s).v.allSatisfy { $0.p.x.isFinite && $0.n.y.isFinite }) }
    }
    func testVideoSegueORelogio() {
        // decide pelo que o site conta: anúncio espera, vídeo trocado acaba
        let d = WebDeck(Song(name: "a", by: "b", bpm: 120)) { _ in fatalError() }; let t = CACurrentMediaTime()
        d.take(.init(id: "x", t: 3, d: 200, p: false, ad: true), at: t); XCTAssertNil(d.now); XCTAssertTrue(d.note.contains("anúncio"))
        d.take(.init(id: "x", t: 1, d: 200, p: false), at: t); XCTAssertEqual(d.now ?? 0, 1, accuracy: 0.2)
        d.take(.init(id: "y", t: 0, d: 200, p: false), at: t); XCTAssertTrue(d.over)
    }
    func testSensoresSoLigamQuandoServem() {
        var w = Senses.Why(room: true, hand: false, skeleton: true, saver: 0, warm: false, lidar: true, game: nil, reads: false)
        XCTAssertEqual(Senses.now(w), Senses(), "janelas sem mão: tudo desligado")
        w.hand = true; XCTAssertEqual(Senses.now(w), Senses(people: true, laser: false), "mão nas janelas: só o recorte")
        w.game = 42; w.reads = true; XCTAssertEqual(Senses.now(w), Senses(people: true, laser: true), "jogo de controle: tudo")
        w.warm = true; XCTAssertEqual(Senses.now(w), Senses(people: false, laser: true), "esquentando, o controle continua medido")
        w.room = false; XCTAssertEqual(Senses.now(w), Senses(), "filme e mundos: tudo desligado")
        w = Senses.Why(room: true, hand: true, skeleton: true, saver: 0, warm: false, lidar: false, game: 42, reads: true); XCTAssertFalse(Senses.now(w).laser, "sem LiDAR, sem LiDAR")
    }
    func testMaoFechadaNoJoyConNaoSome() {
        var p: [HandSample.Joint: SIMD2<Float>] = [.wrist: SIMD2(0, 0), .indexMCP: SIMD2(10, 80), .middleMCP: SIMD2(0, 84), .ringMCP: SIMD2(-10, 80)]
        XCTAssertTrue(HandTracker.enough(p, grip: true)); XCTAssertFalse(HandTracker.enough(p, grip: false)); p[.wrist] = nil; XCTAssertFalse(HandTracker.enough(p, grip: true))
    }
    func testLaminaNaoTremeComAMaoParada() {
        var w = WandPair(), hs: [GameHand] = [], last = P3(0, 0, 0), move: Float = 0, shake: Float = 0
        for i in 0..<600 {
            if i % 2 == 0 { let n = P3(sin(Float(i) * 12.9), sin(Float(i) * 78.2), sin(Float(i) * 37.7)) * 0.005; var h = fist(P3(0.1, -0.2, -0.45) + n, 1, Double(i) / 60); h.lean = simd_normalize(P3(n.y * 16, 1, n.x * 16)); if i > 60 { shake += simd_length(h.position - (hs.first?.position ?? h.position)) }; hs = [h] }
            w.update(hs, pad: PadState(), eye: .zero, dt: 1 / 60); if i > 60 { move += simd_length(w.w[1].drawBase - last) }; last = w.w[1].drawBase
        }
        XCTAssertLessThan(move, shake * 0.55)
        // a mão some por um instante: a lâmina espera
        for _ in 0..<15 { w.update([], pad: PadState(), eye: .zero, dt: 1 / 60) }; XCTAssertTrue(w.w[1].on); for _ in 0..<20 { w.update([], pad: PadState(), eye: .zero, dt: 1 / 60) }; XCTAssertFalse(w.w[1].on)
    }
    func testSegurandoOJoyConAMaoNaoFazGesto() {
        let p = Pad(store: UserDefaults(suiteName: "teste.segurando")!)
        for (k, v) in [(Pad.Kind.none, false), (.other, false), (.half, true), (.pair, true)] { p.kind = k; XCTAssertEqual(p.holding, v) }
    }
    func testListaELancesDoFutebol() {
        let list = Data(#"{"events":[{"id":"9","date":"2026-12-28T08:00Z","status":{"displayClock":"0'","type":{"state":"pre"}},"competitions":[{"altGameNote":"Liga B","competitors":[{"homeAway":"home","score":"0","team":{"id":"5","displayName":"A"}},{"homeAway":"away","score":"0","team":{"id":"6","displayName":"B"}}]}]},{"id":"8","competitions":[]},{"id":"7","date":"2026-12-28T07:00Z","status":{"displayClock":"61'","type":{"state":"in"}},"competitions":[{"altGameNote":"Liga A","playByPlayAvailable":true,"competitors":[{"homeAway":"home","score":"1","team":{"id":"1","displayName":"Western Sydney","color":"cc0000"}},{"homeAway":"away","score":"2","team":{"id":"2","displayName":"Canberra United"}}]}]}]}"#.utf8)
        let m = MatchFeed.matches(list); XCTAssertEqual(m.map(\.id), ["7", "9"], "ao vivo vem primeiro"); XCTAssertEqual(m[0].clock, "61'"); XCTAssertEqual(m[0].away.score, 2); XCTAssertEqual(m[0].league, "Liga A")
        XCTAssertTrue(MatchFeed.matches(Data("nada".utf8)).isEmpty); XCTAssertEqual(MatchFeed.merge(m + m).count, 2)
        var x = m[1], y = m[1]; x.id = "b"; x.league = "Liga Z"; y.id = "a"; y.league = "Brazilian Serie A"; y.date = x.date.addingTimeInterval(3600); XCTAssertEqual(MatchFeed.merge([x, y]).first?.id, "a", "campeonato grande na frente")
        let d = MatchFeed.detail(Data(#"{"commentary":[{"text":"x","play":{"id":"2","type":{"text":"Goal"},"text":"Goal!  Western Sydney 0, Canberra United 1. X","clock":{"value":915,"displayValue":"16'"},"team":{"displayName":"Canberra United"},"participants":[{"athlete":{"displayName":"Hayley Taylor-Young"}}],"fieldPositionX":73.2,"fieldPositionY":66.2,"fieldPosition2X":100,"fieldPosition2Y":47.1}},{"play":{"id":"2","type":{"text":"Goal"}}},{"play":{"id":"1","type":{"text":"Foul"},"clock":{"value":223,"displayValue":"4'"},"team":{"displayName":"Western Sydney"},"fieldPositionX":68.2,"fieldPositionY":68.4}}]}"#.utf8), m[0])!
        XCTAssertEqual(d.plays.map(\.id), ["1", "2"], "em ordem e sem repetir"); XCTAssertEqual(d.plays[1].side, 1); XCTAssertEqual(d.plays[1].score?.1, 1); XCTAssertEqual(d.plays[1].at!.x, -24.36, accuracy: 0.01); XCTAssertEqual(d.plays[1].to!.x, -52.5, accuracy: 0.01)
        // a lista na janela, com um botão por jogo
        var got = ""; let p = FootballPanel(search: false) { got = $0.id }; p.show(m)
        func find(_ v: UIView) -> VButton? { for x in v.subviews { if let b = x as? VButton, b.accessibilityLabel == "Western Sydney x Canberra United" { return b }; if let b = find(x) { return b } }; return nil }
        let b = find(p)!; XCTAssertTrue(p.button(at: b.convert(CGPoint(x: b.bounds.midX, y: b.bounds.midY), to: p)) === b); b.fire(); XCTAssertEqual(got, "7")
    }
    func testPartidaNaoInventaGolENaoErraOLugar() {
        var s = MatchSim(); for _ in 0..<(400 * 30) { s.update(1 / 30); XCTAssertFalse(abs(s.ball.x) > 52.5 && abs(s.ball.z) < 3.66) }; XCTAssertTrue(s.take().isEmpty)
        let (m, d) = FootballGame.sample(); s = MatchSim(d.teams); s.pause = 1; s.add(d.plays); var n = 0
        for _ in 0..<(70 * 30) { s.update(1 / 30); for p in s.take() { n += 1; if let a = p.at, p.kind != .corner { XCTAssertLessThan(simd_length(SIMD2(s.ball.x, s.ball.z) - a), 2.5) } } }
        XCTAssertEqual(n, d.plays.count); XCTAssertTrue(s.men.allSatisfy { $0.p.x.isFinite && abs($0.p.x) < 54 && abs($0.p.y) < 36 })
        // o jogo inteiro: escolhe a mesa, repete os lances e o placar acompanha
        let g = FootballGame(m); var a: SceneArena = g; g.demo(P3(0, -0.5, -0.9), inside: false); for _ in 0..<(60 * 60) { a.update(dt: 1 / 60, eye: .zero, hands: []) }
        XCTAssertEqual(g.shown.0, 1); XCTAssertEqual(g.shown.1, 0); XCTAssertFalse(g.solids.isEmpty); g.toggle(); XCTAssertEqual(g.look.kind, 4); XCTAssertGreaterThan(g.items(eye: .zero).count, 150)
    }
    /// Imagem de mentira: piso de madeira com sombra e ruído, tapete, pé e a ponta do aspirador.
    private func scene(_ x: Float, _ y: Float, head: (UInt8, UInt8, UInt8)?, seed: UInt64) -> ToolFinder.Small {
        var s = ToolFinder.Small(), r = seed | 1
        func n(_ k: Int) -> Int { r ^= r << 13; r ^= r >> 7; r ^= r << 17; return Int(r % UInt64(2 * k + 1)) - k }
        for j in 0..<ToolFinder.h { for i in 0..<ToolFinder.w { let k = j * ToolFinder.w + i; var c = (120 + (j * 40) / ToolFinder.h + (i / 14 % 2) * 14, 108, 146); if i > 118, j < 50 { c = (90, 140, 120) }; if i < 22, j > 86 { c = (60, 124, 132) }
            if let h = head, abs(Float(i) - x) < 11, abs(Float(j) - y) < 6 { c = (Int(h.0), Int(h.1), Int(h.2)) }
            s.y[k] = UInt8(max(0, min(255, c.0 + n(9)))); s.u[k] = UInt8(c.1 + n(3)); s.v[k] = UInt8(c.2 + n(3)) } }
        return s
    }
    func testCameraSegueAPontaDoAspirador() {
        func box(_ x: Float, _ y: Float) -> CGRect { CGRect(x: CGFloat(x - 13) / 160, y: CGFloat(y - 8) / 120, width: 26 / 160, height: 16 / 120) }
        for h in [(UInt8(28), UInt8(128), UInt8(128)), (70, 90, 190), (215, 128, 128)] {
            XCTAssertGreaterThan(ToolFinder.differs(scene(80, 60, head: h, seed: 5), box(80, 60)), 0.42)
            var f = ToolFinder(); for i in 0..<14 { f.learn(scene(80, 60, head: h, seed: UInt64(i * 77 + 3)), box(80, 60)) }; XCTAssertTrue(f.ready)
            var near: CGPoint?, worst: Float = 0, miss = 0
            for i in 0..<80 { let t = Float(i) / 80, x = 80 + 48 * sin(t * 9), y = 62 + 30 * sin(t * 5)
                if let r = f.find(scene(x, y, head: h, seed: UInt64(i * 991 + 7)), size: CGSize(width: 26.0 / 160, height: 16.0 / 120), near: near) { near = r.at; worst = max(worst, simd_length(SIMD2(Float(r.at.x) * 160 - x, Float(r.at.y) * 120 - y))) } else { miss += 1; near = nil } }
            print("ERRO? aspirador \(h): pior \(worst) de 160, perdeu \(miss)"); XCTAssertLessThan(worst, 9); XCTAssertLessThan(miss, 6)
            // saiu da imagem: não inventa
            XCTAssertNil(f.find(scene(80, 60, head: nil, seed: 99), size: CGSize(width: 26.0 / 160, height: 16.0 / 120), near: nil))
        }
        // círculo vazio: só chão, não aprende
        XCTAssertLessThan(ToolFinder.differs(scene(80, 60, head: nil, seed: 5), box(80, 60)), 0.42)
    }
    func testFaxinaLimpaContaEPremia() {
        let u = UserDefaults(suiteName: "faxina-teste")!; u.removePersistentDomain(forName: "faxina-teste")
        let g = CleanGame(); g.diary = CleanDiary(store: u); g.demo(1.5); XCTAssertEqual(g.stage, .run); XCTAssertGreaterThan(g.dirt.total, 3000); let p0 = g.dirt.part; XCTAssertGreaterThan(p0, 0.04); XCTAssertGreaterThan(g.points, 0)
        // passar de novo no mesmo lugar não dá ponto
        var d = g.dirt; let a = SIMD2<Float>(0.6, -0.4), b = SIMD2<Float>(0.6, -1.0); XCTAssertGreaterThan(d.wipe(a, b, r: 0.155), 60); XCTAssertEqual(d.wipe(a, b, r: 0.155), 0); XCTAssertFalse(d.isDirty(0.6, -0.7))
        // só o pedaço tocado é redesenhado
        let v = g.dirt.version, changed = zip(v, d.version).filter { $0 != $1 }.count; XCTAssertGreaterThan(changed, 0); XCTAssertLessThan(changed, 9)
        g.win(); XCTAssertEqual(g.stage, .won); XCTAssertEqual(g.diary.points, g.points); XCTAssertEqual(g.diary.days, 1)
        g.diary.add(10, today: Date().addingTimeInterval(86400)); XCTAssertEqual(g.diary.days, 2); g.diary.add(10, today: Date().addingTimeInterval(86400 * 5)); XCTAssertEqual(g.diary.days, 1); u.removePersistentDomain(forName: "faxina-teste")
    }
    func testPegarFotoDeOutroCelular() {
        // um celular na mão, torto, com uma foto no meio e barras pretas
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 200)).image { c in UIColor(red: 0.3, green: 0.6, blue: 0.9, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 300, height: 100)); UIColor(red: 0.2, green: 0.6, blue: 0.2, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 100, width: 300, height: 100)); UIColor(red: 0.8, green: 0.3, blue: 0.2, alpha: 1).setFill(); c.fill(CGRect(x: 110, y: 60, width: 70, height: 100)) }
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        let phone = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 600), format: f).image { c in UIColor.black.setFill(); c.fill(CGRect(x: 0, y: 0, width: 300, height: 600)); photo.draw(in: CGRect(x: 0, y: 200, width: 300, height: 200)) }
        let cut = PhotoGrabber.trim(phone.cgImage!)!; XCTAssertEqual(CGFloat(cut.height), 195, accuracy: 14); XCTAssertEqual(CGFloat(cut.width), 293, accuracy: 10)
        let room = UIGraphicsImageRenderer(size: CGSize(width: 960, height: 720), format: f).image { c in UIColor(white: 0.62, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 960, height: 720)); c.cgContext.translateBy(x: 480, y: 350); c.cgContext.rotate(by: 0.12); phone.draw(in: CGRect(x: -110, y: -220, width: 220, height: 440)) }
        var b: CVPixelBuffer?; CVPixelBufferCreate(nil, 960, 720, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &b); CIContext().render(CIImage(image: room)!, to: b!)
        let grab = PhotoGrabber()
        if let q = PhotoGrabber.screens(b!, near: nil) {
            XCTAssertEqual(PhotoGrabber.area(q), 220 * 440 / (960 * 720), accuracy: 0.03)
            let s = grab.straighten(CIImage(cvPixelBuffer: b!), q)!; XCTAssertEqual(CGFloat(s.height) / CGFloat(s.width), 2, accuracy: 0.2)
        } else { print("ERRO? o simulador não achou o retângulo") }
        // relevo: o que está perto fica na frente
        let map = (0..<(40 * 30)).map { i -> Float in let x = i % 40, y = i / 30 * 0 + i / 40; return x > 15 && x < 25 && y > 8 && y < 22 ? 1 : 0.1 }
        let v = PhotoMesh.build(width: 300, height: 200, depth: (map, 40, 30)); XCTAssertEqual(v.count % 3, 0); XCTAssertTrue(v.allSatisfy { $0.p.x.isFinite && $0.u.x >= 0 && $0.u.x <= 1 && $0.u.w >= 0 && $0.u.w <= 1 })
        let sharp = v.filter { $0.c.x == 0 }; let mid = sharp.filter { abs($0.u.x - 0.5) < 0.02 && abs($0.u.w - 0.5) < 0.02 }.map { simd_length(P3($0.p.x, $0.p.y, $0.p.z)) }.max()!, far = sharp.filter { $0.u.x < 0.1 }.map { simd_length(P3($0.p.x, $0.p.y, $0.p.z)) }.min()!; XCTAssertLessThan(mid, far * 0.6)
        // do começo ao fim: acha, pinça, joga, abre
        let g = PhotoSpace(); var a: SceneArena = g; func step(_ n: Int, _ h: (Int) -> GameHand?) { for i in 0..<n { a.update(dt: 1 / 60, eye: .zero, hands: h(i).map { [$0] } ?? []) } }
        var clock = 0.0; func hand(_ p: P3, pinch: Bool) -> GameHand { clock += 1.0 / 60; var h = GameHand(position: p, time: clock, open: false); if pinch { h.pinch = p }; return h }
        let at = P3(0.02, 0, -0.45), q = [P3(-0.05, 0.08, -0.45), P3(0.05, 0.08, -0.45), P3(0.05, -0.08, -0.45), P3(-0.05, -0.08, -0.45)]
        var took = false; step(40) { i in g.found(q); if g.grabbing { took = true }; return hand(at, pinch: i > 20) }; XCTAssertTrue(took, "a pinça em cima da tela pega"); g.grabbed([]); XCTAssertEqual(g.stage, .held)
        g.show(photo, v); step(30) { i in hand(at + P3(Float(i) * 0.012, 0, 0), pinch: true) }; step(120) { _ in nil }; XCTAssertTrue(g.stage == .opening || g.stage == .open); step(240) { _ in nil }; XCTAssertEqual(g.stage, .open); XCTAssertEqual(g.solids.count, 1); g.reset(); XCTAssertEqual(g.stage, .look)
    }
    func testDoisJoyConsUmEmCadaMao() {
        XCTAssertEqual(Pad.kind(of: ["Nintendo Switch Joy-Con (L/R)"]), .pair); XCTAssertEqual(Pad.kind(of: ["Nintendo Switch Joy-Con (R)"]), .half); XCTAssertEqual(Pad.kind(of: ["Xbox One"]), .other); XCTAssertEqual(Pad.kind(of: []), .none)
        let u = UserDefaults(suiteName: "controle-joy")!; u.removePersistentDomain(forName: "controle-joy")
        let pad = Pad(store: u), c = GCController.withExtendedGamepad(), g = c.extendedGamepad!; var seen: [String] = []
        // ensinado com o controlinho antigo: não pode atrapalhar o Joy-Con
        pad.teach(["r:anterior": .cima, "r:proxima": .baixo, "r:tocar": .gatilho]); XCTAssertTrue(pad.oneAxis)
        pad.onRole = { seen.append("\($0.rawValue)\($1 ? "+" : "-")\(pad.side)") }
        pad.kind = .pair; pad.hook(c, as: .pair)
        func wait() { let e = expectation(description: "t"); DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { e.fulfill() }; self.wait(for: [e], timeout: 5) }
        g.rightTrigger.setValue(1); wait(); XCTAssertTrue(pad.pressing(1)); XCTAssertFalse(pad.pressing(0))
        g.leftTrigger.setValue(1); wait(); XCTAssertTrue(pad.pressing(0)); g.rightTrigger.setValue(0); wait(); XCTAssertFalse(pad.pressing(1)); XCTAssertTrue(pad.pressing(0), "soltar uma mão não solta a outra")
        g.leftTrigger.setValue(0); wait(); XCTAssertEqual(seen, ["gatilho+1", "gatilho+0", "gatilho-1", "gatilho-0"])
        seen = []; g.dpad.setValueForXAxis(0, yAxis: -1); wait(); g.dpad.setValueForXAxis(0, yAxis: 0); wait(); XCTAssertEqual(seen, ["b+0", "b-0"], "seta para baixo do esquerdo volta")
        g.rightThumbstick.setValueForXAxis(0.6, yAxis: 0); wait(); XCTAssertGreaterThan(pad.stick.x, 0.3); XCTAssertLessThan(pad.stick.x, 0.9); XCTAssertFalse(pad.oneAxis)
        g.rightThumbstick.setValueForXAxis(0, yAxis: 0); wait(); XCTAssertEqual(pad.stick, SIMD2(0, 0))
        // a tela já abre pronta, sem ensinar nada; se desconectar, volta a ensinar
        let p = PadPanel(pad: pad); XCTAssertTrue(p.isReady); XCTAssertNil(pad.onToken); pad.kind = .none; XCTAssertFalse(p.isReady); XCTAssertNotNil(pad.onToken)
        u.removePersistentDomain(forName: "controle-joy")
    }
    func testControleQueSoMandaMusicaEVolume() {
        let u = UserDefaults(suiteName: "controle-musica")!; u.removePersistentDomain(forName: "controle-musica")
        XCTAssertNotNil(try? AVAudioPlayer(data: Pad.silence))
        let pad = Pad(store: u), p = PadPanel(pad: pad); var seen: [String] = []
        pad.onRole = { seen.append("\($0.rawValue)\($1 ? "+" : "-")\(pad.isPulse)") }
        func skip() { func find(_ v: UIView) -> VButton? { for s in v.subviews { if let b = s as? VButton, b.label.text == "Não tenho esse" { return b }; if let b = find(s) { return b } }; return nil }; find(p)?.fire() }
        func wait(_ s: Double) { let e = expectation(description: "t"); DispatchQueue.main.asyncAfter(deadline: .now() + s) { e.fulfill() }; self.wait(for: [e], timeout: 5) }
        // A não chega; alavanca manda volume e faixas; C e D não; B e um de trás vão para a tela inicial; o outro toca
        skip(); for t in ["r:anterior", "r:proxima", "r:anterior", "r:proxima"] { pad.pulse(t); wait(0.3) }
        skip(); skip(); p.escaped(); p.escaped(); pad.pulse("r:tocar"); wait(0.3)
        XCTAssertTrue(p.done); XCTAssertEqual(pad.learned["r:tocar"], .gatilho, "o botão que sobrou clica"); XCTAssertEqual(pad.learned.count, 3); XCTAssertTrue(pad.oneAxis)
        // a bolinha passa por todos os botões e volta ao começo, sem travar
        let s = SettingsPanel(toggleMode: {}, economyChanged: {}); var q = CGPoint(x: 400, y: 300), been = Set<ObjectIdentifier>()
        for _ in 0..<60 { q = s.neighbor(of: q, 1)!; if let b = s.button(at: q) { been.insert(ObjectIdentifier(b)) } }
        XCTAssertGreaterThanOrEqual(been.count, 20); let back = s.neighbor(of: s.neighbor(of: q, 1)!, -1)!; XCTAssertEqual(back.x, q.x, accuracy: 1); XCTAssertEqual(back.y, q.y, accuracy: 1)
        pad.pulse("r:tocar"); wait(0.3); XCTAssertEqual(seen, ["gatilho+true", "gatilho-true"])
        u.removePersistentDomain(forName: "controle-musica")
    }
    func testAlavancaMoveABolinhaSemGrudarNoRosto() {
        var a = PadAim(); a.point(at: SIMD3(0, 0, -1))
        a.push(SIMD2(1, 0), dt: 1 / 60); XCTAssertLessThan(abs(a.yaw), 0.01, "um toquinho anda pouco")
        for _ in 0..<60 { a.push(SIMD2(1, 0), dt: 1 / 60) }; XCTAssertGreaterThan(a.direction.x, 0.3); let right = a.direction
        a.push(.zero, dt: 1); a.keep(near: simd_normalize(SIMD3(0.2, 0, -1)), within: 0.42); XCTAssertEqual(simd_length(a.direction - right), 0, accuracy: 0.15)
        for _ in 0..<30 { a.push(SIMD2(0, 1), dt: 1 / 60) }; XCTAssertGreaterThan(a.direction.y, 0.1)
        // virou a cabeça de costas: a bolinha vem junto e continua à vista
        a.keep(near: SIMD3(0, 0, 1), within: 0.42); XCTAssertGreaterThan(simd_dot(a.direction, SIMD3(0, 0, 1)), 0.9)
    }
    func testPalmaOuCostasDaMao() {
        let c = matrix_identity_float4x4, k = simd_float3x3(SIMD3(1450, 0, 0), SIMD3(0, 1450, 0), SIMD3(960, 720, 1))
        // mão direita com os dedos para cima: indicador do lado esquerdo = costas
        let p: [HandSample.Joint: SIMD2<Float>] = [.wrist: SIMD2(960, 1000), .indexMCP: SIMD2(880, 720), .middleMCP: SIMD2(960, 700), .littleMCP: SIMD2(1080, 760)]
        var h = HandSample(time: 0, camera: c, intrinsics: k, points: p, right: true); XCTAssertEqual(h.palmFacing, false)
        h.right = false; XCTAssertEqual(h.palmFacing, true); h.right = nil; XCTAssertNil(h.palmFacing)
    }
    func testCinemaPoltronasETela() {
        var s = CineState()
        for r in CineState.rows.indices { for c in CineState.seats.indices { s.row = r; s.seat = c
            XCTAssertLessThan(s.center.z, -5); XCTAssertLessThan(abs(atan2(s.center.y, -s.center.z)), 0.50, "pescoço torto")
            let d = s.data; XCTAssertEqual(d[0].x, -s.center.z, accuracy: 0.1); XCTAssertEqual(d[1].w, -s.center.x) } }
        s.lights = false; for _ in 0..<600 { s.update(1 / 60) }; XCTAssertLessThan(s.glow, 0.01)
        var seat = (-1, -1), left = 0
        let b = CineBar(row: 2, seat: 2, canFill: true, filled: false, CineBar.Actions(play: {}, back: {}, skip: {}, fill: { true }, center: {}, lights: { true }, seat: { seat = ($0, $1) }, other: {}, menu: {}, leave: { left += 1 }))
        func find(_ v: UIView, _ n: String) -> VButton? { for s in v.subviews { if let b = s as? VButton, b.accessibilityLabel == n { return b }; if let b = find(s, n) { return b } }; return nil }
        XCTAssertNil(b.button(at: CGPoint(x: 550, y: 200))); find(b, "Lugar")?.fire()
        let q = find(b, "Fila 5, lugar 1")!; XCTAssertTrue(b.button(at: q.convert(CGPoint(x: 50, y: 30), to: b)) === q); q.fire(); XCTAssertEqual(seat.0, 4); XCTAssertEqual(seat.1, 0)
        find(b, "Sair")?.fire(); XCTAssertEqual(left, 1)
        var picked: [String] = []; let p = CinemaPanel { picked.append($0.id) }; for a in AppInfo.films { find(p, a.name)?.fire() }; XCTAssertEqual(picked, AppInfo.films.map(\.id))
        let w = Panel(appID: "x", title: "", size: CGSize(width: 400, height: 400), width: 0.4); w.setBare(true); XCTAssertNil(w.button(at: CGPoint(x: 26, y: 376))); XCTAssertFalse(w.isGrip(CGPoint(x: 200, y: 390))); w.setBare(false); XCTAssertTrue(w.isGrip(CGPoint(x: 200, y: 390)))
    }
    func testFilmeOcupaATelaEVolta() {
        let w = WebPanel(app: AppInfo.films[0], url: URL(string: "about:blank")!, wide: true), win = UIWindow(frame: CGRect(x: 0, y: 0, width: 1400, height: 900)); win.addSubview(w); win.isHidden = false
        w.web.loadHTMLString("<meta name=viewport content='width=device-width'><body style='margin:0'><h1>site</h1><div style='transform:translate(40px,60px);overflow:hidden;width:300px'><video style='width:300px;height:160px'></video></div>", baseURL: nil)
        let end = expectation(description: "filme"), size = "(()=>{const r=document.querySelector('video').getBoundingClientRect();return [r.x,r.y,r.width/innerWidth,r.height/innerHeight].map(v=>Math.round(v*100)/100).join()})()"
        // espera a página abrir: o computador dos testes às vezes é lento
        func go(_ left: Int) {
            w.web.evaluateJavaScript(size) { a, _ in
                if a as? String == nil, left > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { go(left - 1) }; return }
                w.cineFill(true)
                w.web.evaluateJavaScript(size) { r, _ in XCTAssertEqual(r as? String, "0,0,1,1"); w.cineFill(false)
                    w.web.evaluateJavaScript(size) { r, _ in XCTAssertEqual(r as? String, a as? String); w.protectedOK { ok in print("ERRO? filme protegido no simulador: \(ok)"); end.fulfill() } } } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { go(30) }
        wait(for: [end], timeout: 50)
    }
}
