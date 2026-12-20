import UIKit
import Display
import TelegramCore
import TelegramUIPreferences
import AccountContext

/// S1lentGram color editor. Accent and outgoing bubble colors are persisted
/// in Telegram's native theme settings, so the theme engine updates the app UI.
@MainActor
public final class S1lentGramAppearanceViewController: ViewController {
    private let context: AccountContext
    private let store = S1lentGramAppearanceStore()
    private var appearance = S1lentGramAppearance.defaultValue
    private let previewCard = UIView()
    private let previewTitle = UILabel()
    private let previewButton = UIButton(type: .system)
    private let previewBubble = UILabel()
    private let redSlider = UISlider()
    private let greenSlider = UISlider()
    private let blueSlider = UISlider()
    private let bubbleRedSlider = UISlider()
    private let bubbleGreenSlider = UISlider()
    private let bubbleBlueSlider = UISlider()
    private let backgroundRedSlider = UISlider()
    private let backgroundGreenSlider = UISlider()
    private let backgroundBlueSlider = UISlider()
    private let backgroundEndRedSlider = UISlider()
    private let backgroundEndGreenSlider = UISlider()
    private let backgroundEndBlueSlider = UISlider()
    private let bubbleValueLabel = UILabel()
    private let backgroundValueLabel = UILabel()
    private let backgroundEndValueLabel = UILabel()
    private let previewGradient = CAGradientLayer()
    private let colorValueLabel = UILabel()
    private let statusLabel = UILabel()
    private var gravitationSettings = S1lentGramGravitationShakeSettings.defaultValue
    private let gravitationEnabledSwitch = UISwitch()
    private let gravitationGravitySwitch = UISwitch()
    private let gravitationHapticsSwitch = UISwitch()
    private let gravitationIntensitySlider = UISlider()
    private let gravitationSensitivitySlider = UISlider()
    private let gravitationIntensityLabel = UILabel()
    private let gravitationSensitivityLabel = UILabel()
    private let gravitationStatusLabel = UILabel()

    public init(context: AccountContext) {
        self.context = context
        super.init(navigationBarPresentationData: nil)
        self.title = "Оформление S1lentGram"
    }

