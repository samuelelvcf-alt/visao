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
    /// Aplicativos que abrem direto numa experiência.
    static let direct = ["cidade": 30, "trilhos": 31, "foguete": 32, "blocos": 33, "fantasmas": 34, "banda": 35, "lava": 36, "pordentro": 37, "faxina": 39, "foto3d": 41, "lanternas": 42, "sucos": 43, "arco": 44, "tinta": 45, "remoto": 46, "danca": 47, "invente": 48]
    static func named(_ id: String) -> AppInfo { all.first { $0.id == id } ?? all[0] }
    static let all: [AppInfo] = [
        AppInfo(id: "youtube", name: "YouTube", symbol: "play.rectangle.fill", color: c(0xE62117), url: "https://m.youtube.com"),
        AppInfo(id: "cinema", name: "Cinema", symbol: "popcorn.fill", color: c(0x8E1B2E)),
        AppInfo(id: "multiverso", name: "Multiverso", symbol: "globe.americas.fill", color: c(0x5B2C9D)),
        AppInfo(id: "clima", name: "Clima da casa", symbol: "cloud.sun.rain.fill", color: c(0x2B6CB0)),
        AppInfo(id: "cidade", name: "Cidade na mesa", symbol: "building.2.fill", color: c(0x1F7FB8)),
        AppInfo(id: "trilhos", name: "Minha montanha-russa", symbol: "point.topleft.down.to.point.bottomright.curvepath.fill", color: c(0xC92A4B)),
        AppInfo(id: "foguete", name: "Foguete", symbol: "flame.fill", color: c(0xD9480F)),
        AppInfo(id: "blocos", name: "Construtor maluco", symbol: "cube.fill", color: c(0xC77A1E)),
        AppInfo(id: "lava", name: "O chão é lava", symbol: "flame.fill", color: c(0xE0500F)),
        AppInfo(id: "pordentro", name: "Por Dentro", symbol: "square.stack.3d.up.fill", color: c(0x1E7F92)),
        AppInfo(id: "gravar", name: "Gravar vídeo", symbol: "record.circle", color: c(0xC9252D)),
        AppInfo(id: "futebol", name: "Futebol ao vivo", symbol: "soccerball", color: c(0x1B8A3E)),
        AppInfo(id: "faxina", name: "Hora da faxina", symbol: "bubbles.and.sparkles.fill", color: c(0x2B8FD8)),
        AppInfo(id: "foto3d", name: "Pegar foto", symbol: "photo.on.rectangle.angled", color: c(0x6B4DE0)),
        AppInfo(id: "fantasmas", name: "Caça-fantasmas", symbol: "flashlight.on.fill", color: c(0x1F6F6B)),
        AppInfo(id: "lanternas", name: "Lanternas no Ritmo", symbol: "music.note", color: c(0xE8801F)),
        AppInfo(id: "invente", name: "Invente", symbol: "wand.and.stars", color: c(0x7B4DFF)),
        AppInfo(id: "danca", name: "Vision Dance", symbol: "figure.dance", color: c(0xD6247F)),
        AppInfo(id: "sucos", name: "Casa de Sucos", symbol: "takeoutbag.and.cup.and.straw.fill", color: c(0x3E8E2A)),
        AppInfo(id: "arco", name: "Arco das Estrelas", symbol: "star.fill", color: c(0x3558C8)),
        AppInfo(id: "tinta", name: "Tinta na Sala", symbol: "paintbrush.fill", color: c(0xD0307F)),
        AppInfo(id: "remoto", name: "Controle Remoto", symbol: "car.side.fill", color: c(0x2468C8)),
        AppInfo(id: "banda", name: "Banda no ar", symbol: "pianokeys", color: c(0x7432B8)),
        AppInfo(id: "quarto", name: "Quarto Maluco", symbol: "wand.and.stars", color: c(0xE8590C)),
        AppInfo(id: "maos", name: "Mãos Mágicas", symbol: "hand.raised.fingers.spread.fill", color: c(0x0C8599)),
        AppInfo(id: "feras", name: "Feras e Batalhas", symbol: "flame.fill", color: c(0x9C1C28)),
        AppInfo(id: "russa", name: "Montanha-russa", symbol: "point.topleft.down.to.point.bottomright.curvepath.fill", color: c(0x3B5BDB)),
        AppInfo(id: "spotify", name: "Spotify", symbol: "music.note", color: c(0x1AA64B), url: "https://open.spotify.com"),
        AppInfo(id: "whatsapp", name: "WhatsApp", symbol: "message.fill", color: c(0x20B858), url: "https://web.whatsapp.com", desktop: true),
        AppInfo(id: "instagram", name: "Instagram", symbol: "camera.fill", color: c(0xD6336C), url: "https://www.instagram.com", portrait: true),
        AppInfo(id: "tiktok", name: "TikTok", symbol: "music.quarternote.3", color: c(0x22232B), url: "https://www.tiktok.com", portrait: true),
        AppInfo(id: "pingpong", name: "Pingue-pongue", symbol: "figure.table.tennis", color: c(0xD9480F)),
        AppInfo(id: "luta", name: "Luta", symbol: "figure.boxing", color: c(0xB02A37)),
        AppInfo(id: "jogos", name: "Jogos", symbol: "gamecontroller.fill", color: c(0x6C47E0), url: "https://poki.com/br"),
        AppInfo(id: "fotos", name: "Fotos", symbol: "photo.fill", color: c(0xF08A24)),
        AppInfo(id: "rascunhos", name: "Rascunhos", symbol: "scribble.variable", color: c(0x0F9D8A)),
        AppInfo(id: "web", name: "Navegador", symbol: "globe", color: c(0x2673E8), url: "https://www.google.com.br"),
        AppInfo(id: "bolsa", name: "Bolsa", symbol: "chart.xyaxis.line", color: c(0x0E7F63), url: "https://br.tradingview.com/chart/?symbol=BMFBOVESPA%3AIBOV"),
        AppInfo(id: "mapa", name: "Mapa", symbol: "map.fill", color: c(0x3E9C46), url: "https://www.google.com/maps/@-21.5514,-45.4303,14z"),
        AppInfo(id: "sono", name: "Sono", symbol: "bed.double.fill", color: c(0x3B4A8C)),
        AppInfo(id: "respirar", name: "Respirar", symbol: "wind", color: c(0x2AA79B)),
        AppInfo(id: "email", name: "E-mail", symbol: "envelope.fill", color: c(0x2F6FDE), url: "https://mail.google.com"),
        AppInfo(id: "agenda", name: "Agenda", symbol: "calendar", color: c(0xC2413A), url: "https://calendar.google.com"),
        AppInfo(id: "notas", name: "Notas", symbol: "note.text", color: c(0xC79A1B), url: "https://notas.visao.app/"),
        AppInfo(id: "relogio", name: "Relógio", symbol: "clock.fill", color: c(0x3A3D4A)),
        AppInfo(id: "ajustes", name: "Ajustes", symbol: "gearshape.fill", color: c(0x6B7280))
    ]
}

