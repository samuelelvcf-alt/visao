import AVFoundation
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.overrideUserInterfaceStyle = .dark
        let d = UserDefaults.standard
        if let demo = d.string(forKey: "demo") {
            w.rootViewController = WorldController(vr: d.bool(forKey: "vr"), demo: demo)
        } else { w.rootViewController = StartController() }
        w.makeKeyAndVisible()
        window = w
        return true
    }
}

final class StartController: UIViewController {
    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscapeRight }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = AppInfo.c(0x14161C)
        let title = UILabel()
        title.text = "Vision"
        title.font = Style.font(54, .bold)
        title.textColor = .white
        let help = UILabel()
        help.numberOfLines = 0
        help.font = Style.font(16, .regular)
        help.textColor = UIColor(white: 1, alpha: 0.75)
        help.text = """
        Mão aberta e parada: abre o menu.
        Indicador apontado e afundar o dedo: clica.
        Pinça na barra de baixo: move a janela.
        Pinça no meio da janela: rola a página.
        No óculos, segure o dedo na tela para voltar ao modo na mão.
        """
        func button(_ t: String, _ main: Bool, _ s: Selector) -> UIButton {
            var c = UIButton.Configuration.filled()
            var a = AttributedString(t)
            a.font = Style.font(19, .semibold)
            c.attributedTitle = a
            c.baseBackgroundColor = main ? Style.accent : UIColor(white: 1, alpha: 0.14)
            c.baseForegroundColor = main ? .black : .white
            c.cornerStyle = .capsule
            let b = UIButton(configuration: c)
            b.addTarget(self, action: s, for: .touchUpInside)
            b.heightAnchor.constraint(equalToConstant: 58).isActive = true
            return b
        }
        let texts = UIStackView(arrangedSubviews: [title, help])
        texts.axis = .vertical
        texts.spacing = 14
        let buttons = UIStackView(arrangedSubviews: [button("Usar no óculos", true, #selector(vr)), button("Usar na mão", false, #selector(hand))])
        buttons.axis = .vertical
        buttons.spacing = 14
        buttons.widthAnchor.constraint(equalToConstant: 260).isActive = true
        let row = UIStackView(arrangedSubviews: [texts, buttons])
        row.spacing = 48
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(row)
        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            row.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            row.widthAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.widthAnchor, constant: -32)
        ])
    }
    // MARK: abrir direto no óculos

    private static var opened = false
    private var count: Timer?
    private let note = UILabel(), direct = UIButton(type: .system)
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        note.font = Style.font(17, .semibold); note.textColor = Style.accent; note.textAlignment = .center
        note.frame = CGRect(x: 0, y: view.bounds.height - 96, width: view.bounds.width, height: 30); view.addSubview(note)
        direct.frame = CGRect(x: view.bounds.midX - 190, y: view.bounds.height - 60, width: 380, height: 40)
        direct.titleLabel?.font = Style.font(15, .medium); direct.setTitleColor(UIColor(white: 1, alpha: 0.7), for: .normal)
        direct.removeTarget(nil, action: nil, for: .allEvents); direct.addTarget(self, action: #selector(flip), for: .touchUpInside); view.addSubview(direct)
        label()
        // só na primeira vez que abre, e depois que a câmera já foi liberada com o dedo
        guard !Self.opened, Settings.shared.direct, AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        var n = 4
        let tick = { [weak self] in
            n -= 1; self?.note.text = "Abrindo no óculos em \(n)…  toque na tela para ficar aqui"
            if n <= 0 { self?.stop(); self?.go(true) }
        }
        tick(); count = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in tick() }
    }
    private func stop() { count?.invalidate(); count = nil; note.text = "" }
    private func label() { direct.setTitle(Settings.shared.direct ? "Abrir sempre direto no óculos: ligado" : "Abrir sempre direto no óculos: desligado", for: .normal) }
    @objc private func flip() { stop(); Settings.shared.direct.toggle(); label() }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { stop() }
    @objc private func vr() { go(true) }
    @objc private func hand() { go(false) }
    private func go(_ v: Bool) {
        stop(); Self.opened = true
        let w = WorldController(vr: v, demo: nil)
        w.modalPresentationStyle = .fullScreen
        present(w, animated: false)
    }
}