    required public init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // The native Telegram theme editor can change the active theme while this screen is underneath it.
        // Re-apply S1lentGram colors whenever this editor becomes visible again.
        self.appearance = self.store.load()
        self.gravitationSettings = S1lentGramGravitationShakeController.shared.currentSettings()
        self.syncGravitationControls()
        self.syncSliders()
        self.updatePreview()
        self.applyTelegramTheme()
        S1lentGramAppearanceApplier.apply(self.appearance)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        self.appearance = self.store.load()
        self.applyTelegramTheme()
        S1lentGramAppearanceApplier.apply(self.appearance)
        self.view.backgroundColor = UIColor(red: 0.045, green: 0.05, blue: 0.07, alpha: 1.0)

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(scroll)
        let content = UIStackView()
        content.axis = .vertical
        content.spacing = 18
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 18),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -18),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 20),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -28),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -36)
        ])

        let heading = UILabel()
        heading.text = "Цвет интерфейса"
        heading.textColor = .white
        heading.font = .systemFont(ofSize: 24, weight: .bold)
        content.addArrangedSubview(heading)

        let description = UILabel()
        description.text = "Настраивай акцент, исходящие сообщения и фон чатов отдельно. Цвета применяются сразу к теме Telegram."
        description.textColor = UIColor(white: 0.68, alpha: 1)
        description.font = .systemFont(ofSize: 14)
        description.numberOfLines = 0
        content.addArrangedSubview(description)

        content.addArrangedSubview(self.sectionTitle("Gravitation Shake"))

        let gravitationDescription = UILabel()
        gravitationDescription.text = "Встряхни iPhone, чтобы интерфейс плавно сместился и вернулся на место. Эффект работает во всём приложении."
        gravitationDescription.textColor = UIColor(white: 0.68, alpha: 1)
        gravitationDescription.font = .systemFont(ofSize: 13)
        gravitationDescription.numberOfLines = 0
        content.addArrangedSubview(gravitationDescription)

        content.addArrangedSubview(self.gravitationToggleRow(title: "Включить модуль", toggle: self.gravitationEnabledSwitch))
        content.addArrangedSubview(self.gravitationToggleRow(title: "Гравитация при встряхивании", toggle: self.gravitationGravitySwitch))
        content.addArrangedSubview(self.gravitationToggleRow(title: "Тактильный отклик", toggle: self.gravitationHapticsSwitch))

        self.gravitationIntensityLabel.textColor = UIColor(white: 0.8, alpha: 1)
        self.gravitationIntensityLabel.font = .systemFont(ofSize: 13, weight: .medium)
        content.addArrangedSubview(self.gravitationIntensityLabel)
        self.gravitationIntensitySlider.minimumValue = 0.2
        self.gravitationIntensitySlider.maximumValue = 1.0
        self.gravitationIntensitySlider.addTarget(self, action: #selector(self.gravitationSettingsChanged), for: .valueChanged)
        content.addArrangedSubview(self.gravitationIntensitySlider)

        self.gravitationSensitivityLabel.textColor = UIColor(white: 0.8, alpha: 1)
        self.gravitationSensitivityLabel.font = .systemFont(ofSize: 13, weight: .medium)
        content.addArrangedSubview(self.gravitationSensitivityLabel)
        self.gravitationSensitivitySlider.minimumValue = 0.45
        self.gravitationSensitivitySlider.maximumValue = 1.8
        self.gravitationSensitivitySlider.addTarget(self, action: #selector(self.gravitationSettingsChanged), for: .valueChanged)
        content.addArrangedSubview(self.gravitationSensitivitySlider)

        let gravitationPreview = UIButton(type: .system)
        gravitationPreview.setTitle("Проверить эффект", for: .normal)
        gravitationPreview.setTitleColor(.white, for: .normal)
        gravitationPreview.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        gravitationPreview.backgroundColor = self.appearance.uiAccentColor
        gravitationPreview.layer.cornerRadius = 11
        gravitationPreview.heightAnchor.constraint(equalToConstant: 44).isActive = true
        gravitationPreview.addTarget(self, action: #selector(self.previewGravitationShake), for: .touchUpInside)
        content.addArrangedSubview(gravitationPreview)

        self.gravitationStatusLabel.textColor = UIColor(white: 0.62, alpha: 1)
        self.gravitationStatusLabel.font = .systemFont(ofSize: 12)
        self.gravitationStatusLabel.numberOfLines = 0
        content.addArrangedSubview(self.gravitationStatusLabel)

        self.gravitationEnabledSwitch.addTarget(self, action: #selector(self.gravitationSettingsChanged), for: .valueChanged)
        self.gravitationGravitySwitch.addTarget(self, action: #selector(self.gravitationSettingsChanged), for: .valueChanged)
        self.gravitationHapticsSwitch.addTarget(self, action: #selector(self.gravitationSettingsChanged), for: .valueChanged)
        self.syncGravitationControls()

        let nativeThemeHint = UILabel()
        nativeThemeHint.text = "Цвета текста, списков и остальных панелей настраиваются во встроенном редакторе темы Telegram ниже."
        nativeThemeHint.textColor = UIColor(white: 0.58, alpha: 1)
        nativeThemeHint.font = .systemFont(ofSize: 12)
        nativeThemeHint.numberOfLines = 0
        content.addArrangedSubview(nativeThemeHint)

        self.previewCard.backgroundColor = UIColor(red: 0.09, green: 0.10, blue: 0.14, alpha: 1)
        self.previewCard.layer.cornerRadius = 18
        self.previewCard.layer.borderWidth = 1
        self.previewCard.layer.borderColor = UIColor(white: 1, alpha: 0.08).cgColor
        self.previewGradient.cornerRadius = 18
        self.previewCard.layer.insertSublayer(self.previewGradient, at: 0)
        self.previewCard.translatesAutoresizingMaskIntoConstraints = false
        self.previewCard.heightAnchor.constraint(equalToConstant: 112).isActive = true
        content.addArrangedSubview(self.previewCard)

        self.previewTitle.text = "S1lentGram"
        self.previewTitle.textColor = .white
        self.previewTitle.font = .systemFont(ofSize: 18, weight: .semibold)
        self.previewTitle.translatesAutoresizingMaskIntoConstraints = false
        self.previewCard.addSubview(self.previewTitle)

        self.previewButton.setTitle("Пример кнопки", for: .normal)
        self.previewButton.setTitleColor(.white, for: .normal)
        self.previewButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        self.previewButton.layer.cornerRadius = 11
        self.previewButton.isUserInteractionEnabled = false
        self.previewButton.translatesAutoresizingMaskIntoConstraints = false
        self.previewCard.addSubview(self.previewButton)

        self.previewBubble.text = "Сообщение"
        self.previewBubble.textColor = .white
        self.previewBubble.font = .systemFont(ofSize: 13, weight: .medium)
        self.previewBubble.textAlignment = .center
        self.previewBubble.layer.cornerRadius = 11
        self.previewBubble.layer.masksToBounds = true
        self.previewBubble.translatesAutoresizingMaskIntoConstraints = false
        self.previewCard.addSubview(self.previewBubble)
        NSLayoutConstraint.activate([
            self.previewTitle.leadingAnchor.constraint(equalTo: self.previewCard.leadingAnchor, constant: 16),
            self.previewTitle.topAnchor.constraint(equalTo: self.previewCard.topAnchor, constant: 16),
            self.previewButton.leadingAnchor.constraint(equalTo: self.previewCard.leadingAnchor, constant: 16),
            self.previewButton.bottomAnchor.constraint(equalTo: self.previewCard.bottomAnchor, constant: -14),
            self.previewButton.heightAnchor.constraint(equalToConstant: 36),
            self.previewButton.widthAnchor.constraint(equalToConstant: 142),
            self.previewBubble.trailingAnchor.constraint(equalTo: self.previewCard.trailingAnchor, constant: -16),
            self.previewBubble.centerYAnchor.constraint(equalTo: self.previewCard.centerYAnchor),
            self.previewBubble.widthAnchor.constraint(equalToConstant: 110),
            self.previewBubble.heightAnchor.constraint(equalToConstant: 38)
        ])

        let presetTitle = self.sectionTitle("Готовые цвета")
        content.addArrangedSubview(presetTitle)
        let presets: [(String, S1lentGramColorPreset)] = [
            ("Красный", .red), ("Синий", .blue), ("Фиолетовый", .purple),
            ("Зелёный", .green), ("Оранжевый", .orange)
        ]
        let presetGrid = UIStackView()
        presetGrid.axis = .vertical
        presetGrid.spacing = 9
        for start in stride(from: 0, to: presets.count, by: 3) {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 9
            for item in presets[start..<min(start + 3, presets.count)] {
                let button = UIButton(type: .system)
                button.setTitle(item.0, for: .normal)
                button.setTitleColor(.white, for: .normal)
                button.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
                button.backgroundColor = S1lentGramAppearance.color(for: item.1).uiColor
                button.layer.cornerRadius = 10
                button.heightAnchor.constraint(equalToConstant: 42).isActive = true
                button.addAction(UIAction { [weak self] _ in
                    self?.selectPreset(item.1)
                }, for: .touchUpInside)
                row.addArrangedSubview(button)
                button.widthAnchor.constraint(equalTo: row.widthAnchor, multiplier: 1.0 / 3.0, constant: -6).isActive = true
            }
            presetGrid.addArrangedSubview(row)
        }
        content.addArrangedSubview(presetGrid)

        content.addArrangedSubview(self.sectionTitle("Свой RGB-цвет"))
        self.configureSlider(self.redSlider, title: "Красный", value: self.appearance.accent.red)
        self.configureSlider(self.greenSlider, title: "Зелёный", value: self.appearance.accent.green)
        self.configureSlider(self.blueSlider, title: "Синий", value: self.appearance.accent.blue)
        for (name, slider) in [("R", self.redSlider), ("G", self.greenSlider), ("B", self.blueSlider)] {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 10
            let label = UILabel()
            label.text = name
            label.textColor = UIColor(white: 0.8, alpha: 1)
            label.widthAnchor.constraint(equalToConstant: 20).isActive = true
            row.addArrangedSubview(label)
            row.addArrangedSubview(slider)
            content.addArrangedSubview(row)
        }

        self.colorValueLabel.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        self.colorValueLabel.textColor = UIColor(white: 0.75, alpha: 1)
        content.addArrangedSubview(self.colorValueLabel)

        content.addArrangedSubview(self.sectionTitle("Цвет исходящих сообщений"))
        let initialBubble = self.appearance.outgoingBubble ?? self.appearance.accent
        self.configureSlider(self.bubbleRedSlider, title: "Красный", value: initialBubble.red)
        self.configureSlider(self.bubbleGreenSlider, title: "Зелёный", value: initialBubble.green)
        self.configureSlider(self.bubbleBlueSlider, title: "Синий", value: initialBubble.blue)
        for (name, slider) in [("R", self.bubbleRedSlider), ("G", self.bubbleGreenSlider), ("B", self.bubbleBlueSlider)] {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 10
            let label = UILabel()
            label.text = name
            label.textColor = UIColor(white: 0.8, alpha: 1)
            label.widthAnchor.constraint(equalToConstant: 20).isActive = true
            row.addArrangedSubview(label)
            row.addArrangedSubview(slider)
            content.addArrangedSubview(row)
        }
        self.bubbleValueLabel.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        self.bubbleValueLabel.textColor = UIColor(white: 0.75, alpha: 1)
        content.addArrangedSubview(self.bubbleValueLabel)

        content.addArrangedSubview(self.sectionTitle("Фон чатов"))
        let initialBackground = self.appearance.chatBackground ?? S1lentGramRGBColor(red: 0.045, green: 0.05, blue: 0.07)
        self.configureSlider(self.backgroundRedSlider, title: "Красный", value: initialBackground.red)
        self.configureSlider(self.backgroundGreenSlider, title: "Зелёный", value: initialBackground.green)
        self.configureSlider(self.backgroundBlueSlider, title: "Синий", value: initialBackground.blue)
        for (name, slider) in [("R", self.backgroundRedSlider), ("G", self.backgroundGreenSlider), ("B", self.backgroundBlueSlider)] {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 10
            let label = UILabel()
            label.text = name
            label.textColor = UIColor(white: 0.8, alpha: 1)
            label.widthAnchor.constraint(equalToConstant: 20).isActive = true
            row.addArrangedSubview(label)
            row.addArrangedSubview(slider)
            content.addArrangedSubview(row)
        }
        self.backgroundValueLabel.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        self.backgroundValueLabel.textColor = UIColor(white: 0.75, alpha: 1)
        content.addArrangedSubview(self.backgroundValueLabel)

        content.addArrangedSubview(self.sectionTitle("Второй цвет градиента"))
        let initialBackgroundEnd = self.appearance.chatBackgroundSecondary ?? initialBackground
        self.configureSlider(self.backgroundEndRedSlider, title: "Красный", value: initialBackgroundEnd.red)
        self.configureSlider(self.backgroundEndGreenSlider, title: "Зелёный", value: initialBackgroundEnd.green)
        self.configureSlider(self.backgroundEndBlueSlider, title: "Синий", value: initialBackgroundEnd.blue)
        for (name, slider) in [("R", self.backgroundEndRedSlider), ("G", self.backgroundEndGreenSlider), ("B", self.backgroundEndBlueSlider)] {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 10
            let label = UILabel()
            label.text = name
            label.textColor = UIColor(white: 0.8, alpha: 1)
            label.widthAnchor.constraint(equalToConstant: 20).isActive = true
            row.addArrangedSubview(label)
            row.addArrangedSubview(slider)
            content.addArrangedSubview(row)
        }
        self.backgroundEndValueLabel.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        self.backgroundEndValueLabel.textColor = UIColor(white: 0.75, alpha: 1)
        content.addArrangedSubview(self.backgroundEndValueLabel)

        let solidBackground = UIButton(type: .system)
        solidBackground.setTitle("Отключить градиент", for: .normal)
        solidBackground.setTitleColor(self.appearance.uiAccentColor, for: .normal)
        solidBackground.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        solidBackground.addTarget(self, action: #selector(self.solidBackgroundTapped), for: .touchUpInside)
        content.addArrangedSubview(solidBackground)

        let resetBackground = UIButton(type: .system)
        resetBackground.setTitle("Вернуть стандартный фон Telegram", for: .normal)
        resetBackground.setTitleColor(self.appearance.uiAccentColor, for: .normal)
        resetBackground.titleLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        resetBackground.addTarget(self, action: #selector(self.resetBackgroundTapped), for: .touchUpInside)
        content.addArrangedSubview(resetBackground)

        let save = UIButton(type: .system)
        save.setTitle("Сохранить оформление", for: .normal)
        save.setTitleColor(.white, for: .normal)
        save.titleLabel?.font = .systemFont(ofSize: 16, weight: .bold)
        save.backgroundColor = self.appearance.uiAccentColor
        save.layer.cornerRadius = 13
        save.heightAnchor.constraint(equalToConstant: 50).isActive = true
        save.addTarget(self, action: #selector(self.saveTapped), for: .touchUpInside)
        content.addArrangedSubview(save)

        let saveNamed = UIButton(type: .system)
        saveNamed.setTitle("Сохранить как отдельную тему", for: .normal)
        saveNamed.setTitleColor(self.appearance.uiAccentColor, for: .normal)
        saveNamed.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        saveNamed.addTarget(self, action: #selector(self.saveNamedThemeTapped), for: .touchUpInside)
        content.addArrangedSubview(saveNamed)

        let savedThemes = UIButton(type: .system)
        savedThemes.setTitle("Мои сохранённые темы", for: .normal)
        savedThemes.setTitleColor(self.appearance.uiAccentColor, for: .normal)
        savedThemes.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        savedThemes.addTarget(self, action: #selector(self.savedThemesTapped), for: .touchUpInside)
        content.addArrangedSubview(savedThemes)

        let nativeTheme = UIButton(type: .system)
        nativeTheme.setTitle("Дополнительные настройки темы Telegram", for: .normal)
        nativeTheme.setTitleColor(self.appearance.uiAccentColor, for: .normal)
        nativeTheme.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        nativeTheme.titleLabel?.numberOfLines = 0
        nativeTheme.addTarget(self, action: #selector(self.openNativeThemeSettings), for: .touchUpInside)
        content.addArrangedSubview(nativeTheme)

        let reset = UIButton(type: .system)
        reset.setTitle("Сбросить к красной теме", for: .normal)
        reset.setTitleColor(UIColor(white: 0.8, alpha: 1), for: .normal)
        reset.addTarget(self, action: #selector(self.resetTapped), for: .touchUpInside)
        content.addArrangedSubview(reset)

        self.statusLabel.textColor = UIColor(white: 0.65, alpha: 1)
        self.statusLabel.font = .systemFont(ofSize: 12)
        self.statusLabel.textAlignment = .center
        self.statusLabel.numberOfLines = 0
        self.statusLabel.text = "Цвета сохраняются и применяются автоматически."
        content.addArrangedSubview(self.statusLabel)

        self.redSlider.addTarget(self, action: #selector(self.rgbChanged), for: .valueChanged)
        self.greenSlider.addTarget(self, action: #selector(self.rgbChanged), for: .valueChanged)
        self.blueSlider.addTarget(self, action: #selector(self.rgbChanged), for: .valueChanged)
        self.bubbleRedSlider.addTarget(self, action: #selector(self.bubbleRGBChanged), for: .valueChanged)
        self.bubbleGreenSlider.addTarget(self, action: #selector(self.bubbleRGBChanged), for: .valueChanged)
        self.bubbleBlueSlider.addTarget(self, action: #selector(self.bubbleRGBChanged), for: .valueChanged)
        self.backgroundRedSlider.addTarget(self, action: #selector(self.backgroundRGBChanged), for: .valueChanged)
        self.backgroundGreenSlider.addTarget(self, action: #selector(self.backgroundRGBChanged), for: .valueChanged)
        self.backgroundBlueSlider.addTarget(self, action: #selector(self.backgroundRGBChanged), for: .valueChanged)
        self.backgroundEndRedSlider.addTarget(self, action: #selector(self.backgroundEndRGBChanged), for: .valueChanged)
        self.backgroundEndGreenSlider.addTarget(self, action: #selector(self.backgroundEndRGBChanged), for: .valueChanged)
        self.backgroundEndBlueSlider.addTarget(self, action: #selector(self.backgroundEndRGBChanged), for: .valueChanged)
        self.syncSliders()
        self.updatePreview()
    }

    private func gravitationToggleRow(title: String, toggle: UISwitch) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.distribution = .equalSpacing
        let label = UILabel()
        label.text = title
        label.textColor = UIColor(white: 0.86, alpha: 1)
        label.font = .systemFont(ofSize: 14)
        row.addArrangedSubview(label)
        row.addArrangedSubview(toggle)
        return row
    }

    private func syncGravitationControls() {
        self.gravitationEnabledSwitch.isOn = self.gravitationSettings.enabled
        self.gravitationGravitySwitch.isOn = self.gravitationSettings.gravityEnabled
        self.gravitationGravitySwitch.isEnabled = self.gravitationSettings.enabled
        self.gravitationHapticsSwitch.isOn = self.gravitationSettings.hapticsEnabled
        self.gravitationIntensitySlider.value = Float(self.gravitationSettings.intensity)
        self.gravitationSensitivitySlider.value = Float(self.gravitationSettings.sensitivity)
        self.gravitationIntensityLabel.text = String(format: "Сила эффекта: %d%%", Int((self.gravitationSettings.intensity * 100.0).rounded()))
        self.gravitationSensitivityLabel.text = String(format: "Чувствительность: %.2f g", self.gravitationSettings.sensitivity)
        self.gravitationStatusLabel.text = !self.gravitationSettings.enabled
            ? "Модуль отключён."
            : (self.gravitationSettings.gravityEnabled
                ? "Гравитация включена — встряхни iPhone, чтобы запустить анимацию."
                : "Гравитация отключена — встряхивание не будет двигать интерфейс.")
    }

    @objc private func gravitationSettingsChanged() {
        self.gravitationSettings.enabled = self.gravitationEnabledSwitch.isOn
        self.gravitationSettings.gravityEnabled = self.gravitationGravitySwitch.isOn
        self.gravitationSettings.hapticsEnabled = self.gravitationHapticsSwitch.isOn
        self.gravitationSettings.intensity = Double(self.gravitationIntensitySlider.value)
        self.gravitationSettings.sensitivity = Double(self.gravitationSensitivitySlider.value)
        S1lentGramGravitationShakeController.shared.updateSettings(self.gravitationSettings)
        self.syncGravitationControls()
    }

    @objc private func previewGravitationShake() {
        guard self.gravitationSettings.enabled, self.gravitationSettings.gravityEnabled else {
            self.gravitationStatusLabel.text = "Сначала включи модуль и гравитацию."
            return
        }
        S1lentGramGravitationShakeController.shared.preview()
        self.gravitationStatusLabel.text = "Предпросмотр Gravitation Shake запущен."
    }

    private func sectionTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = .white
        label.font = .systemFont(ofSize: 17, weight: .semibold)
        return label
    }

    private func configureSlider(_ slider: UISlider, title: String, value: Double) {
        slider.minimumValue = 0
        slider.maximumValue = 255
        slider.value = Float(value * 255)
        slider.accessibilityLabel = title
        slider.minimumTrackTintColor = self.appearance.uiAccentColor
    }

    private func selectPreset(_ preset: S1lentGramColorPreset) {
        self.appearance.preset = preset
        self.appearance.accent = S1lentGramAppearance.color(for: preset)
        self.appearance.outgoingBubble = nil
        self.syncSliders()
        self.updatePreview()
        self.persistAndApply()
    }

    private func syncSliders() {
        self.redSlider.value = Float(self.appearance.accent.red * 255)
        self.greenSlider.value = Float(self.appearance.accent.green * 255)
        self.blueSlider.value = Float(self.appearance.accent.blue * 255)
        let bubble = self.appearance.outgoingBubble ?? self.appearance.accent
        self.bubbleRedSlider.value = Float(bubble.red * 255)
        self.bubbleGreenSlider.value = Float(bubble.green * 255)
        self.bubbleBlueSlider.value = Float(bubble.blue * 255)
        let background = self.appearance.chatBackground ?? S1lentGramRGBColor(red: 0.045, green: 0.05, blue: 0.07)
        self.backgroundRedSlider.value = Float(background.red * 255)
        self.backgroundGreenSlider.value = Float(background.green * 255)
        self.backgroundBlueSlider.value = Float(background.blue * 255)
        let backgroundEnd = self.appearance.chatBackgroundSecondary ?? background
        self.backgroundEndRedSlider.value = Float(backgroundEnd.red * 255)
        self.backgroundEndGreenSlider.value = Float(backgroundEnd.green * 255)
        self.backgroundEndBlueSlider.value = Float(backgroundEnd.blue * 255)
    }

    @objc private func backgroundEndRGBChanged() {
        let start = self.appearance.chatBackground ?? S1lentGramRGBColor(red: 0.045, green: 0.05, blue: 0.07)
        self.appearance.chatBackground = start
        self.appearance.chatBackgroundSecondary = S1lentGramRGBColor(
            red: Double(self.backgroundEndRedSlider.value / 255),
            green: Double(self.backgroundEndGreenSlider.value / 255),
            blue: Double(self.backgroundEndBlueSlider.value / 255)
        )
        self.updatePreview()
        self.persistAndApply()
    }

    @objc private func solidBackgroundTapped() {
        self.appearance.chatBackgroundSecondary = nil
        self.syncSliders()
        self.updatePreview()
        self.persistAndApply()
        self.statusLabel.text = "Градиент отключён. Используется однотонный фон."
    }

    @objc private func backgroundRGBChanged() {
        self.appearance.chatBackground = S1lentGramRGBColor(
            red: Double(self.backgroundRedSlider.value / 255),
            green: Double(self.backgroundGreenSlider.value / 255),
            blue: Double(self.backgroundBlueSlider.value / 255)
        )
        self.updatePreview()
        self.persistAndApply()
    }

    private func updateBackgroundEndValue() {
        let color = self.appearance.chatBackgroundSecondary ?? self.appearance.chatBackground ?? S1lentGramRGBColor(red: 0.045, green: 0.05, blue: 0.07)
        let suffix = self.appearance.chatBackgroundSecondary == nil ? " · не активен" : ""
        self.backgroundEndValueLabel.text = String(
            format: "RGB  %d, %d, %d   ·   #%02X%02X%02X%@",
            Int((color.red * 255).rounded()),
            Int((color.green * 255).rounded()),
            Int((color.blue * 255).rounded()),
            Int((color.red * 255).rounded()),
            Int((color.green * 255).rounded()),
            Int((color.blue * 255).rounded()),
            suffix
        )
    }

    private func updateBackgroundValue() {
        let color = self.appearance.chatBackground ?? S1lentGramRGBColor(red: 0.045, green: 0.05, blue: 0.07)
        self.backgroundValueLabel.text = String(
            format: "RGB  %d, %d, %d   ·   #%02X%02X%02X",
            Int((color.red * 255).rounded()),
            Int((color.green * 255).rounded()),
            Int((color.blue * 255).rounded()),
            Int((color.red * 255).rounded()),
            Int((color.green * 255).rounded()),
            Int((color.blue * 255).rounded())
        )
    }

    @objc private func bubbleRGBChanged() {
        self.appearance.outgoingBubble = S1lentGramRGBColor(
            red: Double(self.bubbleRedSlider.value / 255),
            green: Double(self.bubbleGreenSlider.value / 255),
            blue: Double(self.bubbleBlueSlider.value / 255)
        )
        self.updatePreview()
        self.persistAndApply()
    }

    private func updateBubbleValue() {
        let color = self.appearance.outgoingBubble ?? self.appearance.accent
        self.bubbleValueLabel.text = String(
            format: "RGB  %d, %d, %d   ·   #%02X%02X%02X",
            Int((color.red * 255).rounded()),
            Int((color.green * 255).rounded()),
            Int((color.blue * 255).rounded()),
            Int((color.red * 255).rounded()),
            Int((color.green * 255).rounded()),
            Int((color.blue * 255).rounded())
        )
    }

    @objc private func rgbChanged() {
        self.appearance.preset = .custom
        self.appearance.accent = S1lentGramRGBColor(
            red: Double(self.redSlider.value / 255),
            green: Double(self.greenSlider.value / 255),
            blue: Double(self.blueSlider.value / 255)
        )
        self.updatePreview()
        self.persistAndApply()
    }

    private func updatePreview() {
        let color = self.appearance.uiAccentColor
        self.previewButton.backgroundColor = color
        self.previewBubble.backgroundColor = self.appearance.outgoingBubble?.uiColor ?? color
        let backgroundStart = self.appearance.chatBackground?.uiColor ?? UIColor(red: 0.09, green: 0.10, blue: 0.14, alpha: 1)
        let backgroundEnd = self.appearance.chatBackgroundSecondary?.uiColor ?? backgroundStart
        self.previewCard.backgroundColor = backgroundStart
        self.previewGradient.colors = self.appearance.chatBackgroundSecondary == nil ? [backgroundStart.cgColor, backgroundStart.cgColor] : [backgroundStart.cgColor, backgroundEnd.cgColor]
        self.redSlider.minimumTrackTintColor = color
        self.greenSlider.minimumTrackTintColor = color
        self.blueSlider.minimumTrackTintColor = color
        self.bubbleRedSlider.minimumTrackTintColor = color
        self.bubbleGreenSlider.minimumTrackTintColor = color
        self.bubbleBlueSlider.minimumTrackTintColor = color
        self.backgroundRedSlider.minimumTrackTintColor = color
        self.backgroundGreenSlider.minimumTrackTintColor = color
        self.backgroundBlueSlider.minimumTrackTintColor = color
        self.backgroundEndRedSlider.minimumTrackTintColor = color
        self.backgroundEndGreenSlider.minimumTrackTintColor = color
        self.backgroundEndBlueSlider.minimumTrackTintColor = color
        self.colorValueLabel.text = String(
            format: "RGB  %d, %d, %d   ·   #%02X%02X%02X",
            Int((self.appearance.accent.red * 255).rounded()),
            Int((self.appearance.accent.green * 255).rounded()),
            Int((self.appearance.accent.blue * 255).rounded()),
            Int((self.appearance.accent.red * 255).rounded()),
            Int((self.appearance.accent.green * 255).rounded()),
            Int((self.appearance.accent.blue * 255).rounded())
        )
        self.updateBubbleValue()
        self.updateBackgroundValue()
        self.updateBackgroundEndValue()
    }

    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        self.previewGradient.frame = self.previewCard.bounds
    }

    private func persistAndApply(clearChatBackground: Bool = false) {
        do {
            try self.store.save(self.appearance)
            self.applyTelegramTheme(clearChatBackground: clearChatBackground)
            S1lentGramAppearanceApplier.apply(self.appearance)
        } catch {
            self.statusLabel.text = "Не удалось сохранить цвет: \(error.localizedDescription)"
        }
    }

    private func argb(_ color: S1lentGramRGBColor) -> UInt32 {
        let red = UInt32((color.red * 255.0).rounded())
        let green = UInt32((color.green * 255.0).rounded())
        let blue = UInt32((color.blue * 255.0).rounded())
        return (red << 16) | (green << 8) | blue
    }

    private func applyTelegramTheme(clearChatBackground: Bool = false) {
        let accountManager = self.context.sharedContext.accountManager
        let color = self.argb(self.appearance.accent)
        let bubbleColor = self.argb(self.appearance.outgoingBubble ?? self.appearance.accent)
        let background: TelegramWallpaper?
        if let start = self.appearance.chatBackground {
            let startColor = self.argb(start)
            if let end = self.appearance.chatBackgroundSecondary {
                background = .gradient(TelegramWallpaper.Gradient(id: nil, colors: [startColor, self.argb(end)], settings: WallpaperSettings()))
            } else {
                background = .color(startColor)
            }
        } else {
            background = nil
        }

        let _ = accountManager.transaction { transaction -> Void in
            transaction.updateSharedData(ApplicationSpecificSharedDataKeys.presentationThemeSettings, { entry in
                let current = entry?.get(PresentationThemeSettings.self) ?? PresentationThemeSettings.defaultSettings
                var accentColors = current.themeSpecificAccentColors
                var chatWallpapers = current.themeSpecificChatWallpapers

                // PresentationData looks up accent colors by the exact active theme index.
                // Using generalThemeReference here would miss cloud and local theme selections.
                let references = [
                    current.currentModeTheme,
                    current.currentModeAutomaticThemeSwitchSetting.theme
                ]
                var updatedIndices = Set<Int64>()
                for reference in references {
                    guard updatedIndices.insert(reference.index).inserted else {
                        continue
                    }

                    let previousAccent = accentColors[reference.index]
                    let accent = PresentationThemeAccentColor(
                        index: -1,
                        baseColor: .custom,
                        accentColor: color,
                        bubbleColors: [bubbleColor],
                        wallpaper: background
                    )
                    accentColors[reference.index] = accent

                    // Chat wallpaper is resolved separately from the accent-color record.
                    if let background {
                        chatWallpapers[reference.index] = background
                        chatWallpapers[coloredThemeIndex(reference: reference, accentColor: accent)] = background
                    } else if clearChatBackground {
                        chatWallpapers.removeValue(forKey: reference.index)
                        if let previousAccent {
                            chatWallpapers.removeValue(forKey: coloredThemeIndex(reference: reference, accentColor: previousAccent))
                        }
                        chatWallpapers.removeValue(forKey: coloredThemeIndex(reference: reference, accentColor: accent))
                    }
                }

                var updated = current
                updated.themeSpecificAccentColors = accentColors
                updated.themeSpecificChatWallpapers = chatWallpapers
                return EnginePreferencesEntry(updated)
            })
        }.start()
    }


    @objc private func saveNamedThemeTapped() {
        let alert = UIAlertController(title: "Сохранить тему", message: "Сохрани текущие цвета под своим названием.", preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "Например, Midnight Red"
            field.autocapitalizationType = .words
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Сохранить", style: .default) { [weak self, weak alert] _ in
            guard let self, let name = alert?.textFields?.first?.text else { return }
            do {
                try self.store.saveTheme(self.appearance, named: name)
                self.statusLabel.text = "Тема «\(name.trimmingCharacters(in: .whitespacesAndNewlines))» сохранена."
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } catch {
                self.statusLabel.text = error.localizedDescription
            }
        })
        self.present(alert, animated: true)
    }

    @objc private func savedThemesTapped() {
        let names = self.store.savedThemeNames()
        guard !names.isEmpty else {
            self.statusLabel.text = "Пока нет сохранённых тем. Сначала сохрани текущие цвета."
            return
        }
        let alert = UIAlertController(title: "Мои темы", message: "Выбери тему для применения или удаления.", preferredStyle: .actionSheet)
        for name in names {
            alert.addAction(UIAlertAction(title: "Применить · \(name)", style: .default) { [weak self] _ in
                guard let self, let appearance = self.store.savedTheme(named: name) else { return }
                self.appearance = appearance
                self.syncSliders()
                self.updatePreview()
                self.persistAndApply()
                self.statusLabel.text = "Тема «\(name)» применена."
            })
            alert.addAction(UIAlertAction(title: "Удалить · \(name)", style: .destructive) { [weak self] _ in
                self?.store.removeTheme(named: name)
                self?.statusLabel.text = "Тема «\(name)» удалена."
            })
        }
        alert.addAction(UIAlertAction(title: "Закрыть", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = self.view
            popover.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.maxY - 40, width: 1, height: 1)
        }
        self.present(alert, animated: true)
    }

    @objc private func saveTapped() {
        self.persistAndApply()
        self.statusLabel.text = "Акцент, исходящие сообщения и фон чатов применены к теме Telegram."
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    @objc private func openNativeThemeSettings() {
        self.navigationController?.pushViewController(themeSettingsController(context: self.context), animated: true)
    }

    @objc private func resetBackgroundTapped() {
        self.appearance.chatBackground = nil
        self.appearance.chatBackgroundSecondary = nil
        self.syncSliders()
        self.updatePreview()
        self.persistAndApply(clearChatBackground: true)
        self.statusLabel.text = "Возвращён стандартный фон выбранной темы Telegram."
    }

    @objc private func resetTapped() {
        self.appearance = .defaultValue
        self.syncSliders()
        self.updatePreview()
        self.persistAndApply(clearChatBackground: true)
        self.statusLabel.text = "Возвращена стандартная красная тема S1lentGram и фон Telegram."
    }
}

/// Keeps UIKit-owned controls in sync with the accent stored in Telegram's theme settings.
@MainActor
public enum S1lentGramAppearanceApplier {
    public static func apply(_ appearance: S1lentGramAppearance) {
        let color = appearance.uiAccentColor
        UINavigationBar.appearance().tintColor = color
        UITabBar.appearance().tintColor = color
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.tintColor = color
            }
        }
    }
}
