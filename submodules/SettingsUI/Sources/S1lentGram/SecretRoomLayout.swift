import CoreGraphics

/// Geometry shared by the secret-room overlay and its unit tests.
enum S1lentGramSecretRoomLayout {
    static func eyeFrame(in containerSize: CGSize, artworkSize: CGSize) -> CGRect {
        guard containerSize.width > 0, containerSize.height > 0,
              artworkSize.width > 0, artworkSize.height > 0 else {
            return .zero
        }

        let scale = min(containerSize.width / artworkSize.width, containerSize.height / artworkSize.height)
        let fittedSize = CGSize(width: artworkSize.width * scale, height: artworkSize.height * scale)
        let origin = CGPoint(
            x: (containerSize.width - fittedSize.width) * 0.5,
            y: (containerSize.height - fittedSize.height) * 0.5
        )
        let eyeSize = CGSize(width: fittedSize.width * 0.54, height: fittedSize.width * 0.432)

        return CGRect(
            x: origin.x + (fittedSize.width - eyeSize.width) * 0.5,
            y: origin.y + fittedSize.height * 0.82 - eyeSize.height * 0.5,
            width: eyeSize.width,
            height: eyeSize.height
        )
    }
}