/// Pasta da tela inicial.
struct Folder {
    var name: String
    var apps: [String]
    static let all = [
        Folder(name: "Mundo em Miniatura", apps: ["pordentro", "cidade", "trilhos", "foguete", "blocos"]),
        Folder(name: "Realidade Maluca", apps: ["lava", "quarto", "maos", "feras", "fantasmas", "russa", "faxina", "clima"]),
        Folder(name: "Jogos e Música", apps: ["pingpong", "luta", "banda", "spotify", "jogos"]),
        Folder(name: "Redes", apps: ["whatsapp", "instagram", "tiktok", "email"]),
        Folder(name: "Ferramentas", apps: ["web", "notas", "mapa", "agenda", "bolsa", "relogio", "respirar"]),
        Folder(name: "Jogos com Controle", apps: ["danca", "lanternas", "sucos", "arco", "tinta", "remoto"])
    ]
    /// Tela inicial: aplicativo solto ou pasta (número).
    static let home: [(app: String?, folder: Int)] = [("youtube", 0), ("cinema", 0), ("multiverso", 0), ("futebol", 0), ("invente", 0), (nil, 0), (nil, 1), (nil, 2), (nil, 3), ("rascunhos", 0), ("fotos", 0), ("foto3d", 0), ("sono", 0), (nil, 5), ("gravar", 0), (nil, 4), ("ajustes", 0)]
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

