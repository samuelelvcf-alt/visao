import UIKit
import WebKit
import simd

/// A sala de cinema: em que poltrona você está, as luzes e a claridade da tela.
struct CineState {
    static let env = 40
    static let rows: [Float] = [2, 5, 8, 11, 14], seats: [Float] = [-3.72, -1.86, 0, 1.86, 3.72]
    static let screen = SIMD2<Float>(12.4, 6.975), high: Float = 5
    var row = 2, seat = 2
    var lights = true
    private(set) var glow: Float = 0.7
    private var t: Float = 0
    var distance: Float { 4.6 + 0.95 * Self.rows[row] }
    var eyeHigh: Float { 1.15 + max(0, 0.168 * (distance - 4)) }
    mutating func update(_ dt: Float) { t += dt; glow += ((lights ? 0.7 : 0) - glow) * min(1, dt * 1.6) }
    /// Meio da tela, visto da poltrona.
    var center: SIMD3<Float> { SIMD3(-Self.seats[seat], Self.high - eyeHigh, -distance + 0.05) }
    var data: [SIMD4<Float>] {
        // a claridade muda devagar, como num filme
        let f = 0.80 + 0.12 * sin(t * 0.7) + 0.08 * sin(t * 1.9 + 1), w = 0.5 + 0.5 * sin(t * 0.23)
        return [SIMD4(distance, eyeHigh, glow, f), SIMD4(0.58 + 0.16 * w, 0.70 + 0.04 * w, 0.95 - 0.14 * w, Self.seats[seat])]
    }
}

/// O que pode passar na tela do cinema.
protocol CineSource: Panel {
    func cinePlay()
    func cineSeek(_ s: Double)
    /// Só o filme (true) ou o site inteiro (false).
    func cineFill(_ on: Bool)
    var canFill: Bool { get }
}

extension AppInfo {
    /// Serviços do cinema. Cada um pede a conta da própria pessoa.
    static let films: [AppInfo] = [
        AppInfo(id: "f-youtube", name: "YouTube", symbol: "play.rectangle.fill", color: c(0xC9201A), url: "https://m.youtube.com"),
        AppInfo(id: "f-netflix", name: "Netflix", symbol: "film.fill", color: c(0x7A0C12), url: "https://www.netflix.com/browse", desktop: true),
        AppInfo(id: "f-prime", name: "Prime Video", symbol: "film.stack.fill", color: c(0x0F6FB0), url: "https://www.primevideo.com", desktop: true),
        AppInfo(id: "f-appletv", name: "Apple TV", symbol: "tv.fill", color: c(0x2B2D33), url: "https://tv.apple.com/br", desktop: true),
        AppInfo(id: "f-hbo", name: "HBO Max", symbol: "popcorn.fill", color: c(0x4B2BA8), url: "https://play.hbomax.com", desktop: true),
        AppInfo(id: "f-disney", name: "Disney+", symbol: "sparkles.tv.fill", color: c(0x16357E), url: "https://www.disneyplus.com/pt-br", desktop: true),
        AppInfo(id: "f-globo", name: "Globoplay", symbol: "play.tv.fill", color: c(0xB8401F), url: "https://globoplay.globo.com", desktop: true),
        AppInfo(id: "f-meus", name: "Meus vídeos", symbol: "iphone.gen3", color: c(0x1E7F5C))
    ]
}

