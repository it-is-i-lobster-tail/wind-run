//
//  ResponsivenessProbe.swift
//  Wind Run
//

#if DEBUG
import Foundation
import Darwin

/// Measures how quickly the app answers: how long after the process started the first screen appeared, and
/// how long the main thread kept a tap waiting. Launch with `-responsivenessProbe YES` to print a summary
/// every ten seconds. Debug builds only, for the simulators.
nonisolated final class ResponsivenessProbe: @unchecked Sendable {
    static let shared = ResponsivenessProbe()

    static var isRequested: Bool { UserDefaults.standard.bool(forKey: "responsivenessProbe") }

    private let lock = NSLock()
    private var delays: [Double] = []
    private var started = false
    private var firstFrameLogged = false

    /// Starts watching the main thread when the launch arguments ask for it.
    static func startIfRequested() {
        guard isRequested else { return }
        shared.start()
    }

    /// The first screen appeared: prints how long after the process started.
    static func firstFrame(_ screen: String) {
        guard isRequested else { return }
        shared.lock.lock()
        let first = !shared.firstFrameLogged
        shared.firstFrameLogged = true
        shared.lock.unlock()
        guard first, let launched = processStart() else { return }
        let ms = Date.now.timeIntervalSince(launched) * 1000
        print("[Responsiveness] first frame \(screen) after \(String(format: "%.0f", ms)) ms from process start")
    }

    private func start() {
        lock.lock()
        defer { lock.unlock() }
        guard !started else { return }
        started = true
        let thread = Thread { [self] in loop() }
        thread.name = "ResponsivenessProbe"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    /// Every 20 ms, asks the main thread to run an empty block and times how long it took to get to it.
    private func loop() {
        var lastReport = DispatchTime.now().uptimeNanoseconds
        while true {
            let asked = DispatchTime.now().uptimeNanoseconds
            let done = DispatchSemaphore(value: 0)
            DispatchQueue.main.async { done.signal() }
            done.wait()
            let delay = Double(DispatchTime.now().uptimeNanoseconds - asked) / 1_000_000
            lock.lock()
            delays.append(delay)
            lock.unlock()
            if DispatchTime.now().uptimeNanoseconds - lastReport > 10_000_000_000 {
                report()
                lastReport = DispatchTime.now().uptimeNanoseconds
            }
            Thread.sleep(forTimeInterval: 0.02)
        }
    }

    private func report() {
        lock.lock()
        let values = delays.sorted()
        delays.removeAll(keepingCapacity: true)
        lock.unlock()
        guard !values.isEmpty else { return }
        let average = values.reduce(0, +) / Double(values.count)
        let p95 = LinkProbeStats.percentile(0.95, of: values) ?? 0
        let over50 = values.filter { $0 > 50 }.count
        let over100 = values.filter { $0 > 100 }.count
        let over250 = values.filter { $0 > 250 }.count
        print(String(
            format: "[Responsiveness] main thread n=%d avg=%.1f p95=%.1f max=%.1f ms, >50ms=%d >100ms=%d >250ms=%d",
            values.count, average, p95, values.last ?? 0, over50, over100, over250
        ))
    }

    /// When this process started, from the kernel.
    private static func processStart() -> Date? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: TimeInterval(start.tv_sec) + TimeInterval(start.tv_usec) / 1_000_000)
    }
}
#endif
