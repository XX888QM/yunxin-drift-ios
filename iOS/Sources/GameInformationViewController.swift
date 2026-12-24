import UIKit

enum GameInformation {
    static var privacy: String { L10n.text("privacy.body") }

    static var support: String {
        let credits = Bundle.main.url(forResource: "AssetCredits", withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        return L10n.text("support.body") + "\n\n" + L10n.text("ASSET CREDITS") + "\n" + credits
    }
}

final class GameInformationViewController: UIViewController {
    private let isPrivacy: Bool

    init(isPrivacy: Bool) {
        self.isPrivacy = isPrivacy
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = isPrivacy ? L10n.text("Privacy Policy") : L10n.text("Help & Support")
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = RaceUI.background
        navigationController?.navigationBar.tintColor = RaceUI.accent
        navigationController?.navigationBar.barTintColor = RaceUI.background
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: L10n.text("Done"), style: .done, target: self, action: #selector(close))
        navigationItem.rightBarButtonItem?.tintColor = RaceUI.accent
        let textView = UITextView()
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.isEditable = false
        textView.font = .preferredFont(forTextStyle: .body)
        textView.adjustsFontForContentSizeCategory = true
        textView.textColor = .label
        textView.backgroundColor = RaceUI.background
        textView.textContainerInset = UIEdgeInsets(top: 20, left: 16, bottom: 28, right: 16)
        textView.text = isPrivacy ? GameInformation.privacy : GameInformation.support
        textView.accessibilityIdentifier = "game.information"
        view.addSubview(textView)
        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            textView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
    }

    @objc private func close() { dismiss(animated: true) }
}
