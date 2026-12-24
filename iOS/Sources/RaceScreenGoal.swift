import Foundation

struct RaceMilestone: Equatable {
    let trackID: Int
    let mode: RaceMode
    let stars: Int

    static func next(for career: RaceCareer) -> RaceMilestone? {
        guard let goal = career.nextEvent, case .event(let trackID, let mode) = goal.kind else { return nil }
        return RaceMilestone(trackID: trackID, mode: mode, stars: goal.current)
    }

    static func objective(trackID: Int, mode: RaceMode, star: Int) -> String {
        switch mode {
        case .circuit: return L10n.text(["Finish the race", "Finish in the top three", "Win the race"][min(2, max(0, star))])
        case .drift: return L10n.text("Score %@ drift points", grouped(RaceObjectives.driftThresholds(trackID: trackID)[min(2, max(0, star))]))
        case .checkpoint:
            return star == 0 ? L10n.text("Clear all %ld gates", RaceSimulation.checkpointCount) : L10n.text("Hit %ld blue lanes", star == 1 ? 3 : 5)
        case .free: return L10n.text("Drive any way you like")
        }
    }

    var objective: String { Self.objective(trackID: trackID, mode: mode, star: stars) }

    private static func grouped(_ value: Int) -> String { value.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US"))) }
}

struct RaceTicket: Equatable {
    enum Target { case events, garage(Int), upgrades }

    let text: String
    let icon: String
    let count: String
    let share: Double
    let ready: Bool
    let target: Target

    static func == (a: RaceTicket, b: RaceTicket) -> Bool { a.text == b.text && a.count == b.count }

    static func current(for career: RaceCareer) -> RaceTicket? {
        let goal = career.nextGoal
        if case .event = goal.kind { return make(career.nextCircuit ?? career.nextCar) }
        return make(goal)
    }

    static func make(_ goal: RaceCareerGoal?) -> RaceTicket? {
        guard let goal else { return nil }
        let count = "\(goal.current.formatted(.number.locale(Locale(identifier: "en_US"))))/\(goal.target.formatted(.number.locale(Locale(identifier: "en_US"))))"
        switch goal.kind {
        case .car(let id):
            let title = VehicleSkin.catalog[id].title
            return RaceTicket(text: goal.isReady ? L10n.text("You can unlock %@", title) : L10n.text("Saving for %@", title), icon: "car",
                              count: goal.isReady ? "" : count, share: goal.progress, ready: goal.isReady, target: .garage(id))
        case .upgrade(let kind):
            let name = L10n.text(kind == .steer ? "Handling" : kind == .magnet ? "Engine" : "Armor")
            return RaceTicket(text: goal.isReady ? L10n.text("%@ upgrade within reach", name) : L10n.text("Saving for a %@ upgrade", name), icon: "wrench",
                              count: goal.isReady ? "" : count, share: goal.progress, ready: goal.isReady, target: .upgrades)
        case .circuit(let id):
            let name = L10n.text(RaceTrack.with(id: id).name)
            return RaceTicket(text: goal.missing == 1 ? L10n.text("1 more star opens %@", name) : L10n.text("%ld more stars open %@", goal.missing, name), icon: "lock", count: count,
                              share: goal.progress, ready: false, target: .events)
        case .event, .complete:
            return nil
        }
    }
}
