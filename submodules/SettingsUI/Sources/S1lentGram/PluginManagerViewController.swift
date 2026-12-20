import UIKit
import Display
import UniformTypeIdentifiers

/// Native iOS screen for reviewing locally imported S1lentGram packages.
/// Python source is executed only after the user grants the requested capabilities.
@MainActor
public final class S1lentGramPluginManagerViewController: ViewController, UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate {
    private enum ManagerError: Error { case storeUnavailable, permissionStoreUnavailable }
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let store: S1lentGramPluginStore?
    private let permissionStore: S1lentGramPluginPermissionStore?
    private var plugins: [S1lentGramPluginStore.InstalledPlugin] = []

    public init() {
        self.store = try? S1lentGramPluginStore()
        self.permissionStore = try? S1lentGramPluginPermissionStore()
        super.init(navigationBarPresentationData: nil)
        self.title = "Управление плагинами"
        self.tabBarItem = nil
    }

    required public init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.reloadPlugins()
        self.activateEnabledPythonPlugins()
    }

    private func activateEnabledPythonPlugins() {
        guard let store = self.store, let permissionStore = self.permissionStore else {
            return
        }
        Task {
            let failed = try? await S1lentGramPythonRuntime.shared.activateEnabledPlugins(
                from: store,
                permissionStore: permissionStore
            )
            if let failed, !failed.isEmpty {
                self.showImportError(NSError(
                    domain: "S1lentGramPluginRuntime",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Не удалось запустить плагины: " + failed.joined(separator: ", ")]
                ))
                self.reloadPlugins()
            }
        }
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .systemBackground

        self.tableView.translatesAutoresizingMaskIntoConstraints = false
        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.tableView.register(UITableViewCell.self, forCellReuseIdentifier: "PluginCell")
        let emptyLabel = UILabel()
        emptyLabel.text = "Плагинов пока нет. Нажми «+», чтобы импортировать файл .plugin."
        emptyLabel.textColor = .secondaryLabel
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.font = .preferredFont(forTextStyle: .body)
        self.tableView.backgroundView = emptyLabel
        self.tableView.tableHeaderView = S1lentGramLogoHeaderView(frame: CGRect(x: 0.0, y: 0.0, width: self.view.bounds.width, height: 154.0))
        self.view.addSubview(self.tableView)

        NSLayoutConstraint.activate([
            self.tableView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            self.tableView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            self.tableView.topAnchor.constraint(equalTo: self.view.topAnchor),
            self.tableView.bottomAnchor.constraint(equalTo: self.view.bottomAnchor)
        ])

        self.navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add,
            target: self,
            action: #selector(self.importPlugin)
        )
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "Скрытая комната",
            style: .plain,
            target: self,
            action: #selector(self.openSecretRoom)
        )
    }

    @objc private func openSecretRoom() {
        let controller = S1lentGramSecretRoomViewController()
        controller.modalPresentationStyle = .fullScreen
        self.present(controller, animated: true)
    }

    @objc private func importPlugin() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        self.present(picker, animated: true)
    }

    public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first, let store = self.store else { return }
        guard url.pathExtension.lowercased() == "plugin" else {
            self.showImportError(S1lentGramPluginImporter.ImportError.unsupportedFileType)
            return
        }
        Task {
            let didStartAccessing = url.startAccessingSecurityScopedResource()
            defer {
                if didStartAccessing {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let fileSize = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard fileSize <= S1lentGramPluginImporter.maximumFileSize else {
                    throw S1lentGramPluginImporter.ImportError.fileTooLarge
                }
                let data = try Data(contentsOf: url)
                let installed = try await store.install(data: data, originalFileName: url.lastPathComponent)
                self.reloadPlugins()
                let prompt = UIAlertController(
                    title: "Плагин установлен",
                    message: "«\(installed.manifest.name)» добавлен. Включить его сейчас?",
                    preferredStyle: .alert
                )
                prompt.addAction(UIAlertAction(title: "Оставить выключенным", style: .cancel))
                prompt.addAction(UIAlertAction(title: "Включить", style: .default) { _ in
                    self.enablePlugin(installed, store: store)
                })
                self.present(prompt, animated: true)
            } catch {
                self.showImportError(error)
            }
        }
    }

    private func reloadPlugins() {
        guard let store = self.store else {
            self.showImportError(ManagerError.storeUnavailable)
            return
        }
        Task {
            do {
                self.plugins = try await store.installedPlugins()
                (self.tableView.backgroundView as? UILabel)?.isHidden = !self.plugins.isEmpty
                self.tableView.reloadData()
            } catch {
                self.showImportError(error)
            }
        }
    }

    private func showImportError(_ error: Error) {
        let message: String
        if let importError = error as? S1lentGramPluginImporter.ImportError {
            switch importError {
            case .fileTooLarge:
                message = "Файл слишком большой. Максимальный размер — 2 МБ."
            case .unreadableText:
                message = "Файл не является корректным текстом UTF-8."
            case .missingIdentifier:
                message = "В файле отсутствует обязательный идентификатор __id__."
            case .invalidIdentifier:
                message = "Идентификатор содержит недопустимые символы или слишком длинный."
            case .missingName:
                message = "В файле отсутствует обязательное название __name__."
            case .unsupportedFileType:
                message = "Выбери файл с расширением .plugin."
            case .unsupportedCapability:
                message = "Плагин запрашивает неизвестное разрешение. Импорт остановлен."
            }
        } else if let storeError = error as? S1lentGramPluginStore.StoreError {
            switch storeError {
            case .duplicateIdentifier:
                message = "Плагин с таким идентификатором уже установлен."
            case .pluginNotFound:
                message = "Плагин больше не найден в хранилище."
            case .invalidIdentifier:
                message = "Идентификатор плагина повреждён или содержит недопустимые символы."
            case .applicationSupportUnavailable:
                message = "iOS не предоставила доступ к локальному хранилищу приложения."
            case .sourceUnavailable:
                message = "Исходный файл плагина не найден или повреждён."
            case .sourceTooLarge:
                message = "Исходный файл плагина превышает допустимый размер."
            }
        } else if let pythonError = error as? S1lentGramPythonRuntime.RuntimeError {
            switch pythonError {
            case .invalidPluginIdentifier:
                message = "У плагина некорректный идентификатор."
            case .sourceTooLarge:
                message = "Python-код плагина превышает допустимый размер."
            case .permissionDenied:
                message = "Для запуска Python-кода не выданы все необходимые разрешения."
            case .pluginNotEnabled:
                message = "Сначала включи этот плагин."
            case .interpreterNotEmbedded:
                message = "В этой сборке ещё не встроен интерпретатор Python."
            case .pythonResourcesBundleNotFound:
                message = "В IPA не найден пакет ресурсов Python."
            case .pythonHomeNotFound:
                message = "Не найдены файлы стандартной библиотеки Python."
            case .applicationPathNotFound:
                message = "Не найдены файлы SDK Python для приложения."
            case .incompatiblePythonVersion:
                message = "Требуется встроенный Python 3.11."
            case .initializationFailed:
                message = "Не удалось запустить интерпретатор Python."
            case .executionFailed:
                message = "Во время выполнения Python-плагина произошла ошибка."
            case let .dependencyInstallationFailed(details):
                message = "Не удалось установить зависимости плагина: " + details
            }
        } else if let managerError = error as? ManagerError {
            switch managerError {
            case .storeUnavailable:
                message = "Не удалось создать локальное хранилище плагинов."
            case .permissionStoreUnavailable:
                message = "Не удалось открыть хранилище разрешений. Плагин не включён."
            }
        } else {
            message = error.localizedDescription
        }
        let alert = UIAlertController(
            title: "Не удалось выполнить действие",
            message: message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.present(alert, animated: true)
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard self.plugins.indices.contains(indexPath.row), let store = self.store else { return }
        let plugin = self.plugins[indexPath.row]
        if plugin.isEnabled {
            Task {
                do {
                    try await S1lentGramPythonRuntime.shared.unloadPlugin(id: plugin.manifest.id)
                    try await store.setEnabled(false, id: plugin.manifest.id)
                    self.reloadPlugins()
                } catch {
                    self.showImportError(error)
                }
            }
        } else {
            self.enablePlugin(plugin, store: store)
        }
        tableView.deselectRow(at: indexPath, animated: true)
    }

    public func showEnablePrompt(forPluginID pluginID: String) {
        guard let store = self.store else {
            self.showImportError(ManagerError.storeUnavailable)
            return
        }
        Task { @MainActor in
            do {
                guard let plugin = try await store.installedPlugins().first(where: { $0.manifest.id == pluginID }) else {
                    throw S1lentGramPluginStore.StoreError.pluginNotFound
                }
                self.enablePlugin(plugin, store: store)
            } catch {
                self.showImportError(error)
            }
        }
    }

    private func enablePlugin(
        _ plugin: S1lentGramPluginStore.InstalledPlugin,
        store: S1lentGramPluginStore
    ) {
        let requested = plugin.manifest.requestedCapabilities
        guard !requested.isEmpty else {
            Task {
                do {
                    try await store.setEnabled(true, id: plugin.manifest.id)
                    self.reloadPlugins()
                } catch {
                    self.showImportError(error)
                }
            }
            return
        }
        guard let permissionStore = self.permissionStore else {
            self.showImportError(ManagerError.permissionStoreUnavailable)
            return
        }
        let permissionNames = requested
            .map { self.permissionDescription($0) }
            .sorted()
            .joined(separator: "\n")
        let pythonWarning = requested.contains(.executePython)
            ? "\n\nВнимание: Python-код выполняется внутри приложения и не изолирован в отдельной песочнице. Разрешай запуск только доверенным плагинам."
            : ""
        let alert = UIAlertController(
            title: "Разрешения плагина",
            message: "«\(plugin.manifest.name)» запрашивает доступ:\n\n\(permissionNames)\(pythonWarning)\n\nРазрешить эти возможности и включить плагин?",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Разрешить и включить", style: .default) { _ in
            Task {
                do {
                    try await permissionStore.setGrantedCapabilities(requested, for: plugin.manifest.id)
                    try await store.setEnabled(true, id: plugin.manifest.id)
                    self.reloadPlugins()
                    if requested.contains(.executePython) {
                        do {
                            try await S1lentGramPythonRuntime.shared.executeInstalledPlugin(
                                pluginID: plugin.manifest.id,
                                from: store,
                                permissionStore: permissionStore
                            )
                        } catch {
                            try? await store.setEnabled(false, id: plugin.manifest.id)
                            self.reloadPlugins()
                            self.showImportError(error)
                        }
                    }
                } catch {
                    self.showImportError(error)
                }
            }
        })
        self.present(alert, animated: true)
    }

    private func permissionDescription(_ capability: S1lentGramPluginCapability) -> String {
        switch capability {
        case .readProfile:
            return "Чтение профиля"
        case .customizeAppearance:
            return "Изменение оформления"
        case .observeChatEvents:
            return "События чатов"
        case .addSettings:
            return "Добавление настроек"
        case .useDeviceMotion:
            return "Датчики движения"
        case .executePython:
            return "Выполнение Python-кода"
        case .clipboardWrite:
            return "Запись в буфер обмена"
        case .openExternalURL:
            return "Открытие внешних ссылок"
        case .deviceHaptics:
            return "Тактильная отдача"
        case .deviceInfoRead:
            return "Информация об устройстве"
        case .systemDialog:
            return "Системные диалоги"
        case .notificationsPost:
            return "Локальные уведомления"
        case .sharePresent:
            return "Системное меню «Поделиться»"
        }
    }

    public func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard self.plugins.indices.contains(indexPath.row) else { return nil }
        let plugin = self.plugins[indexPath.row]
        let delete = UIContextualAction(style: .destructive, title: "Удалить") { [weak self] _, _, completion in
            guard let self, let store = self.store else {
                completion(false)
                return
            }
            let alert = UIAlertController(
                title: "Удалить плагин?",
                message: "«\(plugin.manifest.name)» будет удалён с устройства.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in completion(false) })
            alert.addAction(UIAlertAction(title: "Удалить", style: .destructive) { _ in
                Task {
                    do {
                        try await S1lentGramPythonRuntime.shared.unloadPlugin(id: plugin.manifest.id)
                        try await store.remove(id: plugin.manifest.id)
                        try await self.permissionStore?.removeGrants(for: plugin.manifest.id)
                        self.reloadPlugins()
                        completion(true)
                    } catch {
                        self.showImportError(error)
                        completion(false)
                    }
                }
            })
            self.present(alert, animated: true)
        }
        return UISwipeActionsConfiguration(actions: [delete])
    }

    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.plugins.count
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "PluginCell", for: indexPath)
        let plugin = self.plugins[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = plugin.manifest.name
        let requested = plugin.manifest.requestedCapabilities.map(\.rawValue).sorted()
        let capabilitySummary = requested.isEmpty ? "Без дополнительных разрешений" : "Запрос: " + requested.joined(separator: ", ")
        content.secondaryText = "\(plugin.isEnabled ? "Включён" : "Выключен") • \(plugin.manifest.version) • \(plugin.manifest.author)\n\(capabilitySummary)"
        content.secondaryTextProperties.numberOfLines = 2
        cell.contentConfiguration = content
        cell.accessoryType = .detailButton
        return cell
    }

    public func tableView(_ tableView: UITableView, accessoryButtonTappedForRowWith indexPath: IndexPath) {
        guard self.plugins.indices.contains(indexPath.row) else { return }
        let plugin = self.plugins[indexPath.row]
        guard plugin.isEnabled else {
            self.showImportError(NSError(
                domain: "S1lentGramPluginSettings",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Сначала включи плагин, чтобы открыть его настройки."]
            ))
            return
        }
        self.presentPluginSettings(for: plugin)
    }

    private func presentPluginSettings(for plugin: S1lentGramPluginStore.InstalledPlugin) {
        let descriptors = S1lentGramPythonRuntime.settingsDescriptors(pluginID: plugin.manifest.id)
        let staticText = descriptors.compactMap { item -> String? in
            let type = item["type"] as? String ?? ""
            let title = item["text"] as? String ?? ""
            let detail = item["subtext"] as? String ?? ""
            switch type {
            case "header":
                return title.isEmpty ? nil : title
            case "divider":
                return title.isEmpty ? "────────" : "— \(title) —"
            case "text":
                return [title, detail].filter { !$0.isEmpty }.joined(separator: "\n")
            case "unsupported":
                return "Недоступно: \(title)"
            default:
                return nil
            }
        }
        let alert = UIAlertController(
            title: "Настройки · \(plugin.manifest.name)",
            message: staticText.isEmpty ? "У плагина нет дополнительных настроек." : staticText.joined(separator: "\n"),
            preferredStyle: .actionSheet
        )
        for item in descriptors {
            let type = item["type"] as? String ?? ""
            let key = item["key"] as? String ?? ""
            let title = item["text"] as? String ?? key
            switch type {
            case "switch":
                let value = item["value"] as? Bool ?? false
                alert.addAction(UIAlertAction(
                    title: "\(title): \(value ? "Вкл" : "Выкл")",
                    style: .default
                ) { _ in
                    self.savePluginSetting(plugin, key: key, value: !value)
                })
            case "selector":
                let items = item["items"] as? [String] ?? []
                let selected = item["value"] as? Int ?? 0
                alert.addAction(UIAlertAction(
                    title: "\(title): \(items.indices.contains(selected) ? items[selected] : "Выбрать")",
                    style: .default
                ) { _ in
                    self.presentPluginSelector(plugin, key: key, title: title, items: items)
                })
            case "input", "edit_text":
                let value = item["value"] as? String ?? ""
                alert.addAction(UIAlertAction(
                    title: "\(title): \(value.isEmpty ? "Не задано" : value)",
                    style: .default
                ) { _ in
                    self.presentPluginTextInput(plugin, key: key, title: title, value: value)
                })
            default:
                continue
            }
        }
        let menuItems = S1lentGramPythonRuntime.menuDescriptors(pluginID: plugin.manifest.id)
        if !menuItems.isEmpty {
            alert.addAction(UIAlertAction(title: "Команды плагина (\(menuItems.count))", style: .default) { _ in
                self.presentPluginCommands(for: plugin, items: menuItems)
            })
        }
        alert.addAction(UIAlertAction(title: "Отозвать все разрешения", style: .destructive) { _ in
            self.revokePluginPermissions(plugin)
        })
        alert.addAction(UIAlertAction(title: "Закрыть", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = self.view
            popover.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 1.0, height: 1.0)
        }
        self.present(alert, animated: true)
    }

    private func presentPluginCommands(
        for plugin: S1lentGramPluginStore.InstalledPlugin,
        items: [[String: Any]]
    ) {
        let alert = UIAlertController(
            title: "Команды · \(plugin.manifest.name)",
            message: nil,
            preferredStyle: .actionSheet
        )
        for item in items {
            let itemID = item["item_id"] as? String ?? ""
            let title = item["text"] as? String ?? itemID
            let subtext = item["subtext"] as? String ?? ""
            let menuType = item["menu_type"] as? String ?? ""
            let displayTitle = subtext.isEmpty ? title : "\(title) — \(subtext)"
            alert.addAction(UIAlertAction(title: displayTitle, style: .default) { _ in
                self.runPluginMenuItem(plugin, itemID: itemID, title: title, menuType: menuType)
            })
        }
        alert.addAction(UIAlertAction(title: "Назад", style: .cancel) { _ in
            self.presentPluginSettings(for: plugin)
        })
        if let popover = alert.popoverPresentationController {
            popover.sourceView = self.view
            popover.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 1.0, height: 1.0)
        }
        self.present(alert, animated: true)
    }

    private func runPluginMenuItem(
        _ plugin: S1lentGramPluginStore.InstalledPlugin,
        itemID: String,
        title: String,
        menuType: String
    ) {
        do {
            let result = try S1lentGramPythonRuntime.invokePluginMenuItem(
                pluginID: plugin.manifest.id,
                itemID: itemID
            )
            if let result, let data = result.data(using: .utf8),
               let value = try? JSONSerialization.jsonObject(with: data),
               let action = value as? [String: Any],
               action["__s1lentgram_native_action__"] is String {
                guard let permissionStore = self.permissionStore else {
                    self.showImportError(ManagerError.permissionStoreUnavailable)
                    return
                }
                S1lentGramNativeActionExecutor.execute(
                    action,
                    pluginID: plugin.manifest.id,
                    permissionStore: permissionStore,
                    presenter: self,
                    fallbackTitle: title
                )
                return
            }
            let displayResult: String
            if let result, let data = result.data(using: .utf8),
               let value = try? JSONSerialization.jsonObject(with: data) {
                displayResult = (value as? String) ?? String(describing: value)
            } else {
                displayResult = result ?? "Команда выполнена. (\(menuType))"
            }
            let alert = UIAlertController(
                title: title,
                message: displayResult,
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "ОК", style: .default) { _ in
                self.presentPluginCommands(
                    for: plugin,
                    items: S1lentGramPythonRuntime.menuDescriptors(pluginID: plugin.manifest.id)
                )
            })
            self.present(alert, animated: true)
        } catch {
            self.showImportError(error)
        }
    }

    private func performNativePluginAction(
        _ action: [String: Any],
        plugin: S1lentGramPluginStore.InstalledPlugin,
        fallbackTitle: String
    ) {
        guard let permissionStore = self.permissionStore,
              let actionName = action["__s1lentgram_native_action__"] as? String else {
            self.showImportError(ManagerError.permissionStoreUnavailable)
            return
        }
        Task { @MainActor in
            do {
                if let required = action["required_permission"] as? String {
                    let grants = try await permissionStore.grantedCapabilities(for: plugin.manifest.id)
                    guard grants.contains(where: { $0.rawValue == required }) else {
                        throw NSError(
                            domain: "S1lentGramNativeAPI",
                            code: 403,
                            userInfo: [NSLocalizedDescriptionKey: "Плагину не выдано разрешение: \(required)"]
                        )
                    }
                }
                switch actionName {
                case "copy_text":
                    guard let text = action["text"] as? String else { throw NativeActionError.invalidPayload }
                    UIPasteboard.general.string = text
                    self.showNativeActionMessage("Текст скопирован.")
                case "open_url":
                    guard let rawURL = action["url"] as? String,
                          let url = URL(string: rawURL),
                          ["http", "https", "tg"].contains(url.scheme?.lowercased() ?? ""),
                          url.host != nil else { throw NativeActionError.invalidPayload }
                    UIApplication.shared.open(url, options: [:], completionHandler: nil)
                case "haptic":
                    let style = action["style"] as? String ?? "medium"
                    switch style {
                    case "success":
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    case "warning":
                        UINotificationFeedbackGenerator().notificationOccurred(.warning)
                    case "error":
                        UINotificationFeedbackGenerator().notificationOccurred(.error)
                    case "light":
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    case "heavy":
                        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                    case "soft":
                        if #available(iOS 13.0, *) { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
                    case "rigid":
                        if #available(iOS 13.0, *) { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
                    default:
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    }
                case "show_alert":
                    let alert = UIAlertController(
                        title: (action["title"] as? String) ?? fallbackTitle,
                        message: (action["message"] as? String) ?? "",
                        preferredStyle: .alert
                    )
                    alert.addAction(UIAlertAction(title: "ОК", style: .default))
                    self.present(alert, animated: true)
                default:
                    throw NativeActionError.unsupportedAction(actionName)
                }
            } catch {
                self.showImportError(error)
            }
        }
    }

    private func showNativeActionMessage(_ message: String) {
        let alert = UIAlertController(title: "S1lentGram", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.present(alert, animated: true)
    }

    private enum NativeActionError: Error {
        case invalidPayload
        case unsupportedAction(String)
    }

    private func revokePluginPermissions(_ plugin: S1lentGramPluginStore.InstalledPlugin) {
        guard let store = self.store, let permissionStore = self.permissionStore else {
            self.showImportError(ManagerError.permissionStoreUnavailable)
            return
        }
        let confirmation = UIAlertController(
            title: "Отозвать разрешения?",
            message: "«\(plugin.manifest.name)» будет выключен, а все выданные ему разрешения удалены.",
            preferredStyle: .alert
        )
        confirmation.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in
            self.presentPluginSettings(for: plugin)
        })
        confirmation.addAction(UIAlertAction(title: "Отозвать", style: .destructive) { _ in
            Task {
                do {
                    try await S1lentGramPythonRuntime.shared.unloadPlugin(id: plugin.manifest.id)
                    try await store.setEnabled(false, id: plugin.manifest.id)
                    try await permissionStore.revokeAll(for: plugin.manifest.id)
                    self.reloadPlugins()
                } catch {
                    self.showImportError(error)
                }
            }
        })
        self.present(confirmation, animated: true)
    }

    private func savePluginSetting(_ plugin: S1lentGramPluginStore.InstalledPlugin, key: String, value: Any) {
        do {
            try S1lentGramPythonRuntime.updatePluginSetting(pluginID: plugin.manifest.id, key: key, value: value)
            self.presentPluginSettings(for: plugin)
        } catch {
            self.showImportError(error)
        }
    }

    private func presentPluginSelector(
        _ plugin: S1lentGramPluginStore.InstalledPlugin,
        key: String,
        title: String,
        items: [String]
    ) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)
        for (index, item) in items.enumerated() {
            alert.addAction(UIAlertAction(title: item, style: .default) { _ in
                self.savePluginSetting(plugin, key: key, value: index)
            })
        }
        alert.addAction(UIAlertAction(title: "Назад", style: .cancel) { _ in
            self.presentPluginSettings(for: plugin)
        })
        if let popover = alert.popoverPresentationController {
            popover.sourceView = self.view
            popover.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 1.0, height: 1.0)
        }
        self.present(alert, animated: true)
    }

    private func presentPluginTextInput(
        _ plugin: S1lentGramPluginStore.InstalledPlugin,
        key: String,
        title: String,
        value: String
    ) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = value
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in
            self.presentPluginSettings(for: plugin)
        })
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { _ in
            self.savePluginSetting(plugin, key: key, value: alert.textFields?.first?.text ?? "")
        })
        self.present(alert, animated: true)
    }
}


