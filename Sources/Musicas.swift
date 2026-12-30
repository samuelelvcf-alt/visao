import AVFoundation
import UIKit
import WebKit

/// Batidas já achadas, guardadas por música.
enum BeatBook {
    static func get(_ k: String) -> (bpm: Double, one: Double)? { (UserDefaults.standard.array(forKey: "batida.\(k)") as? [Double]).flatMap { $0.count == 2 ? ($0[0], $0[1]) : nil } }
    static func set(_ k: String, _ bpm: Double, _ one: Double) { UserDefaults.standard.set([bpm, one], forKey: "batida.\(k)") }
}

/// A gravação de verdade, tocando na janela do YouTube. O site fica como é, com os anúncios dele.
final class WebDeck: Deck {
    struct State: Decodable, Equatable { var id = "", t = -1.0, d = 0.0, p = true, ad = false, e = false, list = false }
    private let song: Song, open: (URL) -> WebPanel
    private(set) weak var panel: WebPanel?
    private var timer: Timer?, state = State(), at = 0.0, video = "", held = false, tries = 0, filled = false, since = 0.0, asking = false, moved = -9.0
    private(set) var over = false
    init(_ s: Song, open: @escaping (URL) -> WebPanel) { song = s; self.open = open }

    static func search(_ s: Song) -> URL {
        var c = URLComponents(string: "https://m.youtube.com/results")!
        guard s.kind != .search else { return URL(string: "https://m.youtube.com")! }
        c.queryItems = [URLQueryItem(name: "search_query", value: "\(s.by) \(s.name) official audio")]; return c.url!
    }
    /// pick: na lista de resultados, abre o primeiro vídeo que não é anúncio.
    static func look(pick: Bool) -> String { """
    (()=>{ const u=new URL(location.href), list=u.pathname.indexOf('/results')===0;
      if(list && \(pick) && !(window.__visionFoi>Date.now()-4000)){ const l=[...document.querySelectorAll('a[href*="/watch?v="]')].filter(a=>{const r=a.getBoundingClientRect(); return r.width>60&&r.height>30&&!a.closest('ytm-promoted-video-renderer,ytm-promoted-sparkles-web-renderer,ytm-promoted-sparkles-text-search-renderer,ytm-ad-slot-renderer,ytm-companion-ad-renderer');}); if(l.length){ window.__visionFoi=Date.now(); l[0].click(); } }
      const vs=[...document.querySelectorAll('video')].map(v=>{const r=v.getBoundingClientRect();return [r.width*r.height+(v.paused?0:1e7),v]}).sort((a,b)=>b[0]-a[0]), v=vs.length?vs[0][1]:null;
      const short=u.pathname.match(/^\\/shorts\\/([^/?]+)/);
      return JSON.stringify({id:u.searchParams.get('v')||(short?short[1]:''),t:v?v.currentTime:-1,d:v&&isFinite(v.duration)?v.duration:0,p:v?v.paused:true,ad:!!document.querySelector('.ad-showing,.ad-interrupting'),e:v?v.ended:false,list:list}); })()
    """ }
    private static let go = "(()=>{ const p=document.querySelector('#movie_player'); try{ p&&p.unMute&&p.unMute(); }catch(e){} for(const v of document.querySelectorAll('video')){ v.muted=false; if(v.paused) v.play().catch(()=>{}); } })()"
    private static let halt = "for(const v of document.querySelectorAll('video')) v.pause();"

