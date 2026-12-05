//
//  LinkProbe.swift
//  Wind Run
//

import Foundation
import Observation
import OSLog
import WatchConnectivity

/// How long one way of talking to the other device took, over many tries, in milliseconds.
nonisolated struct LinkProbeStats: Equatable, Sendable, Identifiable {
    var channel: LinkProbe.Channel
    /// Round trips that came back, in milliseconds: there and back again, timed on this device's clock only.
    var samples: [Double]
    /// Tries that never came back in time.
    var lost: Int

    var id: String { channel.rawValue }
    var sorted: [Double] { samples.sorted() }
    var minimum: Double? { samples.min() }
    var maximum: Double? { samples.max() }
    var average: Double? { samples.isEmpty ? nil : samples.reduce(0, +) / Double(samples.count) }
    var median: Double? { Self.percentile(0.5, of: sorted) }
    var p95: Double? { Self.percentile(0.95, of: sorted) }

    /// The value at `fraction` of the way through `values`, which are sorted, by nearest rank.
    static func percentile(_ fraction: Double, of values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let rank = Int((fraction * Double(values.count)).rounded(.up))
        return values[min(values.count, max(1, rank)) - 1]
    }

    /// One line, such as "message n=50 lost=0 min=12.1 avg=20.3 p50=18.0 p95=40.2 max=61.0 ms".
    var summary: String {
        func ms(_ value: Double?) -> String { value.map { String(format: "%.1f", $0) } ?? "-" }
        return "\(channel.rawValue) n=\(samples.count) lost=\(lost) min=\(ms(minimum)) avg=\(ms(average)) "
            + "p50=\(ms(median)) p95=\(ms(p95)) max=\(ms(maximum)) ms"
    }
}

/// Times the link between iPhone and Apple Watch: how long a change made on one takes to reach the other
/// and come back, for each way the app sends things. Only round trips are timed, on the sending device's own
/// clock, so the two devices' clocks never need to agree. Each try carries a counter and nothing else.
@Observable
final class LinkProbe {
    static let shared = LinkProbe()

    /// The ways the app sends things to the other device.
    nonisolated enum Channel: String, CaseIterable, Sendable {
        /// `sendMessage`: live run status, Pause, Resume, Finish, and settings while the other device is awake.
        case message
        /// `updateApplicationContext`: settings, coach sessions and saved workouts, whenever the system sends them.
        case context
        /// `transferUserInfo`: commands queued while the other device is away.
        case userInfo
    }

    /// A try, sent by any channel: [counter, channel].
    nonisolated static let field = "linkProbe"
    /// The answer to a try sent without a reply handler: the try's counter.
    nonisolated static let ackField = "linkProbeAck"

    private(set) var isRunning = false
    private(set) var results: [LinkProbeStats] = []
    /// Why the last test couldn't run, or nil.
    private(set) var problem: String?

    @ObservationIgnored private var nextID = 0
    @ObservationIgnored private var waiting: [Int: CheckedContinuation<Bool, Never>] = [:]

    /// How long a try waits for its answer before it counts as lost.
    static func timeout(for channel: Channel) -> Duration {
        channel == .message ? .seconds(3) : .seconds(10)
    }

