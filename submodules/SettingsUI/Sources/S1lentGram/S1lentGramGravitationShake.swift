import CoreMotion
import QuartzCore
import UIKit

/// User-configurable settings for the device-shake interface effect.
public struct S1lentGramGravitationShakeSettings: Equatable, Sendable {
    public var enabled: Bool
    public var gravityEnabled: Bool
    public var intensity: Double
    public var sensitivity: Double
    public var hapticsEnabled: Bool

    public init(
        enabled: Bool = false,
        gravityEnabled: Bool = true,
        intensity: Double = 0.65,
        sensitivity: Double = 0.8,
        hapticsEnabled: Bool = true
    ) {
        self.enabled = enabled
        self.gravityEnabled = gravityEnabled
        self.intensity = min(max(intensity, 0.2), 1.0)
        self.sensitivity = min(max(sensitivity, 0.45), 1.8)
        self.hapticsEnabled = hapticsEnabled
    }

    public static let defaultValue = S1lentGramGravitationShakeSettings()
}

/// Detects a deliberate device shake and gives the app content a short,
/// spring-like gravitational displacement. Motion updates only run while the
/// feature is enabled and the app is active.
@MainActor
public final class S1lentGramGravitationShakeController {
    public static let shared = S1lentGramGravitationShakeController()

    private let motionManager = CMMotionManager()
    private let defaults = UserDefaults.standard
    private weak var rootView: UIView?
    private var settings = S1lentGramGravitationShakeSettings.defaultValue
    private var previousAcceleration: (x: Double, y: Double, z: Double)?
    private var lastShakeTime: CFTimeInterval = 0

    private let enabledKey = "S1lentGram.GravitationShake.Enabled.v1"
    private let gravityEnabledKey = "S1lentGram.GravitationShake.GravityEnabled.v1"
    private let intensityKey = "S1lentGram.GravitationShake.Intensity.v1"
    private let sensitivityKey = "S1lentGram.GravitationShake.Sensitivity.v1"
    private let hapticsKey = "S1lentGram.GravitationShake.Haptics.v1"
    private let animationKey = "S1lentGram.GravitationShake.Animation"

    private init() {
        self.settings = self.loadSettings()
    }

    public func currentSettings() -> S1lentGramGravitationShakeSettings {
        return self.loadSettings()
    }

    public func updateSettings(_ settings: S1lentGramGravitationShakeSettings) {
        let normalized = S1lentGramGravitationShakeSettings(
            enabled: settings.enabled,
            gravityEnabled: settings.gravityEnabled,
            intensity: settings.intensity,
            sensitivity: settings.sensitivity,
            hapticsEnabled: settings.hapticsEnabled
        )
        self.settings = normalized
        self.defaults.set(normalized.enabled, forKey: self.enabledKey)
        self.defaults.set(normalized.gravityEnabled, forKey: self.gravityEnabledKey)
        self.defaults.set(normalized.intensity, forKey: self.intensityKey)
        self.defaults.set(normalized.sensitivity, forKey: self.sensitivityKey)
        self.defaults.set(normalized.hapticsEnabled, forKey: self.hapticsKey)

        if normalized.enabled && normalized.gravityEnabled {
            self.startMotionUpdatesIfNeeded()
        } else {
            self.stopMotionUpdates()
            self.rootView?.layer.removeAnimation(forKey: self.animationKey)
        }
    }

    public func attach(to rootView: UIView) {
        self.rootView = rootView
        self.settings = self.loadSettings()
        self.startMotionUpdatesIfNeeded()
    }

    public func pause() {
        self.stopMotionUpdates()
    }

    public func preview() {
        guard self.settings.enabled, self.settings.gravityEnabled else { return }
        self.performEffect(x: 0.8, y: -0.45)
    }