    func play() {
        over = false; video = ""; held = false; tries = 0; state = State(); since = CACurrentMediaTime(); moved = -9
        if filled { panel?.cineFill(false); filled = false }
        let u = Self.search(song)
        if let p = panel { p.web.load(URLRequest(url: u)) } else { panel = open(u) }
        timer?.invalidate(); timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.ask() }
    }
    private func ask() {
        guard let w = panel?.web else { over = true; timer?.invalidate(); return }
        guard !asking else { return }
        asking = true; let sent = CACurrentMediaTime()
        w.evaluateJavaScript(Self.look(pick: song.kind != .search)) { [weak self] r, _ in
            guard let self else { return }
            self.asking = false
            if let s = r as? String, let d = s.data(using: .utf8), let n = try? JSONDecoder().decode(State.self, from: d) { self.take(n, at: (sent + CACurrentMediaTime()) / 2) }
        }
    }
    /// Chegou notícia do site.
    func take(_ n: State, at t: Double) {
        if n.t != state.t { moved = t }
        state = n; at = t
        guard !n.list, !n.id.isEmpty, n.t >= 0 else { return }
        if !video.isEmpty, n.id != video { over = true; panel?.web.evaluateJavaScript(Self.halt); return } // passou para o próximo vídeo sozinho
        if !n.ad, !n.p, n.t > 0.2, video.isEmpty { video = n.id }
        if n.e || (!n.ad && n.d > 30 && n.t > n.d - 0.7) { over = true; panel?.web.evaluateJavaScript(Self.halt); return }
        if n.ad, filled { panel?.cineFill(false); filled = false } else if !n.ad, !n.p, !filled, n.t > 0.5 { panel?.cineFill(true); filled = true }
        if n.p, !held, song.kind != .search || !video.isEmpty, tries < 60 { tries += 1; panel?.web.evaluateJavaScript(Self.go) }
    }
    private var live: Bool { !video.isEmpty && !state.ad && !state.p && !over && CACurrentMediaTime() - moved < 1.2 }
    var now: Double? { live ? state.t + min(0.6, CACurrentMediaTime() - at) : nil }
    var length: Double? { state.d > 30 ? state.d : nil }
    var note: String {
        if state.ad { return "Esperando o anúncio acabar…" }
        if held { return "Pausado" }
        if song.kind == .search && video.isEmpty { return "Procure a música na janela e toque nela" }
        return CACurrentMediaTime() - since > 14 ? "Toque no vídeo na janela, ou veja se a internet está boa" : "Abrindo a música…"
    }
    var known: (bpm: Double, one: Double)? { video.isEmpty ? nil : BeatBook.get(video) }
    var listens: Bool { Ear.shared.on }
    func learned(bpm: Double, one: Double) { if !video.isEmpty { BeatBook.set(video, bpm, one) } }
    func hold(_ on: Bool) { held = on; tries = 0; panel?.web.evaluateJavaScript(on ? Self.halt : Self.go) }
    func stop() { timer?.invalidate(); timer = nil; held = true; panel?.web.evaluateJavaScript(Self.halt) }
}

/// Música feita pelo app ou arquivo guardado no iPhone.
final class FileDeck: Deck {
    private let song: Song, folder: URL?
    private var player: AVAudioPlayer?, turn = 0, wants = false, held = false, begun = false, failed = false
    /// Batidas achadas ao longo do arquivo: segundo em que valem, velocidade, instante, certeza.
    private(set) var hints: [(when: Double, bpm: Double, at: Double, sure: Float)] = []
    init(_ s: Song, folder: URL? = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first) { song = s; self.folder = folder }
    func play() {
        wants = true; held = false; begun = false; failed = false; turn += 1; let n = turn
        if let p = player { p.currentTime = 0; p.play(); begun = true; return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            var p: AVAudioPlayer?, h: [(when: Double, bpm: Double, at: Double, sure: Float)] = []
            switch self.song.kind {
            case .tune(let i): let t = Tune.all[i]; p = try? AVAudioPlayer(data: Sound.wav(Tune.render(t.compose(level: 1).sounds, length: t.length)))
            case .classic(let i): let c = Classic.all[i].sounds(); p = try? AVAudioPlayer(data: Sound.wav(Tune.render(c.list, length: c.length)))
            case .file(let f): if let u = self.folder?.appendingPathComponent(f) { p = try? AVAudioPlayer(contentsOf: u); h = Self.study(u) }
            default: break
            }
            p?.prepareToPlay()
            DispatchQueue.main.async { self.player = p; self.hints = h; self.failed = p == nil; if n == self.turn, self.wants { p?.play(); self.begun = p != nil } }
        }
    }
    /// Ouve o arquivo inteiro de uma vez, em janelas de 16 segundos.
    static func study(_ u: URL) -> [(when: Double, bpm: Double, at: Double, sure: Float)] {
        guard let f = try? AVAudioFile(forReading: u), let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 16384) else { return [] }
        let rate = f.processingFormat.sampleRate, ch = Int(f.processingFormat.channelCount)
        var ear = BeatEar(), hunt = BeatHunt(), clock = BeatClock(bpm: 0), at = 0.0, next = 6.0, o: [(when: Double, bpm: Double, at: Double, sure: Float)] = [], mono = [Float](repeating: 0, count: 16384)
        while (try? f.read(into: b)) != nil, b.frameLength > 0, at < 900, let d = b.floatChannelData {
            let n = Int(b.frameLength)
            for i in 0..<n { var s: Float = 0; for c in 0..<ch { s += d[c][i] }; mono[i] = s / Float(ch) }
            mono.withUnsafeBufferPointer { ear.push(UnsafeBufferPointer(rebasing: $0[0..<n]), rate: rate, at: at) }
            at += Double(n) / rate
            if at >= next { next = at + 3; if let r = hunt.solve(ear, near: clock.locked ? clock.bpm : nil) { clock.hear(bpm: r.bpm, at: r.at, sure: r.sure); o.append((max(0, at - 14), r.bpm, r.at, r.sure)) } }
        }
        return o
    }
    /// As batidas que já valem neste segundo.
    func due(_ t: Double) -> [(when: Double, bpm: Double, at: Double, sure: Float)] { let d = hints.prefix { $0.when <= t }; hints.removeFirst(d.count); return Array(d) }
    var now: Double? { guard let p = player, p.isPlaying else { return nil }; return p.currentTime - min(0.4, AVAudioSession.sharedInstance().outputLatency) }
    var length: Double? { player?.duration }
    var note: String { failed ? "Não consegui abrir este arquivo" : held ? "Pausado" : "Afinando os instrumentos…" }
    var over: Bool { begun && !held && player?.isPlaying == false }
    var known: (bpm: Double, one: Double)? {
        switch song.kind { case .file: return BeatBook.get(song.name); default: return (song.bpm, 0) }
    }
    var listens: Bool { true }
    func learned(bpm: Double, one: Double) { if case .file = song.kind { BeatBook.set(song.name, bpm, one) } }
    func hold(_ on: Bool) { held = on; if on { player?.pause() } else { player?.play() } }
    func stop() { wants = false; held = true; player?.stop() }
}

