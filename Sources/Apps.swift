import AVFoundation
import Photos
import UIKit

struct AppInfo {
    var id: String
    var name: String
    var symbol: String
    var color: UIColor
    var url: String?
    var desktop = false
    var portrait = false

    static func c(_ h: UInt32) -> UIColor {
        UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
    }
    static let all: [AppInfo] = [
        AppInfo(id: "youtube", name: "YouTube", symbol: "play.rectangle.fill", color: c(0xE62117), url: "https://m.youtube.com"),
        AppInfo(id: "spotify", name: "Spotify", symbol: "music.note", color: c(0x1AA64B), url: "https://open.spotify.com"),
        AppInfo(id: "whatsapp", name: "WhatsApp", symbol: "message.fill", color: c(0x20B858), url: "https://web.whatsapp.com", desktop: true),
        AppInfo(id: "instagram", name: "Instagram", symbol: "camera.fill", color: c(0xD6336C), url: "https://www.instagram.com", portrait: true),
        AppInfo(id: "tiktok", name: "TikTok", symbol: "music.quarternote.3", color: c(0x22232B), url: "https://www.tiktok.com", portrait: true),
        AppInfo(id: "multiverso", name: "Multiverso", symbol: "globe.americas.fill", color: c(0x5B2C9D)),
        AppInfo(id: "pingpong", name: "Pingue-pongue", symbol: "figure.table.tennis", color: c(0xD9480F)),
        AppInfo(id: "luta", name: "Luta", symbol: "figure.boxing", color: c(0xB02A37)),
        AppInfo(id: "jogos", name: "Jogos", symbol: "gamecontroller.fill", color: c(0x6C47E0), url: "https://poki.com/br"),
        AppInfo(id: "fotos", name: "Fotos", symbol: "photo.fill", color: c(0xF08A24)),
        AppInfo(id: "web", name: "Navegador", symbol: "globe", color: c(0x2673E8), url: "https://www.google.com.br"),
        AppInfo(id: "bolsa", name: "Bolsa", symbol: "chart.xyaxis.line", color: c(0x0E7F63), url: "https://br.tradingview.com/chart/?symbol=BMFBOVESPA%3AIBOV"),
        AppInfo(id: "mapa", name: "Mapa", symbol: "map.fill", color: c(0x3E9C46), url: "https://www.google.com/maps/@-21.5514,-45.4303,14z"),
        AppInfo(id: "relogio", name: "Relógio", symbol: "clock.fill", color: c(0x3A3D4A)),
        AppInfo(id: "ajustes", name: "Ajustes", symbol: "gearshape.fill", color: c(0x6B7280))
    ]
}

/// Menu em roda, igual ao do vídeo de referência.
final class MenuPanel: Panel {
    override var isChromeless: Bool { true }
    private let time = UILabel(), name = UILabel()
    private var timer: Timer?

    init(open: @escaping (AppInfo) -> Void, close: @escaping () -> Void) {
        super.init(appID: "menu", title: "", size: CGSize(width: 900, height: 900), width: 0.46)
        let r: CGFloat = 356, d: CGFloat = 112
        for (i, a) in AppInfo.all.enumerated() {
            let t = CGFloat(i) / CGFloat(AppInfo.all.count) * 2 * .pi - .pi / 2
            let o = CGPoint(x: 450 + cos(t) * r, y: 430 + sin(t) * r)
            let b = VButton(symbol: a.symbol, size: 50, base: a.color) { open(a) }
            b.accessibilityLabel = a.name
            b.frame = CGRect(x: o.x - d / 2, y: o.y - d / 2, width: d, height: d)
            b.layer.shadowOpacity = 0.4
            b.layer.shadowRadius = 14
            b.layer.shadowOffset = CGSize(width: 0, height: 8)
            content.addSubview(b)
            b.round = true
            let l = text(a.name, 21, .semibold, CGRect(x: o.x - 90, y: o.y + d / 2 + 1, width: 180, height: 28))
            content.addSubview(l)
        }
        time.frame = CGRect(x: 250, y: 330, width: 400, height: 110)
        time.font = .monospacedDigitSystemFont(ofSize: 92, weight: .light)
        name.frame = CGRect(x: 250, y: 432, width: 400, height: 36)
        name.font = Style.font(25)
        for l in [time, name] { l.textColor = .white; l.textAlignment = .center; shade(l); content.addSubview(l) }
        let x = VButton(symbol: "xmark", size: 26, action: close)
        x.base = Style.glass
        x.frame = CGRect(x: 415, y: 490, width: 70, height: 70)
        content.addSubview(x)
        tick()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.tick() }
    }
    required init?(coder: NSCoder) { fatalError() }

    private func shade(_ l: UILabel) {
        l.layer.shadowOpacity = 0.7; l.layer.shadowRadius = 5; l.layer.shadowOffset = .zero
    }
    private func text(_ s: String, _ z: CGFloat, _ w: UIFont.Weight, _ f: CGRect) -> UILabel {
        let l = UILabel(frame: f)
        l.text = s; l.font = Style.font(z, w); l.textColor = .white; l.textAlignment = .center
        shade(l)
        return l
    }
    private func tick() { (time.text, name.text) = Clock.now() }
    override func willClose() { timer?.invalidate() }
}

