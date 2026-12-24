#if DEBUG
import Foundation
import UIKit
import simd

enum RaceDebugPilot: String {
    case race, drift, flat, idle
}

@MainActor struct RaceDebugLaunch {
    let screen: String
    let track: Int
    let mode: RaceMode
    let vehicle: Int?
    let preview: Int?
    let clean: Bool
    let skip: Double
    let pilot: RaceDebugPilot
    let pace: Double
    let coins: Int?

    static var current: RaceDebugLaunch? {
        let defaults = UserDefaults.standard
        guard let screen = defaults.string(forKey: "raceScreen") else { return nil }
        return RaceDebugLaunch(
            screen: screen,
            track: defaults.integer(forKey: "raceTrack"),
            mode: RaceMode(rawValue: defaults.integer(forKey: "raceMode")) ?? .circuit,
            vehicle: defaults.object(forKey: "raceVehicle") == nil ? nil : defaults.integer(forKey: "raceVehicle"),
            preview: defaults.object(forKey: "racePreview") == nil ? nil : defaults.integer(forKey: "racePreview"),
            clean: defaults.bool(forKey: "raceClean"),
            skip: max(0, min(240, defaults.double(forKey: "raceSkip"))),
            pilot: defaults.string(forKey: "racePilot").flatMap(RaceDebugPilot.init) ?? .race,
            pace: defaults.object(forKey: "racePace") == nil ? 0.88 : defaults.double(forKey: "racePace"),
            coins: defaults.object(forKey: "raceCoins") == nil ? nil : defaults.integer(forKey: "raceCoins"))
    }

    private static var readyFile: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("debug-ready")
    }

    static var loadCost = [String: Double]()

    static func measured<T>(_ name: String, _ work: () throws -> T) rethrows -> T {
        func cpu() -> Double {
            var now = timespec()
            clock_gettime(CLOCK_THREAD_CPUTIME_ID, &now)
            return Double(now.tv_sec) + Double(now.tv_nsec) / 1e9
        }
        let began = cpu()
        defer { loadCost[name] = cpu() - began }
        return try work()
    }

    static func markReady() {
        guard let readyFile, let data = try? JSONSerialization.data(withJSONObject: loadCost, options: .sortedKeys) else { return }
        try? data.write(to: readyFile)
    }

    static func driftInput(_ race: RaceSimulation, grip: RaceInput) -> RaceInput {
        let car = race.player
        guard race.mode != .free else {
            let turning = car.speed > 12
            return RaceInput(steering: turning ? 0.75 : 0.1, throttle: 1, drift: turning)
        }
        let bend = race.track.curvature(at: car.lastAlong + 3)
        let sign = bend > 0 ? 1.0 : -1.0
        guard abs(bend) > 0.009, car.speed > 12, car.lateral * sign < 4 else { return grip }
        let target = race.track.sample(at: car.lastAlong + 10 + car.speed * 0.45).position - car.position
        let error = raceAngle(atan2(target.x, target.y) - atan2(car.velocity.x, car.velocity.y))
        guard abs(error) < 0.78, error * sign > -0.1 else { return grip }
        return RaceInput(steering: sign * 0.7, throttle: 1, drift: true)
    }
}

final class RaceCanvasController: UIViewController {
    private let game: UIViewController
    private let canvas: CGSize

    private init(_ game: UIViewController, canvas: CGSize) {
        self.game = game
        self.canvas = canvas
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    static func wrap(_ game: UIViewController) -> UIViewController {
        let parts = (UserDefaults.standard.string(forKey: "raceCanvas") ?? "").split(separator: "x").compactMap { Double($0) }
        guard parts.count == 2 else { return game }
        return RaceCanvasController(game, canvas: CGSize(width: parts[0], height: parts[1]))
    }

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .darkGray
        addChild(game)
        game.view.clipsToBounds = true
        view.addSubview(game.view)
        game.didMove(toParent: self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let area = view.bounds.inset(by: view.safeAreaInsets)
        let fit = min(area.width / canvas.width, area.height / canvas.height)
        game.view.transform = .identity
        game.view.bounds = CGRect(origin: .zero, size: canvas)
        game.view.center = CGPoint(x: area.midX, y: area.midY)
        game.view.transform = CGAffineTransform(scaleX: fit, y: fit)
    }
}
#endif
