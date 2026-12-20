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
                _ = try await store.install(data: data, originalFileName: url.lastPathComponent)
                self.reloadPlugins()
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
        } else if plugin.manifest.requestedCapabilities.isEmpty {
            Task {
                do {
                    try await store.setEnabled(true, id: plugin.manifest.id)
                    self.reloadPlugins()
                } catch {
                    self.showImportError(error)
                }
            }
        } else {
            guard let permissionStore = self.permissionStore else {
                self.showImportError(ManagerError.permissionStoreUnavailable)
                tableView.deselectRow(at: indexPath, animated: true)
                return
            }
            let requested = plugin.manifest.requestedCapabilities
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

                        // The user's explicit approval is the only path that
                        // starts imported Python code. The interpreter still
                        // runs inside the app process, not in a sandbox.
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
        tableView.deselectRow(at: indexPath, animated: true)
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
        content.secondaryText = "\(plugin.manifest.version) • \(plugin.manifest.author)\n\(capabilitySummary)"
        content.secondaryTextProperties.numberOfLines = 2
        cell.contentConfiguration = content
        cell.accessoryType = plugin.isEnabled ? .checkmark : .none
        return cell
    }
}