enum Clock {
    static func now() -> (String, String) {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateFormat = "HH:mm"
        let h = f.string(from: Date())
        f.dateFormat = "EEEE, d 'de' MMMM"
        return (h, f.string(from: Date()))
    }
}

final class ClockPanel: Panel {
    private let time = UILabel(), day = UILabel()
    private var timer: Timer?
    init() {
        super.init(appID: "relogio", title: "Relógio", size: CGSize(width: 620, height: 380), width: 0.34)
        let w = content.bounds.width
        time.frame = CGRect(x: 0, y: 10, width: w, height: 150)
        time.font = .monospacedDigitSystemFont(ofSize: 140, weight: .thin)
        day.frame = CGRect(x: 0, y: 165, width: w, height: 44)
        day.font = Style.font(30)
        for l in [time, day] { l.textColor = .white; l.textAlignment = .center; content.addSubview(l) }
        (time.text, day.text) = Clock.now()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            (self.time.text, self.day.text) = Clock.now()
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func willClose() { timer?.invalidate() }
}

/// Fotos e vídeos do próprio iPhone.
final class PhotosPanel: Panel {
    private var assets: [PHAsset] = []
    private let scroll = UIScrollView()
    private let big = UIImageView()
    private let info = UILabel()
    private var player: AVPlayer?
    private var playerLayer: AVPlayerLayer?
    private var index = 0
    private var nav: [VButton] = []
    private let side: CGFloat = 232