    private func loadSettings() -> S1lentGramGravitationShakeSettings {
        let gravityEnabled = self.defaults.object(forKey: self.gravityEnabledKey) == nil
            ? true
            : self.defaults.bool(forKey: self.gravityEnabledKey)
        let intensity = self.defaults.object(forKey: self.intensityKey) == nil
            ? S1lentGramGravitationShakeSettings.defaultValue.intensity
            : self.defaults.double(forKey: self.intensityKey)
        let sensitivity = self.defaults.object(forKey: self.sensitivityKey) == nil
            ? S1lentGramGravitationShakeSettings.defaultValue.sensitivity
            : self.defaults.double(forKey: self.sensitivityKey)
        let enabled = self.defaults.object(forKey: self.enabledKey) == nil
            ? false
            : self.defaults.bool(forKey: self.enabledKey)
        let hapticsEnabled = self.defaults.object(forKey: self.hapticsKey) == nil
            ? true
            : self.defaults.bool(forKey: self.hapticsKey)

        return S1lentGramGravitationShakeSettings(
            enabled: enabled,
            gravityEnabled: gravityEnabled,
            intensity: intensity,
            sensitivity: sensitivity,
            hapticsEnabled: hapticsEnabled
        )
    }

    private func startMotionUpdatesIfNeeded() {
        guard self.settings.enabled, self.settings.gravityEnabled, self.motionManager.isAccelerometerAvailable else {
            self.stopMotionUpdates()
            return
        }
        guard !self.motionManager.isAccelerometerActive else {
            return
        }

        self.previousAcceleration = nil
        self.motionManager.accelerometerUpdateInterval = 1.0 / 30.0
        self.motionManager.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let acceleration = data?.acceleration else {
                return
            }
            let x = acceleration.x
            let y = acceleration.y
            let z = acceleration.z
            Task { @MainActor [weak self] in
                self?.handleAcceleration(x: x, y: y, z: z)
            }
        }
    }

    private func stopMotionUpdates() {
        if self.motionManager.isAccelerometerActive {
            self.motionManager.stopAccelerometerUpdates()
        }
        self.previousAcceleration = nil
    }

    private func handleAcceleration(x: Double, y: Double, z: Double) {
        guard self.settings.enabled, self.settings.gravityEnabled else {
            return
        }

        guard let previous = self.previousAcceleration else {
            self.previousAcceleration = (x, y, z)
            return
        }
        self.previousAcceleration = (x, y, z)

        let deltaX = x - previous.x
        let deltaY = y - previous.y
        let deltaZ = z - previous.z
        let accelerationDelta = sqrt(deltaX * deltaX + deltaY * deltaY + deltaZ * deltaZ)
        let totalAcceleration = sqrt(x * x + y * y + z * z)
        let gravityDeviation = abs(totalAcceleration - 1.0)
        let shakeStrength = max(accelerationDelta, gravityDeviation)

        guard shakeStrength >= self.settings.sensitivity else {
            return
        }

        let now = CACurrentMediaTime()
        guard now - self.lastShakeTime >= 0.85 else {
            return
        }
        self.lastShakeTime = now
        self.performEffect(x: x, y: y)
    }

    private func performEffect(x: Double, y: Double) {
        guard let rootView = self.rootView,
              rootView.layer.animation(forKey: self.animationKey) == nil else {
            return
        }

        let intensity = self.settings.intensity
        let directionX = x >= 0.0 ? -1.0 : 1.0
        let directionY = y >= 0.0 ? -1.0 : 1.0
        let amplitude = 3.0 + intensity * 9.0
        let rotation = 0.004 + intensity * 0.014
        let keyTimes: [NSNumber] = [0.0, 0.24, 0.52, 0.76, 1.0]

        let horizontal = CAKeyframeAnimation(keyPath: "transform.translation.x")
        horizontal.values = [
            0.0,
            directionX * amplitude,
            -directionX * amplitude * 0.42,
            directionX * amplitude * 0.14,
            0.0
        ].map { NSNumber(value: $0) }
        horizontal.keyTimes = keyTimes
        horizontal.isAdditive = true

        let vertical = CAKeyframeAnimation(keyPath: "transform.translation.y")
        vertical.values = [
            0.0,
            directionY * amplitude * 0.62,
            -directionY * amplitude * 0.26,
            directionY * amplitude * 0.08,
            0.0
        ].map { NSNumber(value: $0) }
        vertical.keyTimes = keyTimes
        vertical.isAdditive = true

        let tilt = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        tilt.values = [
            0.0,
            directionX * rotation,
            -directionX * rotation * 0.45,
            directionX * rotation * 0.12,
            0.0
        ].map { NSNumber(value: $0) }
        tilt.keyTimes = keyTimes
        tilt.isAdditive = true

        let group = CAAnimationGroup()
        group.animations = [horizontal, vertical, tilt]
        group.duration = 0.56
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = true
        rootView.layer.add(group, forKey: self.animationKey)

        if self.settings.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
    }
}