/// Ouve pelo microfone a música que sai do próprio iPhone, só para achar a batida. Nada é gravado nem enviado.
final class Ear {
    static let shared = Ear()
    /// velocidade, instante (relógio do iPhone) e certeza
    var onBeat: ((Double, Double, Float) -> Void)?
    /// Velocidade esperada, se já se sabe.
    var near: Double?
    private(set) var on = false
    private var engine: AVAudioEngine?, ear = BeatEar(), hunt = BeatHunt(), solved = 0.0, wanted = false
    private let queue = DispatchQueue(label: "batida", qos: .utility)

    /// Com fone o microfone não ouve a música.
    static var loud: Bool { AVAudioSession.sharedInstance().currentRoute.outputs.allSatisfy { $0.portType == .builtInSpeaker || $0.portType == .builtInReceiver } }
    func start(near b: Double?) {
        near = b; reset(); guard !on, !wanted, Self.loud else { return }
        wanted = true
        AVAudioApplication.requestRecordPermission { [weak self] ok in DispatchQueue.main.async { guard let self else { return }; if ok, self.wanted { self.begin() } else { self.wanted = false } } }
    }
    private func begin() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers]); try? s.setActive(true)
        let e = AVAudioEngine(), f = e.inputNode.outputFormat(forBus: 0)
        guard f.sampleRate > 8000, f.channelCount > 0 else { stop(); return }
        e.inputNode.installTap(onBus: 0, bufferSize: 2048, format: f) { [weak self] b, when in
            guard let self, let d = b.floatChannelData else { return }
            let x = Array(UnsafeBufferPointer(start: d[0], count: Int(b.frameLength))), at = when.isHostTimeValid ? AVAudioTime.seconds(forHostTime: when.hostTime) : CACurrentMediaTime()
            self.queue.async { self.listen(x, f.sampleRate, at) }
        }
        do { try e.start(); engine = e; on = true } catch { e.inputNode.removeTap(onBus: 0); stop() }
        Sound.shared.resume()
    }
    private func listen(_ x: [Float], _ rate: Double, _ at: Double) {
        x.withUnsafeBufferPointer { ear.push($0, rate: rate, at: at) }
        guard at - solved > 2 else { return }
        solved = at
        if let r = hunt.solve(ear, near: near) { DispatchQueue.main.async { if self.on { self.onBeat?(r.bpm, r.at, r.sure) } } }
    }
    /// Começou outra música: esquece o que ouviu.
    func reset() { queue.async { self.ear = BeatEar(); self.hunt = BeatHunt(); self.solved = 0 } }
    func stop() {
        let had = on || wanted
        wanted = false; on = false; engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil
        guard had, Recorder.shared.state == .idle else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback); try? AVAudioSession.sharedInstance().setActive(true); Sound.shared.resume()
    }
}

