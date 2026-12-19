import UIKit
import ImageIO
import Display

/// Full-screen S1lentGram hidden room. The original console artwork is kept as
/// a bundled background image; the lower eye is a real animated GIF resource.
@MainActor
public final class S1lentGramSecretRoomViewController: ViewController {
    private let consoleImageView = UIImageView()
    private let eyeImageView = UIImageView()
    private let consoleArtworkSize = CGSize(width: 851.0, height: 1847.0)

    public init() {
        super.init(navigationBarPresentationData: nil)
        self.title = "Hidden Room"
        self.modalPresentationStyle = .fullScreen
    }

    required public init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var prefersStatusBarHidden: Bool { true }

    public override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .black
        let dismissGesture = UISwipeGestureRecognizer(target: self, action: #selector(self.dismissSecretRoom))
        dismissGesture.direction = .down
        self.view.addGestureRecognizer(dismissGesture)

        self.consoleImageView.translatesAutoresizingMaskIntoConstraints = false
        self.consoleImageView.contentMode = .scaleAspectFit
        self.consoleImageView.backgroundColor = .black
        if let url = Bundle.main.url(forResource: "S1lentGramSecretRoom", withExtension: "png"),
           let image = UIImage(contentsOfFile: url.path) {
            self.consoleImageView.image = image
        }
        self.view.addSubview(self.consoleImageView)

        self.eyeImageView.translatesAutoresizingMaskIntoConstraints = false
        self.eyeImageView.contentMode = .scaleAspectFit
        self.eyeImageView.backgroundColor = .clear
        self.eyeImageView.clipsToBounds = true
        if let url = Bundle.main.url(forResource: "S1lentGramSecretEye", withExtension: "gif") {
            self.eyeImageView.image = Self.animatedImage(contentsOf: url)
        }
        self.view.addSubview(self.eyeImageView)

        NSLayoutConstraint.activate([
            self.consoleImageView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.consoleImageView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.consoleImageView.topAnchor.constraint(equalTo: self.view.topAnchor),
            self.consoleImageView.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),

        ])
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = self.view.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        let scale = min(bounds.width / self.consoleArtworkSize.width, bounds.height / self.consoleArtworkSize.height)
        let artworkSize = CGSize(width: self.consoleArtworkSize.width * scale, height: self.consoleArtworkSize.height * scale)
        let artworkOrigin = CGPoint(x: (bounds.width - artworkSize.width) * 0.5, y: (bounds.height - artworkSize.height) * 0.5)
        let eyeSize = CGSize(width: artworkSize.width * 0.54, height: artworkSize.width * 0.432)
        self.eyeImageView.frame = CGRect(
            x: artworkOrigin.x + (artworkSize.width - eyeSize.width) * 0.5,
            y: artworkOrigin.y + artworkSize.height * 0.82 - eyeSize.height * 0.5,
            width: eyeSize.width,
            height: eyeSize.height
        )
    }

    @objc private func dismissSecretRoom() {
        self.dismiss(animated: true)
    }

    private static func animatedImage(contentsOf url: URL) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        var frames: [UIImage] = []
        var totalDuration: TimeInterval = 0

        for index in 0..<CGImageSourceGetCount(source) {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: cgImage))

            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let unclamped = gif?[kCGImagePropertyGIFUnclampedDelayTime] as? TimeInterval
            let clamped = gif?[kCGImagePropertyGIFDelayTime] as? TimeInterval
            totalDuration += max(unclamped ?? clamped ?? 0.04, 0.02)
        }

        guard !frames.isEmpty else { return nil }
        return UIImage.animatedImage(with: frames, duration: totalDuration)
    }
}
