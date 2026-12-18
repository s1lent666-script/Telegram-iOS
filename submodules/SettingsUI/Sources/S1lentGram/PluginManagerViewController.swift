import UIKit
import Display
import UniformTypeIdentifiers

/// Native iOS screen for reviewing locally imported S1lentGram packages.
/// Plugin source remains inert; this screen does not execute Python or DEX.
@MainActor
public final class S1lentGramPluginManagerViewController: ViewController, UITableViewDataSource, UITableViewDelegate, UIDocumentPickerDelegate {
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let store: S1lentGramPluginStore?
    private var plugins: [S1lentGramPluginStore.InstalledPlugin] = []

    public init() {
        self.store = try? S1lentGramPluginStore()
        super.init(nibName: nil, bundle: nil)
        self.title = "Управление плагинами"
        self.tabBarItem = nil
    }

    required init?(coder: NSCoder) {
        self.store = try? S1lentGramPluginStore()
        super.init(coder: coder)
        self.title = "Управление плагинами"
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .systemBackground

        self.tableView.translatesAutoresizingMaskIntoConstraints = false
        self.tableView.dataSource = self
        self.tableView.delegate = self
        self.tableView.register(UITableViewCell.self, forCellReuseIdentifier: "PluginCell")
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
        self.reloadPlugins()
    }

    @objc private func importPlugin() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        self.present(picker, animated: true)
    }

    public func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first, let store = self.store else { return }
        Task {
            do {
                let data = try Data(contentsOf: url)
                _ = try await store.install(data: data, originalFileName: url.lastPathComponent)
                self.reloadPlugins()
            } catch {
                self.showImportError(error)
            }
        }
    }

    private func reloadPlugins() {
        guard let store = self.store else { return }
        Task {
            do {
                self.plugins = try await store.installedPlugins()
                self.tableView.reloadData()
            } catch {
                self.showImportError(error)
            }
        }
    }

    private func showImportError(_ error: Error) {
        let alert = UIAlertController(
            title: "Не удалось открыть плагин",
            message: String(describing: error),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        self.present(alert, animated: true)
    }

    public func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        guard self.plugins.indices.contains(indexPath.row), let store = self.store else { return }
        let plugin = self.plugins[indexPath.row]
        Task {
            do {
                try await store.setEnabled(!plugin.isEnabled, id: plugin.manifest.id)
                self.reloadPlugins()
            } catch {
                self.showImportError(error)
            }
        }
        tableView.deselectRow(at: indexPath, animated: true)
    }

    public func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return self.plugins.count
    }

    public func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "PluginCell", for: indexPath)
        let plugin = self.plugins[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = plugin.manifest.name
        content.secondaryText = "\(plugin.manifest.version) • \(plugin.manifest.author)"
        cell.contentConfiguration = content
        cell.accessoryType = plugin.isEnabled ? .checkmark : .none
        return cell
    }
}
