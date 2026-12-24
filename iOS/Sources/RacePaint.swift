import UIKit

struct RacePaint: Equatable {
    enum Finish: Int { case solid, metallic, pearl, satin }

    let name: String
    let color: UIColor
    let finish: Finish

    static let catalog: [RacePaint] = [
        RacePaint(name: "Ignition orange", color: UIColor(red: 0.96, green: 0.27, blue: 0.03, alpha: 1), finish: .metallic),
        RacePaint(name: "Glacier white", color: UIColor(red: 0.88, green: 0.91, blue: 0.93, alpha: 1), finish: .pearl),
        RacePaint(name: "Signal red", color: UIColor(red: 0.74, green: 0.03, blue: 0.05, alpha: 1), finish: .metallic),
        RacePaint(name: "Obsidian", color: UIColor(red: 0.03, green: 0.035, blue: 0.045, alpha: 1), finish: .metallic),
        RacePaint(name: "Ultramarine", color: UIColor(red: 0.01, green: 0.21, blue: 0.70, alpha: 1), finish: .metallic),
        RacePaint(name: "Pine green", color: UIColor(red: 0.03, green: 0.19, blue: 0.12, alpha: 1), finish: .metallic),
        RacePaint(name: "Lagoon teal", color: UIColor(red: 0.01, green: 0.40, blue: 0.44, alpha: 1), finish: .metallic),
        RacePaint(name: "Garnet", color: UIColor(red: 0.33, green: 0.02, blue: 0.04, alpha: 1), finish: .pearl),
        RacePaint(name: "Liquid silver", color: UIColor(red: 0.62, green: 0.65, blue: 0.69, alpha: 1), finish: .metallic),
        RacePaint(name: "Solar yellow", color: UIColor(red: 0.98, green: 0.78, blue: 0.02, alpha: 1), finish: .solid),
        RacePaint(name: "Acid lime", color: UIColor(red: 0.42, green: 0.80, blue: 0.04, alpha: 1), finish: .metallic),
        RacePaint(name: "Midnight blue", color: UIColor(red: 0.02, green: 0.06, blue: 0.22, alpha: 1), finish: .pearl),
        RacePaint(name: "Ultraviolet", color: UIColor(red: 0.28, green: 0.05, blue: 0.58, alpha: 1), finish: .pearl),
        RacePaint(name: "Sandstorm", color: UIColor(red: 0.60, green: 0.45, blue: 0.25, alpha: 1), finish: .satin),
        RacePaint(name: "Cement grey", color: UIColor(red: 0.20, green: 0.21, blue: 0.22, alpha: 1), finish: .solid),
        RacePaint(name: "Rose copper", color: UIColor(red: 0.72, green: 0.31, blue: 0.24, alpha: 1), finish: .satin)
    ]

    static func factory(for vehicleID: Int) -> Int {
        let order = [0, 1, 2, 3, 4, 5, 0, 6, 7, 8, 9, 10, 11, 12, 13]
        return order.indices.contains(vehicleID) ? order[vehicleID] : 0
    }
}