    /// Sends `count` tries down each channel in turn and keeps the round-trip times.
    func run(count: Int = 30, channels: [Channel] = Channel.allCases) async {
        guard !isRunning else { return }
        let session = WCSession.default
        guard WCSession.isSupported(), session.activationState == .activated else {
            problem = "Not connected to the other device yet."
            return
        }
        guard session.isReachable else {
            problem = "The other device isn't reachable. Open Wind Run on it and try again."
            return
        }
        isRunning = true
        problem = nil
        results = []
        Trace.log(.watch, "Link test started", ["tries": count])
        for channel in channels {
            var stats = LinkProbeStats(channel: channel, samples: [], lost: 0)
            for _ in 0..<count {
                if let ms = await probe(channel) {
                    stats.samples.append(ms)
                } else {
                    stats.lost += 1
                }
                results = results.filter { $0.channel != channel } + [stats]
                // A short gap, like a runner's changes, rather than a flood.
                try? await Task.sleep(for: .milliseconds(50))
            }
            Trace.log(.watch, "Link test", [
                "channel": channel.rawValue, "tries": count, "lost": stats.lost,
                "avgMs": stats.average ?? -1, "p95Ms": stats.p95 ?? -1, "maxMs": stats.maximum ?? -1,
            ])
            Logger.settings.notice("[LinkProbe] \(stats.summary, privacy: .public)")
            print("[LinkProbe] \(stats.summary)")
        }
        // The last context carried a try. Send the plain one again so the try doesn't linger.
        SettingsSync.shared.resend()
        isRunning = false
    }

    /// One try down `channel`: its round trip in milliseconds, or nil when no answer came in time.
    private func probe(_ channel: Channel) async -> Double? {
        let session = WCSession.default
        nextID += 1
        let id = nextID
        let payload: [String: Any] = [Self.field: [id, channel.rawValue]]
        let start = DispatchTime.now().uptimeNanoseconds
        let answered: Bool = await withCheckedContinuation { continuation in
            waiting[id] = continuation
            switch channel {
            case .message:
                session.sendMessage(payload, replyHandler: { reply in
                    guard let back = reply[Self.ackField] as? Int else { return }
                    Task { @MainActor in self.answered(back) }
                }, errorHandler: { _ in
                    Task { @MainActor in self.lost(id) }
                })
            case .context:
                var context = SettingsSync.shared.applicationContext()
                context[Self.field] = payload[Self.field]
                do {
                    try session.updateApplicationContext(context)
                } catch {
                    lost(id)
                }
            case .userInfo:
                session.transferUserInfo(payload)
            }
            Task { [weak self] in
                try? await Task.sleep(for: Self.timeout(for: channel))
                self?.lost(id)
            }
        }
        guard answered else { return nil }
        return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    }

    private func answered(_ id: Int) {
        waiting.removeValue(forKey: id)?.resume(returning: true)
    }

    private func lost(_ id: Int) {
        waiting.removeValue(forKey: id)?.resume(returning: false)
    }

    // MARK: The answering device

    /// A try or an answer, from any channel. Returns false for anything else. A try is answered once it has
    /// reached the main actor, where a change would show on screen, so the time includes that hop.
    nonisolated static func receive(_ message: [String: Any], replyHandler: (([String: Any]) -> Void)? = nil) -> Bool {
        if let id = message[ackField] as? Int {
            Task { @MainActor in LinkProbe.shared.answered(id) }
            return true
        }
        guard let probe = message[field] as? [Any], let id = probe.first as? Int else { return false }
        nonisolated(unsafe) let reply = replyHandler
        Task { @MainActor in
            if let reply {
                reply([ackField: id])
            } else if WCSession.default.isReachable {
                WCSession.default.sendMessage([ackField: id], replyHandler: nil, errorHandler: nil)
            }
        }
        return true
    }

    #if DEBUG
    /// Runs the test once the link is up when launched with `-linkProbe <tries>`, for the paired simulators.
    /// Debug builds only.
    static func runIfRequested() {
        let count = UserDefaults.standard.integer(forKey: "linkProbe")
        guard count > 0 else { return }
        Task { @MainActor in
            // Waits up to a minute for the other device to come within reach.
            for _ in 0..<120 {
                if WCSession.default.activationState == .activated, WCSession.default.isReachable { break }
                try? await Task.sleep(for: .milliseconds(500))
            }
            print("[LinkProbe] reachable=\(WCSession.default.isReachable)")
            await LinkProbe.shared.run(count: count)
            if let problem = LinkProbe.shared.problem { print("[LinkProbe] \(problem)") }
            print("[LinkProbe] done")
        }
    }
    #endif
}