    init() {
        super.init(appID: "fotos", title: "Fotos", size: CGSize(width: 1010, height: 780), width: 0.6)
        scroll.frame = content.bounds
        content.addSubview(scroll)
        big.frame = content.bounds
        big.backgroundColor = .black
        big.contentMode = .scaleAspectFit
        big.isHidden = true
        content.addSubview(big)
        info.frame = content.bounds.insetBy(dx: 40, dy: 40)
        info.numberOfLines = 0
        info.textAlignment = .center
        info.textColor = .white
        info.font = Style.font(28)
        content.addSubview(info)
        let h = content.bounds.height, w = content.bounds.width
        let grid = VButton(symbol: "square.grid.2x2.fill", text: "Todas", size: 24) { [weak self] in self?.showGrid() }
        grid.frame = CGRect(x: 16, y: 16, width: 160, height: 58)
        let prev = VButton(symbol: "chevron.left", size: 30) { [weak self] in self?.step(-1) }
        prev.frame = CGRect(x: 16, y: h / 2 - 38, width: 76, height: 76)
        let next = VButton(symbol: "chevron.right", size: 30) { [weak self] in self?.step(1) }
        next.frame = CGRect(x: w - 92, y: h / 2 - 38, width: 76, height: 76)
        nav = [grid, prev, next]
        nav.forEach { $0.base = UIColor(white: 0.1, alpha: 0.75); $0.isHidden = true; content.addSubview($0) }
        load()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func load() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { s in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard s == .authorized || s == .limited else {
                    self.info.text = "Libere as fotos em Ajustes do iPhone › Visão › Fotos."
                    return
                }
                let o = PHFetchOptions()
                o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
                o.fetchLimit = 60
                PHAsset.fetchAssets(with: o).enumerateObjects { a, _, _ in self.assets.append(a) }
                self.info.text = self.assets.isEmpty ? "Nenhuma foto encontrada." : nil
                for (i, a) in self.assets.enumerated() {
                    let b = VButton { [weak self] in self?.show(i) }
                    b.frame = CGRect(x: CGFloat(i % 4) * (self.side + 14) + 6, y: CGFloat(i / 4) * (self.side + 14) + 6, width: self.side, height: self.side)
                    b.clipsToBounds = true
                    b.icon.contentMode = .scaleAspectFill
                    self.scroll.addSubview(b)
                    PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 500, height: 500), contentMode: .aspectFill, options: self.net()) { im, _ in b.icon.image = im }
                    if a.mediaType == .video {
                        let p = UIImageView(image: UIImage(systemName: "play.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 54)))
                        p.tintColor = .white
                        p.center = CGPoint(x: self.side / 2, y: self.side / 2)
                        b.addSubview(p)
                    }
                }
                self.scroll.contentSize = CGSize(width: self.scroll.bounds.width, height: CGFloat((self.assets.count + 3) / 4) * (self.side + 14) + 12)
            }
        }
    }
    private func net() -> PHImageRequestOptions {
        let o = PHImageRequestOptions(); o.isNetworkAccessAllowed = true; return o
    }
    private func stop() { player?.pause(); player = nil; playerLayer?.removeFromSuperlayer(); playerLayer = nil }
    private func showGrid() { stop(); big.isHidden = true; nav.forEach { $0.isHidden = true }; scroll.isHidden = false }
    private func step(_ d: Int) { if !assets.isEmpty { show((index + d + assets.count) % assets.count) } }

    private func show(_ i: Int) {
        stop()
        index = i
        scroll.isHidden = true
        big.isHidden = false
        big.image = nil
        nav.forEach { $0.isHidden = false }
        let a = assets[i]
        PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 2000, height: 1500), contentMode: .aspectFit, options: net()) { [weak self] im, _ in
            if self?.index == i { self?.big.image = im }
        }
        guard a.mediaType == .video else { return }
        let o = PHVideoRequestOptions()
        o.isNetworkAccessAllowed = true
        PHImageManager.default().requestPlayerItem(forVideo: a, options: o) { item, _ in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.index == i, !self.big.isHidden, let item else { return }
                let p = AVPlayer(playerItem: item)
                let l = AVPlayerLayer(player: p)
                l.frame = self.big.bounds
                self.big.layer.addSublayer(l)
                self.player = p
                self.playerLayer = l
                p.play()
            }
        }
    }
    override func click(at p: CGPoint) {
        guard let player else { return }
        if player.timeControlStatus == .playing { player.pause() } else { player.play() }
    }
    override func scroll(by dy: CGFloat, at p: CGPoint) {
        guard !scroll.isHidden else { return }
        let m = max(0, scroll.contentSize.height - scroll.bounds.height)
        scroll.contentOffset.y = max(0, min(m, scroll.contentOffset.y - dy))
    }
    override func swipe(_ dx: CGFloat) { if !big.isHidden { step(dx < 0 ? 1 : -1) } }
    override func willClose() { stop() }
}

