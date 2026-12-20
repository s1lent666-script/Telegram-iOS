import UIKit
import Display

/// Placeholder screen for the future S1lentGram AI assistant.
/// No network requests or API credentials are used by this screen.
@MainActor
public final class S1lentGramAIViewController: ViewController, UITextFieldDelegate {
    private let card = UIView()
    private let messageField = UITextField()
    private let statusLabel = UILabel()

    public init() {
        super.init(navigationBarPresentationData: nil)
        self.title = "S1lentGram AI"
        self.tabBarItem = nil
    }

    required public init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = UIColor(red: 0.035, green: 0.045, blue: 0.075, alpha: 1.0)

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(scrollView)

        let contentView = UIView()
        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentView)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            contentView.heightAnchor.constraint(greaterThanOrEqualTo: scrollView.frameLayoutGuide.heightAnchor)
        ])

        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 22
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -22),
            stack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            stack.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 30),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -30)
        ])

        let hero = UIView()
        hero.backgroundColor = UIColor(red: 0.075, green: 0.085, blue: 0.125, alpha: 1.0)
        hero.layer.cornerRadius = 24
        hero.layer.borderWidth = 1
        hero.layer.borderColor = UIColor(red: 0.85, green: 0.12, blue: 0.18, alpha: 0.55).cgColor

        let logo = UIImageView(image: UIImage(named: "S1lentGramLogo"))
        logo.contentMode = .scaleAspectFit
        logo.translatesAutoresizingMaskIntoConstraints = false
        logo.layer.cornerRadius = 28
        logo.clipsToBounds = true

        let titleLabel = UILabel()
        titleLabel.text = "S1lentGram AI"
        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 24, weight: .bold)
        titleLabel.textAlignment = .center

        let subtitle = UILabel()
        subtitle.text = "Твой умный помощник внутри S1lentGram"
        subtitle.textColor = UIColor(white: 0.78, alpha: 1.0)
        subtitle.font = .systemFont(ofSize: 15)
        subtitle.textAlignment = .center
        subtitle.numberOfLines = 0

        let comingSoon = UILabel()
        comingSoon.text = "СКОРО БУДЕТ"
        comingSoon.textColor = UIColor(red: 1.0, green: 0.32, blue: 0.36, alpha: 1.0)
        comingSoon.font = .systemFont(ofSize: 12, weight: .bold)
        comingSoon.textAlignment = .center
        comingSoon.layer.borderColor = UIColor(red: 0.85, green: 0.12, blue: 0.18, alpha: 0.65).cgColor
        comingSoon.layer.borderWidth = 1
        comingSoon.layer.cornerRadius = 12
        comingSoon.clipsToBounds = true

        let heroStack = UIStackView(arrangedSubviews: [logo, titleLabel, subtitle, comingSoon])
        heroStack.axis = .vertical
        heroStack.alignment = .center
        heroStack.spacing = 12
        heroStack.translatesAutoresizingMaskIntoConstraints = false
        hero.addSubview(heroStack)
        NSLayoutConstraint.activate([
            logo.widthAnchor.constraint(equalToConstant: 76),
            logo.heightAnchor.constraint(equalToConstant: 76),
            comingSoon.heightAnchor.constraint(equalToConstant: 28),
            comingSoon.widthAnchor.constraint(equalToConstant: 126),
            heroStack.leadingAnchor.constraint(equalTo: hero.leadingAnchor, constant: 20),
            heroStack.trailingAnchor.constraint(equalTo: hero.trailingAnchor, constant: -20),
            heroStack.topAnchor.constraint(equalTo: hero.topAnchor, constant: 30),
            heroStack.bottomAnchor.constraint(equalTo: hero.bottomAnchor, constant: -30)
        ])

        self.card.backgroundColor = UIColor(red: 0.075, green: 0.085, blue: 0.125, alpha: 1.0)
        self.card.layer.cornerRadius = 18
        self.card.layer.borderWidth = 1
        self.card.layer.borderColor = UIColor(white: 1.0, alpha: 0.08).cgColor

        self.messageField.translatesAutoresizingMaskIntoConstraints = false
        self.messageField.delegate = self
        self.messageField.placeholder = "Напиши сообщение..."
        self.messageField.textColor = .white
        self.messageField.tintColor = UIColor(red: 1.0, green: 0.25, blue: 0.3, alpha: 1.0)
        self.messageField.returnKeyType = .send
        self.messageField.autocorrectionType = .yes
        self.messageField.attributedPlaceholder = NSAttributedString(
            string: "Напиши сообщение...",
            attributes: [.foregroundColor: UIColor(white: 0.55, alpha: 1.0)]
        )

        let sendButton = UIButton(type: .system)
        sendButton.setTitle("Отправить", for: .normal)
        sendButton.setTitleColor(.white, for: .normal)
        sendButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        sendButton.backgroundColor = UIColor(red: 0.78, green: 0.10, blue: 0.16, alpha: 1.0)
        sendButton.layer.cornerRadius = 12
        sendButton.addTarget(self, action: #selector(self.sendTapped), for: .touchUpInside)

        let inputRow = UIStackView(arrangedSubviews: [self.messageField, sendButton])
        inputRow.axis = .horizontal
        inputRow.alignment = .center
        inputRow.spacing = 10
        inputRow.translatesAutoresizingMaskIntoConstraints = false
        self.card.addSubview(inputRow)
        NSLayoutConstraint.activate([
            inputRow.leadingAnchor.constraint(equalTo: self.card.leadingAnchor, constant: 14),
            inputRow.trailingAnchor.constraint(equalTo: self.card.trailingAnchor, constant: -14),
            inputRow.topAnchor.constraint(equalTo: self.card.topAnchor, constant: 12),
            inputRow.bottomAnchor.constraint(equalTo: self.card.bottomAnchor, constant: -12),
            sendButton.widthAnchor.constraint(equalToConstant: 104),
            sendButton.heightAnchor.constraint(equalToConstant: 42),
            self.messageField.heightAnchor.constraint(equalToConstant: 42)
        ])

        self.statusLabel.text = "Ассистент пока готовится к запуску. Скоро будет!"
        self.statusLabel.textColor = UIColor(white: 0.65, alpha: 1.0)
        self.statusLabel.font = .systemFont(ofSize: 13)
        self.statusLabel.textAlignment = .center
        self.statusLabel.numberOfLines = 0

        stack.addArrangedSubview(hero)
        stack.addArrangedSubview(self.card)
        stack.addArrangedSubview(self.statusLabel)
    }

    @objc private func sendTapped() {
        self.messageField.resignFirstResponder()
        self.statusLabel.text = "S1lentGram AI скоро будет доступен. Сообщения пока не отправляются."
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    public func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        self.sendTapped()
        return true
    }
}