/// Bilheteria: escolher onde está o filme.
final class CinemaPanel: Panel {
    init(pick: @escaping (AppInfo) -> Void) {
        super.init(appID: "cinema", title: "Cinema: onde está o filme?", size: CGSize(width: 1100, height: 770), width: 0.62)
        let w = (content.bounds.width - 3 * 14 - 12) / 4, h: CGFloat = 248
        for (i, a) in AppInfo.films.enumerated() {
            let b = VButton.tile(a.name, a.symbol, 0, 0, CGRect(x: 6 + CGFloat(i % 4) * (w + 14), y: 8 + CGFloat(i / 4) * (h + 14), width: w, height: h)) { pick(a) }
            b.layer.sublayers?.first(where: { $0 is CAGradientLayer })?.removeFromSuperlayer()
            b.base = a.color; b.pop = true
            content.addSubview(b)
        }
        let l = UILabel(frame: CGRect(x: 20, y: 2 * h + 30, width: content.bounds.width - 40, height: 84))
        l.text = "YouTube e Meus vídeos são os mais garantidos. Os outros pedem a sua conta e podem não liberar o filme fora do aplicativo deles."
        l.numberOfLines = 2; l.textAlignment = .center; l.textColor = UIColor(white: 1, alpha: 0.75); l.font = Style.font(24)
        content.addSubview(l)
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Controles do filme e o mapa das poltronas.
final class CineBar: Panel {
    override var isChromeless: Bool { true }
    struct Actions {
        var play: () -> Void, back: () -> Void, skip: () -> Void, fill: () -> Bool, center: () -> Void, lights: () -> Bool
        var seat: (Int, Int) -> Void, other: () -> Void, menu: () -> Void, leave: () -> Void
    }
    private let map = UIView(), act: Actions
    private var seats: [[VButton]] = []
    private(set) var picking = false

    init(row: Int, seat: Int, canFill: Bool, filled: Bool, _ a: Actions) {
        act = a
        super.init(appID: "controles", title: "", size: CGSize(width: 1100, height: 640), width: 0.62)
        let bar = UIView(frame: CGRect(x: 0, y: 500, width: 1100, height: 132))
        bar.backgroundColor = Style.glass
        bar.layer.cornerRadius = 40; bar.layer.cornerCurve = .continuous
        content.addSubview(bar)
        var fillButton: VButton?
        let items: [(String, String, UIColor, () -> Void)] = [
            ("gobackward.10", "Voltar 10", Style.chip, a.back), ("playpause.fill", "Tocar", Style.accent, a.play), ("goforward.10", "Pular 10", Style.chip, a.skip),
            ("arrow.up.left.and.arrow.down.right", filled ? "Ver o site" : "Só o filme", Style.chip, { fillButton?.superview?.viewWithTag(77).flatMap { $0 as? UILabel }?.text = a.fill() ? "Ver o site" : "Só o filme" }),
            ("chair.fill", "Lugar", Style.chip, { [weak self] in self?.toggleMap() }), ("viewfinder", "Centralizar", Style.chip, a.center), ("lightbulb.fill", "Luzes", Style.chip, { _ = a.lights() }),
            ("film.stack.fill", "Outro", Style.chip, a.other), ("square.grid.3x3.fill", "Menu", Style.chip, a.menu), ("xmark", "Sair", AppInfo.c(0xB3363B), a.leave)
        ]
        let list = items.filter { canFill || $0.0 != "arrow.up.left.and.arrow.down.right" }, step = 1068 / CGFloat(list.count)
        for (i, it) in list.enumerated() {
            let b = VButton(symbol: it.0, size: 30, base: it.2, action: it.3)
            b.accessibilityLabel = it.1
            b.frame = CGRect(x: 16 + CGFloat(i) * step + (step - 84) / 2, y: 12, width: 84, height: 72)
            bar.addSubview(b)
            let l = UILabel(frame: CGRect(x: 16 + CGFloat(i) * step, y: 90, width: step, height: 28))
            l.text = it.1; l.textAlignment = .center; l.textColor = .white; l.font = Style.font(20, .semibold); l.adjustsFontSizeToFitWidth = true
            if it.0.hasPrefix("arrow.up.left") { l.tag = 77; fillButton = b }
            bar.addSubview(l)
        }
        map.frame = CGRect(x: 200, y: 0, width: 700, height: 484)
        map.backgroundColor = Style.glass; map.layer.cornerRadius = 40; map.layer.cornerCurve = .continuous
        map.isHidden = true
        content.addSubview(map)
        let s = UILabel(frame: CGRect(x: 90, y: 18, width: 520, height: 34))
        s.text = "TELA"; s.textAlignment = .center; s.textColor = .black; s.font = Style.font(20, .bold); s.backgroundColor = UIColor(white: 0.92, alpha: 1); s.layer.cornerRadius = 8; s.clipsToBounds = true
        map.addSubview(s)
        for r in CineState.rows.indices {
            var line: [VButton] = []
            for c in CineState.seats.indices {
                let b = VButton(symbol: "chair.fill", size: 32, base: AppInfo.c(0x1C5FA8)) { [weak self] in self?.choose(r, c) }
                b.accessibilityLabel = "Fila \(r + 1), lugar \(c + 1)"
                b.frame = CGRect(x: 60 + CGFloat(c) * 118, y: 68 + CGFloat(r) * 80, width: 104, height: 70)
                map.addSubview(b); line.append(b)
            }
            seats.append(line)
        }
        mark(row, seat)
    }
    required init?(coder: NSCoder) { fatalError() }
    func toggleMap() { picking.toggle(); map.isHidden = !picking }
    private func mark(_ r: Int, _ c: Int) { for (i, l) in seats.enumerated() { for (j, b) in l.enumerated() { b.base = i == r && j == c ? AppInfo.c(0x1FA35B) : AppInfo.c(0x1C5FA8) } } }
    private func choose(_ r: Int, _ c: Int) { mark(r, c); act.seat(r, c) }
}

extension WebPanel: CineSource {
    var canFill: Bool { true }
    /// Acha o vídeo principal da página.
    private static let findJS = "const vs=[...document.querySelectorAll('video')].map(v=>{const r=v.getBoundingClientRect();return [r.width*r.height+(v.paused?0:1e7),v]}).sort((a,b)=>b[0]-a[0]); const v=vs.length?vs[0][1]:null;"
    func cinePlay() { web.evaluateJavaScript("(()=>{\(Self.findJS) if(v){ if(v.paused) v.play(); else v.pause(); } })()") }
    func cineSeek(_ s: Double) {
        // na Netflix o vídeo só aceita as setas do teclado
        web.evaluateJavaScript("""
        (()=>{\(Self.findJS) if(!v) return; if(/netflix/.test(location.host)){ const k=\(s)>0?39:37, n=\(s)>0?'ArrowRight':'ArrowLeft'; for(const t of ['keydown','keyup']) (document.activeElement||document.body).dispatchEvent(new KeyboardEvent(t,{key:n,code:n,keyCode:k,which:k,bubbles:true})); return; }
        v.currentTime=Math.max(0,v.currentTime+(\(s))); })()
        """)
    }
    /// O vídeo cobre a janela inteira; desligar devolve o site como estava.
    func cineFill(_ on: Bool) {
        filled = on
        web.evaluateJavaScript(on ? Self.fillJS : "window.__visaoVolta && window.__visaoVolta()")
    }
    static let fillJS = """
    (()=>{ if(window.__visaoVolta) return true; \(findJS) if(!v) return false; const old=[]; const set=(e,o)=>{ old.push([e,e.getAttribute('style')]); for(const k in o) e.style.setProperty(k,o[k],'important'); };
      set(v,{position:'fixed',left:'0',top:'0',width:'100vw',height:'100vh','max-width':'none','max-height':'none',margin:'0',transform:'none','object-fit':'contain',background:'#000','z-index':'2147483647',opacity:'1',visibility:'visible'});
      for(let a=v.parentElement;a&&a!==document.documentElement;a=a.parentElement) set(a,{transform:'none',filter:'none',perspective:'none',contain:'none','will-change':'auto','clip-path':'none',overflow:'visible','z-index':'2147483646',opacity:'1','backdrop-filter':'none','container-type':'normal'});
      const s=document.createElement('style'); s.textContent='html,body{overflow:hidden!important;background:#000!important}'; document.head.appendChild(s);
      window.__visaoVolta=()=>{ for(const [e,t] of old.reverse()){ if(t===null) e.removeAttribute('style'); else e.setAttribute('style',t); } s.remove(); window.__visaoVolta=null; }; return true; })()
    """
    /// Tem um filme tocando? Então ele ocupa a tela sozinho.
    func cineWatch(_ done: @escaping (Bool) -> Void) {
        web.evaluateJavaScript("(()=>{\(Self.findJS) return !!v && !v.paused && v.currentTime>1.5 && v.getBoundingClientRect().width>innerWidth*0.5 && !(v.duration<61) })()") { r, _ in done(r as? Bool == true) }
    }
    /// O iPhone libera filme protegido dentro desta janela?
    func protectedOK(_ done: @escaping (Bool) -> Void) {
        web.callAsyncJavaScript("""
        if(!navigator.requestMediaKeySystemAccess) return false;
        for(const k of ['com.apple.fps','com.apple.fps.1_0']){ try{ await navigator.requestMediaKeySystemAccess(k,[{initDataTypes:['sinf','skd','cenc'],videoCapabilities:[{contentType:'video/mp4; codecs="avc1.42E01E"'}]}]); return true; }catch(e){} } return false;
        """, arguments: [:], in: nil, in: .page) { r in if case .success(let v) = r { done(v as? Bool == true) } else { done(false) } }
    }
    /// O iPhone chama o tocador de vídeo por outro nome; alguns sites só procuram o nome antigo.
    static let mediaJS = "(()=>{ if(!window.MediaSource && window.ManagedMediaSource) window.MediaSource = window.ManagedMediaSource; if(!window.SourceBuffer && window.ManagedSourceBuffer) window.SourceBuffer = window.ManagedSourceBuffer; })()"
}
