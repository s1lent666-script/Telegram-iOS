import Foundation
import UIKit
import Display
import AsyncDisplayKit
import TelegramCore
import SSignalKit
import SwiftSignalKit
import TelegramPresentationData
import LegacyComponents
import SolidRoundedButtonNode
import RMIntro
import AuthorizationUtils

public final class AuthorizationSequenceSplashController: ViewController {
    private var controllerNode: AuthorizationSequenceSplashControllerNode {
        return self.displayNode as! AuthorizationSequenceSplashControllerNode
    }
    
    private let accountManager: AccountManager<TelegramAccountManagerTypes>
    private let account: UnauthorizedAccount
    private let theme: PresentationTheme
    
    private let controller: RMIntroViewController
    
    private var validLayout: ContainerViewLayout?
    
    var nextPressed: ((PresentationStrings?) -> Void)?
    
    private let suggestedLocalization = Promise<SuggestedLocalizationInfo?>()
    private let activateLocalizationDisposable = MetaDisposable()
    
    private let startButton: SolidRoundedButtonNode
    private var didShowS1lentGramWelcome = false
    
    init(accountManager: AccountManager<TelegramAccountManagerTypes>, account: UnauthorizedAccount, theme: PresentationTheme) {
        self.accountManager = accountManager
        self.account = account
        self.theme = theme
        
        self.suggestedLocalization.set(.single(nil)
        |> then(TelegramEngineUnauthorized(account: self.account).localization.currentlySuggestedLocalization(extractKeys: ["Login.ContinueWithLocalization"])))
        let suggestedLocalization = self.suggestedLocalization
        
        let localizationSignal = SSignal(generator: { subscriber in
            let disposable = suggestedLocalization.get().start(next: { localization in
                guard let localization = localization else {
                    return
                }
                
                var continueWithLanguageString: String = "Continue"
                for entry in localization.extractedEntries {
                    switch entry {
                        case let .string(key, value):
                            if key == "Login.ContinueWithLocalization" {
                                continueWithLanguageString = value
                            }
                        default:
                            break
                    }
                }
                
                if let available = localization.availableLocalizations.first, available.languageCode != "en" {
                    let value = TGSuggestedLocalization(info: TGAvailableLocalization(title: available.title, localizedTitle: available.localizedTitle, code: available.languageCode), continueWithLanguageString: continueWithLanguageString, chooseLanguageString: "Choose Language", chooseLanguageOtherString: "Choose Language", englishLanguageNameString: "English")
                    subscriber.putNext(value)
                }
            }, completed: {
                subscriber.putCompletion()
            })
            
            return SBlockDisposable(block: {
                disposable.dispose()
            })
        })
        
        self.controller = RMIntroViewController(backgroundColor: theme.list.plainBackgroundColor, primaryColor: theme.list.itemPrimaryTextColor, buttonColor: theme.intro.startButtonColor, accentColor: theme.list.itemAccentColor, regularDotColor: theme.intro.dotColor, highlightedDotColor: theme.list.itemAccentColor, suggestedLocalizationSignal: localizationSignal)
        
        // The tour is shown in English (it reads the en bundle); the page indicator's VoiceOver label follows it.
        self.controller.pageAccessibilityLabel = defaultPresentationStrings.VoiceOver_Common_Page
        self.controller.pageAccessibilityValue = { page, count in
            return defaultPresentationStrings.Items_NOfM("\(page)", "\(count)").string
        }

        self.startButton = SolidRoundedButtonNode(title: "Start Messaging", theme: SolidRoundedButtonTheme(theme: theme), glass: false, height: 50.0, cornerRadius: 50.0 * 0.5, isShimmering: true)
        self.startButton.accessibilityIdentifier = "Auth.Welcome.StartButton"

        super.init(navigationBarPresentationData: nil)
        
        self._hasGlassStyle = true
        
        self.supportedOrientations = ViewControllerSupportedOrientations(regularSize: .all, compactSize: .portrait)
        
        self.statusBar.statusBarStyle = theme.intro.statusBarStyle.style
        
        self.controller.startMessaging = { [weak self] in
            self?.activateLocalization("en")
        }
        self.controller.startMessagingInAlternativeLanguage = { [weak self] code in
            if let code = code {
                self?.activateLocalization(code)
            }
        }
        
        self.startButton.pressed = { [weak self] in
            self?.activateLocalization("en")
        }
        
        self.controller.createStartButton = { [weak self] width in
            let _ = self?.startButton.updateLayout(width: width, transition: .immediate)
            return self?.startButton.view
        }
    }
    
    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        self.activateLocalizationDisposable.dispose()
    }
    
    public override func loadDisplayNode() {
        self.displayNode = AuthorizationSequenceSplashControllerNode(theme: self.theme)
        self.displayNodeDidLoad()
    }
    
    func animateIn() {
        self.controller.animateIn()
    }
    
    // The intro view may sit in a band (iPhone Duo's side strip, see introFrame(layout:)); these frames are
    // handed to the next screen's node, which fills the window, so they are offset out of the intro view.
    var buttonFrame: CGRect {
        return self.startButton.frame.offsetBy(dx: self.controller.defaultFrame.minX, dy: self.controller.defaultFrame.minY)
    }
    
    var buttonTitle: String {
        return self.startButton.title ?? ""
    }
    
    var animationSnapshot: UIView? {
        let snapshotView: UIView? = self.controller.createAnimationSnapshot()
        guard let snapshot = snapshotView else {
            return nil
        }
        snapshot.frame = snapshot.frame.offsetBy(dx: self.controller.defaultFrame.minX, dy: self.controller.defaultFrame.minY)
        return snapshot
    }
    
    var textSnaphot: UIView? {
        let snapshotView: UIView? = self.controller.createTextSnapshot()
        guard let snapshot = snapshotView else {
            return nil
        }
        snapshot.frame = snapshot.frame.offsetBy(dx: self.controller.defaultFrame.minX, dy: self.controller.defaultFrame.minY)
        return snapshot
    }
    
    // iPhone Duo: beside a side strip the intro (logo, pages, Start Messaging) keeps to the band between the
    // side insets, centered on the full width on the unfolded screen (authorizationContentBand). With equal insets
    // (every other phone) it fills the window as before.
    private func introFrame(layout: ContainerViewLayout) -> CGRect {
        let (bandMinX, bandWidth) = authorizationContentBand(layout: layout)
        return CGRect(origin: CGPoint(x: bandMinX, y: 0.0), size: CGSize(width: bandWidth, height: layout.size.height))
    }
    
    private func addControllerIfNeeded() {
        if !self.controller.isViewLoaded || self.controller.view.superview == nil {
            self.displayNode.view.addSubview(self.controller.view)
            if let layout = self.validLayout {
                controller.view.frame = self.introFrame(layout: layout)
            }
            self.controller.viewDidAppear(false)
        }
    }
    
    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.addControllerIfNeeded()
        self.controller.viewWillAppear(false)
    }
    
    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        controller.viewDidAppear(animated)
        self.showS1lentGramWelcomeIfNeeded()
    }

    private func showS1lentGramWelcomeIfNeeded() {
        guard !self.didShowS1lentGramWelcome else {
            return
        }
        self.didShowS1lentGramWelcome = true

        let overlay = UIView()
        overlay.backgroundColor = .black
        overlay.alpha = 0.0
        overlay.translatesAutoresizingMaskIntoConstraints = false
        self.displayNode.view.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.leadingAnchor.constraint(equalTo: self.displayNode.view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: self.displayNode.view.trailingAnchor),
            overlay.topAnchor.constraint(equalTo: self.displayNode.view.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: self.displayNode.view.bottomAnchor)
        ])

        let logoView = UIImageView(image: UIImage(named: "S1lentGramLogo"))
        logoView.contentMode = .scaleAspectFit
        logoView.translatesAutoresizingMaskIntoConstraints = false
        logoView.layer.shadowColor = UIColor(red: 1.0, green: 0.0, blue: 0.10, alpha: 1.0).cgColor
        logoView.layer.shadowRadius = 22.0
        logoView.layer.shadowOpacity = 0.65
        logoView.layer.shadowOffset = .zero
        overlay.addSubview(logoView)

        let titleLabel = UILabel()
        titleLabel.text = "Добро пожаловать"
        titleLabel.textAlignment = .center
        titleLabel.textColor = .white
        titleLabel.font = UIFont.systemFont(ofSize: 25.0, weight: .bold)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        overlay.addSubview(titleLabel)

        let brandLabel = UILabel()
        brandLabel.text = "в S1lentGram"
        brandLabel.textAlignment = .center
        brandLabel.textColor = UIColor(red: 1.0, green: 0.08, blue: 0.18, alpha: 1.0)
        brandLabel.font = UIFont.systemFont(ofSize: 25.0, weight: .bold)
        brandLabel.translatesAutoresizingMaskIntoConstraints = false
        overlay.addSubview(brandLabel)

        NSLayoutConstraint.activate([
            logoView.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            logoView.centerYAnchor.constraint(equalTo: overlay.centerYAnchor, constant: -58.0),
            logoView.widthAnchor.constraint(equalToConstant: 148.0),
            logoView.heightAnchor.constraint(equalToConstant: 148.0),
            titleLabel.topAnchor.constraint(equalTo: logoView.bottomAnchor, constant: 25.0),
            titleLabel.leadingAnchor.constraint(equalTo: overlay.leadingAnchor, constant: 20.0),
            titleLabel.trailingAnchor.constraint(equalTo: overlay.trailingAnchor, constant: -20.0),
            brandLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3.0),
            brandLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            brandLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor)
        ])

        logoView.transform = CGAffineTransform(scaleX: 0.72, y: 0.72)
        titleLabel.alpha = 0.0
        brandLabel.alpha = 0.0
        titleLabel.transform = CGAffineTransform(translationX: 0.0, y: 12.0)
        brandLabel.transform = CGAffineTransform(translationX: 0.0, y: 12.0)

        UIView.animate(withDuration: 0.72, delay: 0.0, usingSpringWithDamping: 0.76, initialSpringVelocity: 0.2, options: [.curveEaseOut], animations: {
            overlay.alpha = 1.0
            logoView.transform = .identity
        })

        UIView.animate(withDuration: 0.48, delay: 0.38, options: [.curveEaseOut], animations: {
            titleLabel.alpha = 1.0
            titleLabel.transform = .identity
        })
        UIView.animate(withDuration: 0.48, delay: 0.58, options: [.curveEaseOut], animations: {
            brandLabel.alpha = 1.0
            brandLabel.transform = .identity
        })

        UIView.animate(withDuration: 0.45, delay: 2.45, options: [.curveEaseInOut], animations: {
            overlay.alpha = 0.0
        }, completion: { _ in
            overlay.removeFromSuperview()
        })
    }
    
    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        controller.viewWillDisappear(animated)
    }
    
    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        
        controller.viewDidDisappear(animated)
    }
    
    public override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        
        self.validLayout = layout
        let controllerFrame = self.introFrame(layout: layout)
        self.controller.defaultFrame = controllerFrame
        
        self.controllerNode.containerLayoutUpdated(layout, navigationBarHeight: 0.0, transition: transition)
        
        self.addControllerIfNeeded()
        if case .immediate = transition {
            self.controller.view.frame = controllerFrame
        } else {
            UIView.animate(withDuration: 0.3, animations: {
                self.controller.view.frame = controllerFrame
            })
        }
    }
    
    private func activateLocalization(_ code: String) {
        let currentCode = self.accountManager.transaction { transaction -> String in
            if let current = transaction.getSharedData(SharedDataKeys.localizationSettings)?.get(LocalizationSettings.self) {
                return current.primaryComponent.languageCode
            } else {
                return "en"
            }
        }
        let suggestedCode = self.suggestedLocalization.get()
        |> map { localization -> String? in
            return localization?.availableLocalizations.first?.languageCode
        }
        
        let _ = (combineLatest(currentCode, suggestedCode)
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] currentCode, suggestedCode in
            guard let strongSelf = self else {
                return
            }
            
            if let suggestedCode = suggestedCode {
                _ = TelegramEngineUnauthorized(account: strongSelf.account).localization.markSuggestedLocalizationAsSeenInteractively(languageCode: suggestedCode).start()
            }
            
            if currentCode == code {
                strongSelf.pressNext(strings: nil)
                return
            }
            
            strongSelf.controller.isEnabled = false
            strongSelf.startButton.alpha = 0.6
            let accountManager = strongSelf.accountManager
            
            strongSelf.activateLocalizationDisposable.set(TelegramEngineUnauthorized(account: strongSelf.account).localization.downloadAndApplyLocalization(accountManager: accountManager, languageCode: code).start(completed: {
                let _ = (accountManager.transaction { transaction -> PresentationStrings? in
                    let localizationSettings: LocalizationSettings?
                    if let current = transaction.getSharedData(SharedDataKeys.localizationSettings)?.get(LocalizationSettings.self) {
                        localizationSettings = current
                    } else {
                        localizationSettings = nil
                    }
                    let stringsValue: PresentationStrings
                    if let localizationSettings = localizationSettings {
                        stringsValue = PresentationStrings(primaryComponent: PresentationStrings.Component(languageCode: localizationSettings.primaryComponent.languageCode, localizedName: localizationSettings.primaryComponent.localizedName, pluralizationRulesCode: localizationSettings.primaryComponent.customPluralizationCode, dict: dictFromLocalization(localizationSettings.primaryComponent.localization)), secondaryComponent: localizationSettings.secondaryComponent.flatMap({ PresentationStrings.Component(languageCode: $0.languageCode, localizedName: $0.localizedName, pluralizationRulesCode: $0.customPluralizationCode, dict: dictFromLocalization($0.localization)) }), groupingSeparator: "")
                    } else {
                        stringsValue = defaultPresentationStrings
                    }
                    return stringsValue
                }
                |> deliverOnMainQueue).start(next: { strings in
                    self?.controller.isEnabled = true
                    self?.startButton.alpha = 1.0
                    self?.pressNext(strings: strings)
                })
            }))
        })
    }
    
    private func pressNext(strings: PresentationStrings?) {
        if let navigationController = self.navigationController, navigationController.viewControllers.last === self {
            self.nextPressed?(strings)
        }
    }
}
