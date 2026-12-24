import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        #if DEBUG
        window.rootViewController = RaceCanvasController.wrap(makeGame())
        #else
        window.rootViewController = makeGame()
        #endif
        self.window = window
        window.makeKeyAndVisible()
    }

    private func makeGame() -> RacingGameViewController {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let flag = arguments.firstIndex(of: "-raceUITestProfile") {
            guard flag + 1 < arguments.count, let id = UUID(uuidString: arguments[flag + 1]) else {
                preconditionFailure("The test profile must be a UUID")
            }
            let domain = "com.yunxin.drift.uitest.\(id.uuidString)"
            guard let defaults = UserDefaults(suiteName: domain) else {
                preconditionFailure("Cannot open the test profile")
            }
            let store = SaveStore(defaults: defaults)
            if UserDefaults.standard.bool(forKey: "raceUITestFresh") {
                defaults.removePersistentDomain(forName: domain)
                if UserDefaults.standard.integer(forKey: "raceUITestCoins") == 1_100 {
                    store.save(SaveData(coins: 1_100))
                }
            }
            let career = RaceCareer(store: store, defaults: defaults)
            let game = RacingGameViewController(career: career, preferences: defaults, opens: true)
            game.view.accessibilityIdentifier = "race.uitest"
            return game
        }
        #endif
        return RacingGameViewController(opens: true) { .random(in: .min ... .max) }
    }

    func sceneWillResignActive(_ scene: UIScene) {
        (window?.rootViewController as? RacingGameViewController)?.sceneWillResignActive()
    }
}
