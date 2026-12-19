import UIKit
import ImageIO
import Display

/// Full-screen S1lentGram hidden room. The original console artwork is kept as
/// a bundled background image; the lower eye is a real animated GIF resource.
@MainActor
public final class S1lentGramSecretRoomViewController: ViewController {
    private let consoleImageView = UIImageView()
    private let eyeImageView = UIImageView()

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
        self.eyeImageView.backgroundColor = .black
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

            // Align the animated 400x320 eye with the lower-eye artwork in the 851x1847 console image.
            self.eyeImageView.centerXAnchor.constraint(equalTo: self.view.centerXAnchor, constant: self.view.bounds.width * 0.007),
            self.eyeImageView.centerYAnchor.constraint(equalTo: self.view.heightAnchor, multiplier: 0.82),
            self.eyeImageView.widthAnchor.constraint(equalTo: self.view.widthAnchor, multiplier: 0.54),
            self.eyeImageView.heightAnchor.constraint(equalTo: self.eyeImageView.widthAnchor, multiplier: 0.8)
        ])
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
