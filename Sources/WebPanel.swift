import UIKit
import WebKit

/// Site de verdade dentro da janela (YouTube, WhatsApp Web, Spotify...).
final class WebPanel: Panel, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    let web: WKWebView
    var onNeedsKeyboard: ((WebPanel) -> Void)?
    /// Cinema, ou ajuda para entrar no WhatsApp.
    var onExtra: ((WebPanel) -> Void)?
    var onLoggedOut: ((WebPanel) -> Void)?
    private var asked = false

    static let desktopUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Safari/605.1.15"

    /// O filme está ocupando a janela toda.
    var filled = false
    init(app: AppInfo, url: URL, wide: Bool = false) {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.applicationNameForUserAgent = "Version/18.5 Mobile/15E148 Safari/604.1"
        c.defaultWebpagePreferences.preferredContentMode = app.desktop ? .desktop : .mobile
        c.userContentController.addUserScript(WKUserScript(source: Self.noKeyboardJS, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        c.userContentController.addUserScript(WKUserScript(source: Self.mediaJS, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        web = WKWebView(frame: .zero, configuration: c)
        let size = wide ? CGSize(width: 1308, height: 720 + Panel.top + 14 + Panel.grip) : app.portrait ? CGSize(width: 520, height: 900) : CGSize(width: 1040, height: 760)
        super.init(appID: app.id, title: app.name, size: size, width: app.portrait ? 0.34 : 0.62, tools: app.portrait ? 3 : 4)
        web.frame = content.bounds
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.isOpaque = false
        web.backgroundColor = .black
        if app.desktop { web.customUserAgent = Self.desktopUA }
        content.addSubview(web)
        addTool("keyboard", slot: 0) { [weak self] in guard let self else { return }; self.onNeedsKeyboard?(self) }
        addTool("arrow.clockwise", slot: 1) { [weak self] in if self?.appID != "notas" { self?.web.reload() } }
        addTool("chevron.left", slot: 2) { [weak self] in self?.web.goBack() }
        if !app.portrait { addTool(app.id == "whatsapp" ? "link" : "tv.fill", slot: 3) { [weak self] in guard let self else { return }; self.onExtra?(self) } }
        c.userContentController.add(WeakHandler(self), name: "teclado")
        SystemKeyboard.block(in: web)
        if app.id == "notas" { web.loadHTMLString(Notes.page, baseURL: Notes.base) } else { web.load(URLRequest(url: url)) }
    }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        SystemKeyboard.block(in: w)
        guard appID == "whatsapp", !asked else { return }
        for t in [1.5, 5.0, 12, 25] { DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in self?.checkLogin() } }
    }
    private static let byNumberJS = """
    (function(go){ const l = [...document.querySelectorAll('button,[role=button],a,span,div')].filter(e => e.textContent.length < 70 && /n[úu]mero de (telefone|celular)|phone number/i.test(e.textContent));
      if (!l.length) return false; if (go) { const e = l[l.length - 1]; (e.closest('button,[role=button],a') || e).click(); } return true; })
    """
    private func checkLogin() {
        guard !asked else { return }
        // no iPhone ele primeiro pede para baixar o app: segue direto para o WhatsApp Web
        web.evaluateJavaScript("""
        (function(){ const l = [...document.querySelectorAll('a,button,[role=button]')].filter(e => e.textContent.length < 60 && /continu.*whatsapp web/i.test(e.textContent)); if (l.length) l[l.length - 1].click(); })()
        """)
        web.evaluateJavaScript(Self.byNumberJS + "(false)") { [weak self] r, _ in
            if let self, r as? Bool == true, !self.asked { self.asked = true; self.onLoggedOut?(self) }
        }
    }
    func enterByNumber(_ done: @escaping (Bool) -> Void) { web.evaluateJavaScript(Self.byNumberJS + "(true)") { r, _ in done(r as? Bool == true) } }
    /// Código de 8 letras que o WhatsApp mostra, sem traço.
    func linkCode(_ done: @escaping (String?) -> Void) {
        web.evaluateJavaScript("""
        (function(){ const e = document.querySelector('[data-link-code]'); if (e) return e.getAttribute('data-link-code').replace(/[^A-Za-z0-9]/g, '');
          const m = document.body.innerText.replace(/[ \\n\\t]+/g, ' ').match(/(?:^| )((?:[A-Z0-9] ?){4}-? ?(?:[A-Z0-9] ?){3}[A-Z0-9])(?= |$)/); return m ? m[1].replace(/[^A-Z0-9]/g, '') : null; })()
        """) { r, _ in done((r as? String).flatMap { $0.count == 8 ? $0 : nil }) }
    }

    /// O site avisou que um campo de texto foi aberto.
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { onNeedsKeyboard?(self) }

    /// Pede ao site para não chamar o teclado do iPhone e avisa quando um campo é tocado.
    private static let noKeyboardJS = """
    (function(){
      let touched = 0;
      // sem o zoom automático do iPhone ao tocar num campo: ele tirava os cliques do lugar
      const still = () => { for (const m of document.querySelectorAll('meta[name=viewport]')) if (!/maximum-scale/.test(m.content)) m.content += ', maximum-scale=1'; };
      document.addEventListener('DOMContentLoaded', still); window.addEventListener('load', still);
      const field = e => e && e.nodeType === 1 && (e.isContentEditable || e.tagName === 'TEXTAREA' || (e.tagName === 'INPUT' && !/^(checkbox|radio|button|submit|range|file|color|image|reset)$/.test(e.type)));
      const mark = e => { if (field(e) && e.getAttribute('inputmode') !== 'none') e.setAttribute('inputmode', 'none'); };
      for (const t of ['pointerdown', 'touchstart', 'mousedown']) document.addEventListener(t, v => { touched = Date.now(); v.composedPath().slice(0, 4).forEach(mark); }, true);
      document.addEventListener('focusin', v => { const e = v.composedPath()[0]; mark(e);
        if (field(e) && Date.now() - touched < 1500) window.webkit.messageHandlers.teclado.postMessage(1); }, true);
    })();
    """
    required init?(coder: NSCoder) { fatalError() }

    private func addTool(_ symbol: String, slot: Int, _ a: @escaping () -> Void) {
        let b = VButton(symbol: symbol, size: 20, action: a)
        b.frame = CGRect(x: bounds.width - 16 - 60 * CGFloat(3 + slot) + 4, y: 10, width: 52, height: 52)
        addSubview(b)
    }

    // Links que abririam outra aba abrem na mesma janela.
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if a.targetFrame == nil, a.request.url?.scheme?.hasPrefix("http") == true { w.load(a.request) }
        return nil
    }
    // Não deixa o site pular para fora (abrir o app do YouTube, por exemplo).
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let s = a.request.url?.scheme ?? ""
        decisionHandler(["http", "https", "about", "blob", "data"].contains(s) ? .allow : .cancel)
    }

    private static let clickJS = """
    (function(x, y){
      const vv = window.visualViewport; if (vv) { x += vv.offsetLeft; y += vv.offsetTop; }
      let d = document, e = d.elementFromPoint(x, y), fx = x, fy = y;
      for (let i = 0; e && i < 8; i++) {
        if (e.shadowRoot) { const n = e.shadowRoot.elementFromPoint(fx, fy); if (n && n !== e) { e = n; continue; } }
        if (e.tagName === 'IFRAME') { try { const r = e.getBoundingClientRect(); const n = e.contentDocument.elementFromPoint(fx - r.left, fy - r.top); if (n) { fx -= r.left; fy -= r.top; e = n; continue; } } catch (_) {} }
        break;
      }
      if (!e) return 'nada';
      const w = e.ownerDocument.defaultView;
      const o = {bubbles: true, cancelable: true, composed: true, view: w, clientX: fx, clientY: fy, button: 0, detail: 1};
      const p = Object.assign({pointerId: 1, pointerType: 'touch', isPrimary: true}, o);
      const touch = (t, on) => { try { const k = new Touch({identifier: 1, target: e, clientX: fx, clientY: fy}); e.dispatchEvent(new TouchEvent(t, {bubbles: true, cancelable: true, composed: true, touches: on ? [k] : [], targetTouches: on ? [k] : [], changedTouches: [k]})); } catch (_) {} };
      e.dispatchEvent(new PointerEvent('pointerdown', Object.assign({buttons: 1}, p)));
      touch('touchstart', true);
      e.dispatchEvent(new PointerEvent('pointerup', p));
      touch('touchend', false);
      e.dispatchEvent(new MouseEvent('mousedown', Object.assign({buttons: 1}, o)));
      const f = e.closest('input,textarea,select,[contenteditable=""],[contenteditable="true"],a,button,[tabindex]');
      if (f) f.focus();
      e.dispatchEvent(new MouseEvent('mouseup', o));
      if (e.click) e.click(); else e.dispatchEvent(new MouseEvent('click', o));
      return 'ok';
    })
    """
    private static let editingJS = """
    (function(){ let a = document.activeElement; while (a && a.shadowRoot && a.shadowRoot.activeElement) a = a.shadowRoot.activeElement;
      if (!a) return false; if (a.isContentEditable || a.tagName === 'TEXTAREA') return true;
      return a.tagName === 'INPUT' && !/^(checkbox|radio|button|submit|range|file|color|image|reset)$/.test(a.type); })()
    """

    private func css(_ p: CGPoint) -> CGPoint {
        let q = web.convert(p, from: self), z = max(web.scrollView.zoomScale, 0.01)
        return CGPoint(x: q.x / z, y: q.y / z)
    }

    override func click(at p: CGPoint) {
        guard web.bounds.contains(web.convert(p, from: self)) else { return }
        if filled { cinePlay(); return }
        let q = css(p)
        web.evaluateJavaScript("\(Self.clickJS)(\(q.x), \(q.y))") { [weak self] _, _ in
            // o site pode demorar um instante para abrir o campo de busca
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                guard let self else { return }
                self.web.evaluateJavaScript(Self.editingJS) { r, _ in
                    if r as? Bool == true { self.onNeedsKeyboard?(self) }
                }
            }
        }
    }

    override func scroll(by dy: CGFloat, at p: CGPoint) {
        let q = css(p), z = max(web.scrollView.zoomScale, 0.01)
        // rola a lista que estiver debaixo do dedo; se não houver, rola a página
        web.evaluateJavaScript("""
        (function(x, y, d){ const vv = window.visualViewport; if (vv) { x += vv.offsetLeft; y += vv.offsetTop; } let e = document.elementFromPoint(x, y);
          while (e && e !== document.body && e !== document.documentElement) {
            const s = getComputedStyle(e).overflowY;
            if ((s === 'auto' || s === 'scroll') && e.scrollHeight > e.clientHeight + 4) { e.scrollTop += d; return; }
            e = e.parentElement; }
          window.scrollBy({top: d, behavior: 'instant'}); })(\(q.x), \(q.y), \(-dy / z))
        """)
    }

    func type(_ s: String) {
        guard let d = try? JSONSerialization.data(withJSONObject: [s]), let j = String(data: d, encoding: .utf8) else { return }
        web.evaluateJavaScript("""
        (function(t){ let a = document.activeElement; while (a && a.shadowRoot && a.shadowRoot.activeElement) a = a.shadowRoot.activeElement;
          if (!a || document.execCommand('insertText', false, t)) return;
          if ('value' in a) { const p = a.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
            Object.getOwnPropertyDescriptor(p, 'value').set.call(a, a.value + t); a.dispatchEvent(new Event('input', {bubbles: true})); }
        })(\(j)[0])
        """)
    }

    func backspace() {
        web.evaluateJavaScript("""
        (function(){ let a = document.activeElement; while (a && a.shadowRoot && a.shadowRoot.activeElement) a = a.shadowRoot.activeElement;
          if (!a || document.execCommand('delete')) return;
          if ('value' in a) { const p = a.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
            Object.getOwnPropertyDescriptor(p, 'value').set.call(a, a.value.slice(0, -1)); a.dispatchEvent(new Event('input', {bubbles: true})); }
        })()
        """)
    }

    func enter() {
        web.evaluateJavaScript("""
        (function(){ let a = document.activeElement; while (a && a.shadowRoot && a.shadowRoot.activeElement) a = a.shadowRoot.activeElement;
          if (!a) return; const o = {key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true, cancelable: true, composed: true};
          const go = a.dispatchEvent(new KeyboardEvent('keydown', o)); a.dispatchEvent(new KeyboardEvent('keypress', o)); a.dispatchEvent(new KeyboardEvent('keyup', o));
          if (go && a.form) { if (a.form.requestSubmit) a.form.requestSubmit(); else a.form.submit(); a.blur(); }
        })()
        """)
    }

    override func willClose() {
        web.stopLoading()
        web.loadHTMLString("", baseURL: nil)
    }
}

