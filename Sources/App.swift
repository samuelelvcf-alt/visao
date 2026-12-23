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
        title.text = "Visão"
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
        Controle: mire com a cabeça e aperte o botão para clicar.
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
    @objc private func vr() { go(true) }
    @objc private func hand() { go(false) }
    private func go(_ v: Bool) {
        let w = WorldController(vr: v, demo: nil)
        w.modalPresentationStyle = .fullScreen
        present(w, animated: false)
    }
}