    private let films: Bool, pick: ((UIImage) -> Void)?
    init(films: Bool = false, pick: ((UIImage) -> Void)? = nil) {
        self.films = films; self.pick = pick
        super.init(appID: films ? "f-meus" : pick != nil ? "rascunhos" : "fotos", title: films ? "Meus vídeos" : pick != nil ? "Rascunhos: escolha a foto" : "Fotos", size: CGSize(width: 1010, height: 780), width: 0.6)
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
                    self.info.text = "Libere as fotos em Ajustes do iPhone › Vision › Fotos."
                    return
                }
                let o = PHFetchOptions()
                o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
                o.fetchLimit = self.films ? 120 : self.pick != nil ? 300 : 60
                if self.films { o.predicate = NSPredicate(format: "mediaType = %d", PHAssetMediaType.video.rawValue) } else if self.pick != nil { o.predicate = NSPredicate(format: "mediaType = %d", PHAssetMediaType.image.rawValue) }
                PHAsset.fetchAssets(with: o).enumerateObjects { a, _, _ in self.assets.append(a) }
                self.info.text = self.assets.isEmpty ? self.films ? "Nenhum vídeo no app Fotos deste iPhone." : "Nenhuma foto encontrada." : nil
                for (i, a) in self.assets.enumerated() {
                    let b = VButton { [weak self] in self?.show(i) }
                    b.frame = CGRect(x: CGFloat(i % 4) * (self.side + 14) + 6, y: CGFloat(i / 4) * (self.side + 14) + 6, width: self.side, height: self.side)
                    b.clipsToBounds = true
                    b.icon.contentMode = .scaleAspectFill
                    self.scroll.addSubview(b)
                    PHImageManager.default().requestImage(for: a, targetSize: self.pick != nil ? CGSize(width: 240, height: 240) : CGSize(width: 500, height: 500), contentMode: .aspectFill, options: self.net()) { im, _ in b.icon.image = im }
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

    private var choosing = false
    private func show(_ i: Int) {
        if let pick {
            guard !choosing else { return }; choosing = true; info.text = "Abrindo a foto…"; info.backgroundColor = UIColor(white: 0, alpha: 0.6)
            let o = net(); o.deliveryMode = .highQualityFormat; o.resizeMode = .exact
            PHImageManager.default().requestImage(for: assets[i], targetSize: CGSize(width: 2800, height: 2800), contentMode: .aspectFit, options: o) { [weak self] im, _ in DispatchQueue.main.async { guard let self else { return }; self.choosing = false; self.info.backgroundColor = nil; if let im { self.info.text = nil; pick(im) } else { self.info.text = "Não consegui abrir esta foto. Escolha outra." } } }
            return
        }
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
    fileprivate func seek(_ s: Double) { if let p = player { p.seek(to: CMTimeAdd(p.currentTime(), CMTime(seconds: s, preferredTimescale: 600))) } }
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
extension PhotosPanel: CineSource {
    var canFill: Bool { false }
    func cinePlay() { click(at: .zero) }
    func cineSeek(_ s: Double) { seek(s) }
    func cineFill(_ on: Bool) {}
}

/// Ajustes finos que ficam guardados no iPhone.
final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard
    struct Item { var key: String; var name: String; var base: Float; var step: Float; var range: ClosedRange<Float>; var show: (Float) -> String }
    let items: [Item] = [
        Item(key: "push", name: "Quanto afundar o dedo", base: 24, step: 4, range: 12...60) { "\(Int($0)) mm" },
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
    /// Bateria: 0 = imagem no máximo, 1 = economia, 2 = economia máxima (recorta a mão sem a rede neural da Apple).
    var saver: Int { get { d.object(forKey: "saver") as? Int ?? (Lidar.here ? 0 : 2) } set { d.set(newValue, forKey: "saver") } }
    var economy: Bool { saver > 0 || hot }
    /// Esquentou demais: economiza sozinho até esfriar.
    var hot = false
    /// Começou a esquentar: desliga o que não aparece.
    var warm = false
    /// iPhone que mora no óculos: abre direto no modo óculos.
    var direct: Bool { get { d.object(forKey: "direto") as? Bool ?? Lidar.here } set { d.set(newValue, forKey: "direto") } }
    /// Trava para carro em movimento.
    var car: Bool { get { d.bool(forKey: "car") } set { d.set(newValue, forKey: "car") } }
    /// Contorno branco da mão.
    var skeleton: Bool { get { d.object(forKey: "skeleton") as? Bool ?? true } set { d.set(newValue, forKey: "skeleton") } }
}

final class SettingsPanel: Panel {
    private var values: [UILabel] = []
    private weak var saver: VButton?
    init(toggleMode: @escaping () -> Void, economyChanged: @escaping () -> Void, controller: @escaping () -> Void = {}) {
        super.init(appID: "ajustes", title: "Ajustes", size: CGSize(width: 860, height: 884), width: 0.46)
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
                  VButton(text: "Contorno da mão", size: 23) { s.skeleton.toggle() },
                  VButton(text: "Voltar ao padrão", size: 23) { [weak self] in s.reset(); self?.refresh() }]
        for (i, b) in bs.enumerated() { b.frame = CGRect(x: 12 + CGFloat(i) * (bw + 12), y: y, width: bw, height: 72); content.addSubview(b) }
        let e = VButton(symbol: "battery.75percent", text: "", size: 23) { [weak self] in s.saver = (s.saver + 1) % 3; self?.refresh(); economyChanged() }
        e.frame = CGRect(x: 12, y: y + 84, width: bw * 2 + 12, height: 72)
        content.addSubview(e)
        let g = VButton(symbol: "gamecontroller.fill", text: "Controle", size: 23, action: controller)
        g.frame = CGRect(x: 36 + bw * 2, y: y + 84, width: bw, height: 72)
        content.addSubview(g)
        saver = e
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }
    private func refresh() {
        let s = Settings.shared
        for (l, i) in zip(values, s.items) { l.text = i.show(s.get(i.key)) }
        saver?.label.text = ["Economia de bateria: desligada", "Economia de bateria: ligada", "Economia de bateria: máxima"][max(0, min(2, s.saver))] + ["", " · morno", " · quente", " · muito quente"][max(0, min(3, ProcessInfo.processInfo.thermalState.rawValue))]
    }
}