/// Evita que o site segure a janela na memória depois de fechada.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ t: WKScriptMessageHandler) { target = t }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { target?.userContentController(c, didReceive: m) }
}

/// Troca o teclado do iPhone por um vazio, só dentro das janelas do Vision.
enum SystemKeyboard {
    private static let empty = UIView(frame: .zero)

    static func contentView(of web: WKWebView) -> UIView? {
        web.scrollView.subviews.first { NSStringFromClass(type(of: $0)).contains("WKContentView") }
    }

    static func block(in web: WKWebView) {
        guard let v = contentView(of: web), let base = object_getClass(v) else { return }
        let old = NSStringFromClass(base)
        guard !old.hasSuffix("_SemTeclado") else { return }
        let name = old + "_SemTeclado"
        if let made = NSClassFromString(name) { object_setClass(v, made); return }
        guard let made = objc_allocateClassPair(base, name, 0) else { return }
        let input: @convention(block) (AnyObject) -> UIView? = { _ in empty }
        let bar: @convention(block) (AnyObject) -> UIView? = { _ in nil }
        class_addMethod(made, #selector(getter: UIResponder.inputView), imp_implementationWithBlock(input), "@@:")
        class_addMethod(made, #selector(getter: UIResponder.inputAccessoryView), imp_implementationWithBlock(bar), "@@:")
        objc_registerClassPair(made)
        object_setClass(v, made)
    }
}

/// Teclado que flutua na frente da pessoa.
final class KeyboardPanel: Panel {
    weak var target: WebPanel?
    private let preview = UILabel()
    private var typed = "" { didSet { preview.text = typed.isEmpty ? "Digite…" : typed + "|" } }
    private var letters: [VButton] = []
    private var upper = false { didSet { letters.forEach { $0.label.text = upper ? $0.label.text?.uppercased() : $0.label.text?.lowercased() } } }
    var onDone: (() -> Void)?

    init() {
        super.init(appID: "teclado", title: "Teclado", size: CGSize(width: 1100, height: 590), width: 0.46)
        content.clipsToBounds = false
        preview.frame = CGRect(x: 10, y: 0, width: content.bounds.width - 20, height: 54)
        preview.backgroundColor = UIColor(white: 0, alpha: 0.35)
        preview.layer.cornerRadius = 16
        preview.clipsToBounds = true
        preview.textColor = .white
        preview.font = Style.font(26)
        preview.textAlignment = .center
        content.addSubview(preview)
        let rows = ["1234567890", "qwertyuiop", "asdfghjklç", "zxcvbnm.-@"]
        let w = (content.bounds.width - 20) / 10
        for (r, row) in rows.enumerated() {
            for (i, ch) in row.enumerated() {
                let b = VButton(text: String(ch), size: 32) { [weak self] in self?.key(ch) }
                b.frame = CGRect(x: 10 + CGFloat(i) * w + 4, y: 64 + CGFloat(r) * 72, width: w - 8, height: 64)
                content.addSubview(b)
                if ch.isLetter { letters.append(b) }
            }
        }
        func wide(_ x: CGFloat, _ n: CGFloat, _ sym: String?, _ t: String?, _ c: UIColor, _ a: @escaping () -> Void) {
            let b = VButton(symbol: sym, text: t, size: 26, base: c, action: a)
            b.frame = CGRect(x: 10 + x * w + 4, y: 64 + 4 * 72, width: n * w - 8, height: 64)
            content.addSubview(b)
        }
        wide(0, 1.2, "shift", nil, Style.chip) { [weak self] in self?.upper.toggle() }
        wide(1.2, 5, nil, "espaço", Style.chip) { [weak self] in self?.key(" ") }
        wide(6.2, 1.4, "delete.left", nil, Style.chip) { [weak self] in
            guard let self else { return }
            if !self.typed.isEmpty { self.typed.removeLast() }
            self.target?.backspace()
        }
        wide(7.6, 2.4, nil, "Pesquisar", UIColor(red: 0.05, green: 0.48, blue: 0.95, alpha: 1)) { [weak self] in
            self?.target?.enter()
            self?.typed = ""
            self?.onDone?()
        }
        typed = ""
        let t = VButton(symbol: "table.furniture.fill", text: "Na mesa", size: 22) { [weak self] in if let self, let w = self.target { self.onTable?(w) } }
        t.frame = CGRect(x: bounds.width - 390, y: 10, width: 220, height: 52)
        addSubview(t)
    }
    required init?(coder: NSCoder) { fatalError() }

    func start(for w: WebPanel) { target = w; typed = "" }
    /// Passar o teclado para a mesa de verdade.
    var onTable: ((WebPanel) -> Void)?

    private func key(_ c: Character) {
        let s = upper ? String(c).uppercased() : String(c)
        typed += s
        target?.type(s)
        if upper { upper = false }
    }
}
