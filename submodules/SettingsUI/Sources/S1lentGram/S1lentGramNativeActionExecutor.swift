import UIKit
import UserNotifications

/// Executes a small, permission-checked set of declarative native iOS actions returned by Python plugins.
@MainActor
public enum S1lentGramNativeActionExecutor {
    public static func execute(
        _ action: [String: Any],
        pluginID: String,
        permissionStore: S1lentGramPluginPermissionStore,
        presenter: UIViewController,
        fallbackTitle: String
    ) {
        Task { @MainActor in
            do {
                if let required = action["required_permission"] as? String {
                    let grants = try await permissionStore.grantedCapabilities(for: pluginID)
                    guard grants.contains(where: { $0.rawValue == required }) else {
                        throw NSError(
                            domain: "S1lentGramNativeAPI",
                            code: 403,
                            userInfo: [NSLocalizedDescriptionKey: "Плагину не выдано разрешение: \(required)"]
                        )
                    }
                }
                guard let name = action["__s1lentgram_native_action__"] as? String else {
                    throw NativeActionError.invalidPayload
                }
                switch name {
                case "copy_text":
                    guard let text = action["text"] as? String else { throw NativeActionError.invalidPayload }
                    UIPasteboard.general.string = text
                    Self.showMessage("Текст скопирован.", on: presenter)
                case "open_url":
                    guard let raw = action["url"] as? String,
                          let url = URL(string: raw),
                          ["http", "https", "tg"].contains(url.scheme?.lowercased() ?? ""),
                          url.host != nil else { throw NativeActionError.invalidPayload }
                    UIApplication.shared.open(url, options: [:], completionHandler: nil)
                case "haptic":
                    let style = action["style"] as? String ?? "medium"
                    switch style {
                    case "success": UINotificationFeedbackGenerator().notificationOccurred(.success)
                    case "warning": UINotificationFeedbackGenerator().notificationOccurred(.warning)
                    case "error": UINotificationFeedbackGenerator().notificationOccurred(.error)
                    case "light": UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    case "heavy": UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                    case "soft":
                        if #available(iOS 13.0, *) { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
                    case "rigid":
                        if #available(iOS 13.0, *) { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
                    default: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    }
                case "show_alert":
                    let alert = UIAlertController(
                        title: (action["title"] as? String) ?? fallbackTitle,
                        message: (action["message"] as? String) ?? "",
                        preferredStyle: .alert
                    )
                    alert.addAction(UIAlertAction(title: "ОК", style: .default))
                    presenter.present(alert, animated: true)
                case "share_text":
                    guard let text = action["text"] as? String else { throw NativeActionError.invalidPayload }
                    let controller = UIActivityViewController(activityItems: [text], applicationActivities: nil)
                    if let popover = controller.popoverPresentationController {
                        popover.sourceView = presenter.view
                        popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
                    }
                    presenter.present(controller, animated: true)
                case "show_notification":
                    guard let title = action["title"] as? String,
                          let body = action["body"] as? String else { throw NativeActionError.invalidPayload }
                    let center = UNUserNotificationCenter.current()
                    let authorized = try await Self.ensureNotificationAuthorization(center)
                    guard authorized else {
                        throw NSError(
                            domain: "S1lentGramNativeAPI",
                            code: 403,
                            userInfo: [NSLocalizedDescriptionKey: "Разреши уведомления для S1lentGram в настройках iOS."]
                        )
                    }
                    let content = UNMutableNotificationContent()
                    content.title = title
                    content.body = body
                    content.sound = .default
                    let identifier = (action["identifier"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
                    let request = UNNotificationRequest(
                        identifier: identifier,
                        content: content,
                        trigger: nil
                    )
                    try await Self.addNotificationRequest(request, to: center)
                default:
                    throw NativeActionError.unsupportedAction(name)
                }
            } catch {
                Self.showMessage(String(describing: error), on: presenter, title: "Ошибка команды плагина")
            }
        }
    }

    private static func ensureNotificationAuthorization(_ center: UNUserNotificationCenter) async throws -> Bool {
        let settings: UNNotificationSettings = await withCheckedContinuation { continuation in
            center.getNotificationSettings { continuation.resume(returning: $0) }
        }
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return try await withCheckedThrowingContinuation { continuation in
                center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: granted)
                    }
                }
            }
        default:
            return false
        }
    }

    private static func addNotificationRequest(_ request: UNNotificationRequest, to center: UNUserNotificationCenter) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            center.add(request) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    private static func showMessage(_ message: String, on presenter: UIViewController, title: String = "S1lentGram") {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        presenter.present(alert, animated: true)
    }

    private enum NativeActionError: Error {
        case invalidPayload
        case unsupportedAction(String)
    }
}