@MainActor
private final class S1lentGramLogoHeaderView: UIView {
    private let logoButton = UIButton(type: .custom)
    private let titleLabel = UILabel()
    private let emitter = CAEmitterLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        logoButton.translatesAutoresizingMaskIntoConstraints = false
        logoButton.setImage(UIImage(named: "S1lentGramLogo"), for: .normal)
        logoButton.imageView?.contentMode = .scaleAspectFit
        logoButton.accessibilityLabel = "S1lentGram"
        logoButton.addTarget(self, action: #selector(logoPressed), for: .touchUpInside)
        addSubview(logoButton)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = "S1lentGram"
        titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            logoButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            logoButton.topAnchor.constraint(equalTo: topAnchor, constant: 18),
            logoButton.widthAnchor.constraint(equalToConstant: 92),
            logoButton.heightAnchor.constraint(equalToConstant: 92),
            titleLabel.topAnchor.constraint(equalTo: logoButton.bottomAnchor, constant: 8),
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -18)
        ])

        emitter.emitterShape = .circle
        emitter.emitterMode = .outline
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: 64)
        emitter.emitterSize = CGSize(width: 72, height: 72)
        emitter.renderMode = .additive
        emitter.birthRate = 0
        let cell = CAEmitterCell()
        cell.contents = Self.particleImage().cgImage
        cell.birthRate = 28
        cell.lifetime = 0.75
        cell.velocity = 75
        cell.velocityRange = 35
        cell.scale = 0.045
        cell.scaleRange = 0.025
        cell.alphaSpeed = -1.2
        cell.emissionRange = .pi * 2
        emitter.emitterCells = [cell]
        layer.addSublayer(emitter)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: 64)
    }

    @objc private func logoPressed() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let animation = CAKeyframeAnimation(keyPath: "transform.scale")
        animation.values = [1.0, 0.9, 1.08, 1.0]
        animation.duration = 0.38
        logoButton.layer.add(animation, forKey: "s1lentgram.logo.tap")
        emitter.birthRate = 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            self?.emitter.birthRate = 0
        }
    }

    private static func particleImage() -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8))
        return renderer.image { context in
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 1, y: 1, width: 6, height: 6))
        }
    }
}
