#if DEBUG
import Foundation
import Metal

final class RaceFrameMeter: @unchecked Sendable {
    static let shared = RaceFrameMeter()
    static let enabled = UserDefaults.standard.double(forKey: "raceStats") > 0

    private struct Sample { let at: Double; let gpu: Double }
    private let lock = NSLock()
    private var frames = [Sample]()
    private var ticks = [Double]()
    private var cpu = [Double]()
    private var slow = [[Double]]()
    private var started: Double?
    private var written = false
    private let span = UserDefaults.standard.double(forKey: "raceStats")

    func track(_ buffer: MTLCommandBuffer) {
        guard Self.enabled else { return }
        buffer.addCompletedHandler { [weak self] done in
            guard let self else { return }
            self.lock.lock()
            if self.started != nil, !self.written {
                self.frames.append(Sample(at: done.gpuEndTime, gpu: done.gpuEndTime - done.gpuStartTime))
            }
            self.lock.unlock()
        }
    }

    func tick(at time: Double, work: Double, race: Double) {
        guard Self.enabled else { return }
        lock.lock()
        defer { lock.unlock() }
        guard !written else { return }
        if started == nil { started = time }
        if let last = ticks.last, time - last > 0.025 { slow.append([(time - (started ?? time)), (time - last) * 1000, race]) }
        ticks.append(time)
        cpu.append(work)
        if let started, time - started >= span {
            written = true
            write()
        }
    }

    private func write() {
        func intervals(_ values: [Double]) -> [Double] { zip(values.dropFirst(), values).map { ($0 - $1) * 1000 } }
        func summary(_ values: [Double]) -> [String: Double] {
            let sorted = values.sorted()
            guard !sorted.isEmpty else { return [:] }
            func at(_ share: Double) -> Double { sorted[min(sorted.count - 1, Int(Double(sorted.count) * share))] }
            return ["mean": sorted.reduce(0, +) / Double(sorted.count), "p50": at(0.5), "p95": at(0.95), "p99": at(0.99),
                    "max": sorted[sorted.count - 1], "count": Double(sorted.count),
                    "over20ms": Double(sorted.filter { $0 > 20 }.count), "over34ms": Double(sorted.filter { $0 > 34 }.count)]
        }
        let report: [String: Any] = ["slow": slow, "gpuFrame": summary(intervals(frames.map(\.at))), "gpuTime": summary(frames.map { $0.gpu * 1000 }),
                      "displayLink": summary(intervals(ticks)), "mainWork": summary(cpu.map { $0 * 1000 })]
        guard let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
              let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) else { return }
        try? data.write(to: folder.appendingPathComponent("race-stats.json"))
    }
}
#endif