/// Escolher a música para dançar.
final class SongsPanel: Panel {
    private let pick: (Song) -> Void
    private var tab: Int, at = 0, rows: [UIView] = [], tabs: [VButton] = [], shelves: [SongShelf]
    private var up: VButton!, down: VButton!
    private let foot = UILabel()
    static let size = 12
    init(files: [Song] = SongShelf.files(), _ pick: @escaping (Song) -> Void) {
        self.pick = pick
        shelves = SongShelf.web + [SongShelf(name: "Sem internet", songs: SongShelf.home), SongShelf(name: "No iPhone", songs: files)]
        tab = min(shelves.count - 1, UserDefaults.standard.integer(forKey: "danca.aba"))
        super.init(appID: "danca", title: "Vision Dance: escolha a música", size: CGSize(width: 1240, height: 880), width: 0.74)
        let w = content.bounds.width, h = content.bounds.height, per = (shelves.count + 1) / 2, tw = (w - 16 - CGFloat(per - 1) * 8) / CGFloat(per)
        for (i, s) in shelves.enumerated() {
            let b = VButton(text: s.name, size: 21) { [weak self] in self?.tab = i; self?.at = 0; UserDefaults.standard.set(i, forKey: "danca.aba"); self?.draw() }
            b.frame = CGRect(x: 8 + CGFloat(i % per) * (tw + 8), y: CGFloat(i / per) * 60, width: tw, height: 54); content.addSubview(b); b.label.numberOfLines = 2; tabs.append(b)
        }
        let find = VButton(symbol: "magnifyingglass", text: "Procurar outra", size: 24, base: Style.accent) { [weak self] in self?.pick(Song(name: "Outra música", by: "YouTube", bpm: 0, kind: .search, scene: Int.random(in: 0..<Stage.names.count))) }
        find.frame = CGRect(x: 8, y: h - 68, width: 270, height: 62); content.addSubview(find)
        up = VButton(symbol: "chevron.up", size: 28) { [weak self] in self?.move(-1) }; down = VButton(symbol: "chevron.down", size: 28) { [weak self] in self?.move(1) }
        up.accessibilityLabel = "Anteriores"; down.accessibilityLabel = "Próximas"
        up.frame = CGRect(x: w - 180, y: h - 68, width: 80, height: 62); down.frame = CGRect(x: w - 90, y: h - 68, width: 80, height: 62); content.addSubview(up); content.addSubview(down)
        foot.frame = CGRect(x: 292, y: h - 70, width: w - 490, height: 66); foot.numberOfLines = 3; foot.textColor = UIColor(white: 1, alpha: 0.65); foot.font = Style.font(19, .medium); foot.adjustsFontSizeToFitWidth = true; foot.minimumScaleFactor = 0.7; content.addSubview(foot)
        draw()
    }
    required init?(coder: NSCoder) { fatalError() }
    override func swipe(_ dx: CGFloat) { move(dx < 0 ? 1 : -1) }
    private var roll: CGFloat = 0
    override func scroll(by dy: CGFloat, at p: CGPoint) { roll += dy; if abs(roll) > 130 { move(roll < 0 ? 1 : -1); roll = 0 } }
    private var list: [Song] { shelves[tab].songs }
    private func move(_ d: Int) { let k = max(0, min(max(0, (list.count - 1) / Self.size), at + d)); if k != at { at = k; draw() } }
    private func draw() {
        rows.forEach { $0.removeFromSuperview() }; rows = []
        for (i, b) in tabs.enumerated() { b.base = i == tab ? Style.accent : Style.chip }
        up.isHidden = at == 0; down.isHidden = (at + 1) * Self.size >= list.count
        let pages = max(1, (list.count + Self.size - 1) / Self.size), page = pages > 1 ? "Página \(at + 1) de \(pages). " : ""
        foot.text = page + (tab < SongShelf.web.count ? "Toca a gravação de verdade, no YouTube. Precisa de internet, e pode vir anúncio antes." : tab == shelves.count - 1 ? "Para pôr as suas: no iPhone, app Arquivos › No meu iPhone › Vision, e copie os MP3 para lá." : "Tocadas pelos instrumentos do app: sem internet e sem anúncio.")
        let w = (content.bounds.width - 36) / 3, tints: [UIColor] = [UIColor(red: 0.80, green: 0.22, blue: 0.10, alpha: 1), UIColor(red: 0.10, green: 0.45, blue: 0.62, alpha: 1), UIColor(red: 0.45, green: 0.20, blue: 0.66, alpha: 1), UIColor(red: 0.10, green: 0.52, blue: 0.30, alpha: 1)]
        for (i, s) in list.dropFirst(at * Self.size).prefix(Self.size).enumerated() {
            let b = VButton(base: Style.chip) { [weak self] in self?.pick(s) }
            b.accessibilityLabel = s.name; b.frame = CGRect(x: 8 + CGFloat(i % 3) * (w + 10), y: 126 + CGFloat(i / 3) * 128, width: w, height: 118)
            let disc = UIImageView(frame: CGRect(x: 14, y: 26, width: 66, height: 66)); disc.image = UIImage(systemName: "music.note"); disc.contentMode = .center; disc.preferredSymbolConfiguration = .init(pointSize: 32, weight: .bold); disc.tintColor = .white; disc.backgroundColor = tints[Int(s.seed % 4)]; disc.layer.cornerRadius = 33; b.addSubview(disc)
            func text(_ t: String, _ y: CGFloat, _ h: CGFloat, _ f: CGFloat, _ wt: UIFont.Weight, _ c: UIColor) { let l = UILabel(frame: CGRect(x: 94, y: y, width: w - 106, height: h)); l.text = t; l.font = Style.font(f, wt); l.textColor = c; l.adjustsFontSizeToFitWidth = true; l.minimumScaleFactor = 0.6; b.addSubview(l) }
            text(s.name, 20, 44, 27, .bold, .white); text(s.by, 66, 30, 20, .medium, UIColor(white: 1, alpha: 0.65))
            content.addSubview(b); rows.append(b)
        }
        if list.isEmpty { let l = UILabel(frame: CGRect(x: 40, y: 220, width: content.bounds.width - 80, height: 160)); l.text = "Nenhuma música guardada ainda."; l.textAlignment = .center; l.numberOfLines = 0; l.textColor = .white; l.font = Style.font(32, .semibold); content.addSubview(l); rows.append(l) }
    }
}