/// Ajustes finos que ficam guardados no iPhone.
final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard
    struct Item { var key: String; var name: String; var base: Float; var step: Float; var range: ClosedRange<Float>; var show: (Float) -> String }
    let items: [Item] = [
        Item(key: "push", name: "Quanto afundar o dedo", base: 28, step: 4, range: 12...60) { "\(Int($0)) mm" },
        Item(key: "hand", name: "Distância da mão", base: 100, step: 5, range: 60...150) { "\(Int($0))%" },
        Item(key: "reach", name: "Até onde vale a minha mão", base: 75, step: 5, range: 40...120) { "\(Int($0)) cm" },
        Item(key: "ipd", name: "Distância entre os olhos", base: 63, step: 1, range: 52...74) { "\(Int($0)) mm" },
        Item(key: "lens", name: "Aproximar as duas imagens", base: 5, step: 1, range: -8...14) { "\(Int($0)) mm" },
        Item(key: "zoom", name: "Tamanho da imagem no óculos", base: 100, step: 5, range: 60...140) { "\(Int($0))%" },
        Item(key: "conv", name: "Ponto de encontro do 3D", base: 80, step: 5, range: 35...200) { "\(Int($0)) cm" }
    ]
    func get(_ k: String) -> Float { d.object(forKey: k) as? Float ?? items.first { $0.key == k }?.base ?? 0 }
    func bump(_ i: Item, _ dir: Float) { d.set(min(i.range.upperBound, max(i.range.lowerBound, get(i.key) + dir * i.step)), forKey: i.key) }
    func reset() { items.forEach { d.removeObject(forKey: $0.key) } }
    /// Botão de volume (do controle ou do iPhone) serve de clique.
    var volumeClicks: Bool { get { d.object(forKey: "volume") as? Bool ?? true } set { d.set(newValue, forKey: "volume") } }
    var skeleton: Bool { get { d.object(forKey: "skeleton") as? Bool ?? true } set { d.set(newValue, forKey: "skeleton") } }
}

final class SettingsPanel: Panel {
    private var values: [UILabel] = []
    private weak var volumeButton: VButton?
    private let signal = UILabel()
    init(toggleMode: @escaping () -> Void) {
        super.init(appID: "ajustes", title: "Ajustes", size: CGSize(width: 860, height: 940), width: 0.46)
        let s = Settings.shared, w = content.bounds.width
        for (i, it) in s.items.enumerated() {
            let y = CGFloat(i) * 78 + 6
            let n = UILabel(frame: CGRect(x: 16, y: y, width: 430, height: 66))
            n.text = it.name; n.textColor = .white; n.font = Style.font(26)
            let v = UILabel(frame: CGRect(x: w - 270, y: y, width: 170, height: 66))
            v.textColor = .white; v.textAlignment = .center; v.font = Style.font(26, .semibold)
            let m = VButton(symbol: "minus", size: 24) { [weak self] in s.bump(it, -1); self?.refresh() }
            m.frame = CGRect(x: w - 340, y: y, width: 66, height: 66)
            let p = VButton(symbol: "plus", size: 24) { [weak self] in s.bump(it, 1); self?.refresh() }
            p.frame = CGRect(x: w - 84, y: y, width: 66, height: 66)
            [n, v, m, p].forEach(content.addSubview)
            values.append(v)
        }
        let y = CGFloat(s.items.count) * 78 + 20, bw = (w - 48) / 3
        let bs = [VButton(text: "Óculos / Na mão", size: 23, action: toggleMode),
                  VButton(text: "Desenho da mão", size: 23) { s.skeleton.toggle() },
                  VButton(text: "Voltar ao padrão", size: 23) { [weak self] in s.reset(); self?.refresh() }]
        for (i, b) in bs.enumerated() { b.frame = CGRect(x: 12 + CGFloat(i) * (bw + 12), y: y, width: bw, height: 72); content.addSubview(b) }
        let vol = VButton(text: "", size: 23) { [weak self] in s.volumeClicks.toggle(); self?.refresh() }
        vol.frame = CGRect(x: 12, y: y + 84, width: w - 24, height: 64)
        content.addSubview(vol)
        volumeButton = vol
        signal.frame = CGRect(x: 16, y: y + 156, width: w - 32, height: 50)
        signal.textColor = .white; signal.font = Style.font(24); signal.textAlignment = .center
        signal.adjustsFontSizeToFitWidth = true
        content.addSubview(signal)
        RemoteInput.shared.onSignal = { [weak self] in self?.refresh() }
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }
    private func refresh() {
        let s = Settings.shared
        for (l, i) in zip(values, s.items) { l.text = i.show(s.get(i.key)) }
        volumeButton?.label.text = s.volumeClicks ? "Botão de volume clica: ligado" : "Botão de volume clica: desligado"
        signal.text = "Teste do controle. Último sinal: \(RemoteInput.shared.lastSignal)"
    }
}
