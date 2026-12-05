import UIKit

final class ExternalDisplaySceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var timer: Timer?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let screen = windowScene.screen
        let modes = screen.availableModes.map { mode in
            "\(Int(mode.size.width))x\(Int(mode.size.height)) aspect \(mode.pixelAspectRatio)"
        }.joined(separator: "; ")
        ProbeLog.shared.add(
            "external scene role=\(session.role.rawValue) bounds=\(Int(screen.bounds.width))x\(Int(screen.bounds.height)) scale=\(screen.scale) nativeScale=\(screen.nativeScale) modes=\(modes.isEmpty ? "none" : modes)"
        )
        let root = ExternalProbeView()
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = ExternalProbeController(root: root)
        window.frame = windowScene.coordinateSpace.bounds
        self.window = window
        window.makeKeyAndVisible()
        let timer = Timer(timeInterval: 1.0 / 10.0, repeats: true) { _ in
            root.imageView.image = SessionHub.shared.session.frameImage
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        timer?.invalidate()
        timer = nil
        ProbeLog.shared.add("external scene disconnected")
    }
}

final class ExternalProbeController: UIViewController {
    let root: ExternalProbeView

    init(root: ExternalProbeView) {
        self.root = root
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        view = root
    }
}

final class ExternalProbeView: UIView {
    let imageView = UIImageView()
    private let caption = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        isMultipleTouchEnabled = true
        imageView.contentMode = .scaleAspectFit
        imageView.frame = bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(imageView)
        caption.text = "External display probe. This surface is non-interactive. Touches, if any, are logged."
        caption.textColor = .white
        caption.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        caption.numberOfLines = 0
        caption.font = .preferredFont(forTextStyle: .callout)
        caption.translatesAutoresizingMaskIntoConstraints = false
        addSubview(caption)
        NSLayoutConstraint.activate([
            caption.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            caption.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            caption.topAnchor.constraint(equalTo: topAnchor, constant: 24)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        ProbeLog.shared.add("external touch began count=\(touches.count)")
        super.touchesBegan(touches, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        ProbeLog.shared.add("external touch ended count=\(touches.count)")
        super.touchesEnded(touches, with: event)
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        ProbeLog.shared.add("external press began count=\(presses.count)")
        super.pressesBegan(presses, with: event)
    }
}