/// O letreiro da abertura: cada palavra salta quando é cantada.
final class LogoPanel: Panel {
    override var isChromeless: Bool { true }
    private static let fit: CGFloat = 0.62, count = 18, paper = UIColor(red: 0.95, green: 0.95, blue: 0.99, alpha: 1)
    private var strips: [CAShapeLayer] = [], holes: [CAShapeLayer] = []
    private let white = UIView(), color = UIView(), credit = UIView(), ring = CAShapeLayer(), turn = CAShapeLayer()
    /// Faixas na diagonal tomam a vista, com o nome aparecendo dentro delas; a tela clareia, a logo fica, e as faixas saem mostrando o palco.
    init(song: Song? = nil) {
        super.init(appID: "danca-logo", title: "", size: CGSize(width: 1600, height: 1000), width: 7)
        isUserInteractionEnabled = false; let all = CGRect(x: 0, y: 0, width: 1600, height: 1000), n = Self.count
        func strip(_ i: Int, _ c: UIColor) -> CAShapeLayer {
            let l = CAShapeLayer(), p = UIBezierPath(), w: CGFloat = 1830 / CGFloat(n), x = -220 + CGFloat(i) * w
            p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x + w + 1.5, y: 0)); p.addLine(to: CGPoint(x: x + w + 213.5, y: 1000)); p.addLine(to: CGPoint(x: x + 212, y: 1000)); p.close()
            l.path = p.cgPath; l.fillColor = c.cgColor; l.opacity = 0; return l
        }
        for i in 0..<n { let l = strip(i, Self.paper); strips.append(l); content.layer.addSublayer(l) }
        let mask = CALayer(); mask.frame = all; for i in 0..<n { let l = strip(i, .black); holes.append(l); mask.addSublayer(l) }
        let ink = [UIColor(red: 0.29, green: 0.15, blue: 0.86, alpha: 1), UIColor(red: 1, green: 0.16, blue: 0.48, alpha: 1)]
        for (v, r) in [(white, ring), (color, turn)] {
            v.frame = all; v.isOpaque = false; content.addSubview(v); let own = v === color
            // olho do Vision, girando atrás do nome
            let art = UIView(frame: CGRect(x: 500, y: 290, width: 600, height: 340)); v.addSubview(art)
            r.path = UIBezierPath(ovalIn: CGRect(x: -168, y: -168, width: 336, height: 336)).cgPath; r.position = CGPoint(x: 300, y: 170); r.fillColor = nil; r.lineWidth = 20; r.lineDashPattern = [104, 38]; r.lineCap = .round
            r.strokeColor = (own ? UIColor(red: 0.10, green: 0.76, blue: 0.95, alpha: 1) : UIColor(white: 1, alpha: 0.7)).cgColor; art.layer.addSublayer(r)
            let words = UIView(frame: art.bounds); words.transform = CGAffineTransform(rotationAngle: -0.07); art.addSubview(words)
            for (i, t) in ["VISION", "DANCE"].enumerated() {
                // a borda vai numa letra atrás, para não riscar a da frente
                for edge in own ? [true, false] : [false] {
                    let l = UILabel(frame: CGRect(x: 0, y: 32 + CGFloat(i) * 128, width: 600, height: 150)); l.textAlignment = .center
                    var a: [NSAttributedString.Key: Any] = [.font: Style.font(140, .black), .foregroundColor: own ? ink[i] : UIColor.white]
                    if edge { a[.foregroundColor] = Self.paper; a[.strokeColor] = Self.paper; a[.strokeWidth] = -10 }
                    l.attributedText = NSAttributedString(string: t, attributes: a); words.addSubview(l)
                }
            }
        }
        white.layer.mask = mask
        credit.frame = CGRect(x: 580, y: 590, width: 520, height: 70); credit.transform = CGAffineTransform(translationX: -70, y: 0).scaledBy(x: 0.7, y: 0.7); content.addSubview(credit)
        if let song {
            let bar = UIView(frame: CGRect(x: 0, y: 4, width: 6, height: 58)); bar.backgroundColor = ink[1]; bar.layer.cornerRadius = 3; credit.addSubview(bar)
            for (t, y, s, w) in [(song.name, CGFloat(0), CGFloat(30), UIFont.Weight.heavy), (song.by, 38, 21, .medium)] { let l = UILabel(frame: CGRect(x: 20, y: y, width: 500, height: s * 1.25)); l.text = t; l.font = Style.font(s, w); l.textColor = UIColor(red: 0.10, green: 0.07, blue: 0.24, alpha: 1); l.adjustsFontSizeToFitWidth = true; l.minimumScaleFactor = 0.6; credit.addSubview(l) }
        }
        show(0)
    }
    required init?(coder: NSCoder) { fatalError() }
    static func ramp(_ t: Float, _ a: Float, _ b: Float) -> Float { let k = min(1, max(0, (t - a) / (b - a))); return k * k * (3 - 2 * k) }
    /// Quanto a faixa i já cobre a vista, de 0 a 1.
    static func cover(_ i: Int, _ t: Float) -> Float {
        let f = Float(i) / Float(count - 1), j = Float((i * 7 + 3) % count) / Float(count - 1), a = 0.26 + 0.60 * (0.55 * f + 0.45 * j), z = 2.86 + 0.40 * f + 0.12 * j
        return (0.5 * ramp(t, a, a + 0.08) + 0.5 * ramp(t, a + 0.24, a + 0.36)) * (1 - ramp(t, z, z + 0.12))
    }
    /// t = segundos desde o começo.
    func show(_ t: Float) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for i in 0..<Self.count { let c = Self.cover(i, t); strips[i].opacity = c; holes[i].opacity = c > 0.02 ? 1 : 0 }
        let out = 1 - Self.ramp(t, 2.95, 3.22), k = CGFloat(1 + 0.10 * exp(-max(0, t - 0.45) * 5)) + CGFloat(max(0, t - 1)) * 0.012
        white.alpha = CGFloat(Self.ramp(t, 0.42, 0.55) * (1 - Self.ramp(t, 1.1, 1.35))); color.alpha = CGFloat(Self.ramp(t, 0.95, 1.25) * out); credit.alpha = CGFloat(Self.ramp(t, 0.9, 1.2) * out)
        for v in [white, color] { v.subviews.first?.transform = CGAffineTransform(scaleX: k * Self.fit, y: k * Self.fit) }
        for r in [ring, turn] { r.transform = CATransform3DMakeRotation(CGFloat(t) * 1.6, 0, 0, 1) }
        CATransaction.commit()
    }
}
