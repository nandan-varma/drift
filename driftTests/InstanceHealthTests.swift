import Foundation
import Testing

@testable import drift

struct InstanceHealthTests {

    private func stats(successes: Int = 0, failures: Int = 0, consecutiveFailures: Int = 0,
                       avgLatencyMs: Double = 0, circuitOpenUntil: Date = .distantPast) -> InstanceHealthStore.Stats {
        InstanceHealthStore.Stats(
            successes: successes, failures: failures, consecutiveFailures: consecutiveFailures,
            avgLatencyMs: avgLatencyMs, lastAttemptAt: .distantPast, circuitOpenUntil: circuitOpenUntil
        )
    }

    @Test func orderPrefersUntrackedOverFailed() async {
        let store = InstanceHealthStore(seededStats: [
            "b.com|videos": stats(failures: 2, consecutiveFailures: 2, avgLatencyMs: 50)
        ])
        let ordered = await store.order(["b.com", "a.com"], group: "videos")
        #expect(ordered == ["a.com", "b.com"])
    }

    @Test func orderSortsByLatencyAmongTracked() async {
        let store = InstanceHealthStore(seededStats: [
            "slow.com|videos": stats(successes: 1, avgLatencyMs: 900),
            "fast.com|videos": stats(successes: 1, avgLatencyMs: 100)
        ])
        let ordered = await store.order(["slow.com", "fast.com"], group: "videos")
        #expect(ordered == ["fast.com", "slow.com"])
    }

    @Test func orderPushesOpenCircuitToBack() async {
        let open = Date().addingTimeInterval(120)
        let store = InstanceHealthStore(seededStats: [
            "blocked.com|videos": stats(successes: 1, avgLatencyMs: 10, circuitOpenUntil: open),
            "other.com|videos": stats(successes: 1, avgLatencyMs: 500)
        ])
        let ordered = await store.order(["blocked.com", "other.com"], group: "videos")
        #expect(ordered == ["other.com", "blocked.com"])
    }

    @Test func orderIsPerGroup() async {
        let store = InstanceHealthStore(seededStats: [
            "x.com|videos": stats(failures: 3, consecutiveFailures: 3)
        ])
        let videosOrder = await store.order(["x.com"], group: "videos")
        let commentsOrder = await store.order(["x.com"], group: "comments")
        #expect(videosOrder == ["x.com"])
        #expect(commentsOrder == ["x.com"])
    }

    @Test func successResetsConsecutiveFailures() async {
        let store = InstanceHealthStore(seededStats: [:])
        await store.record("x.com", group: "videos", success: false, latencyMs: 100)
        await store.record("x.com", group: "videos", success: false, latencyMs: 100)
        await store.record("x.com", group: "videos", success: true, latencyMs: 100)
        let report = await store.report()
        #expect(report.contains("circuitOpen=false"))
        #expect(!report.contains("consecutiveFailures"))
    }

    @Test func threeFailuresOpenCircuit() async {
        let store = InstanceHealthStore(seededStats: [:])
        await store.record("x.com", group: "videos", success: false, latencyMs: 100)
        await store.record("x.com", group: "videos", success: false, latencyMs: 100)
        await store.record("x.com", group: "videos", success: false, latencyMs: 100)
        let report = await store.report()
        #expect(report.contains("circuitOpen=true"))
    }

    @Test func successClearsOpenCircuit() async {
        let open = Date().addingTimeInterval(120)
        let store = InstanceHealthStore(seededStats: [
            "x.com|videos": stats(failures: 3, consecutiveFailures: 3, circuitOpenUntil: open)
        ])
        await store.record("x.com", group: "videos", success: true, latencyMs: 50)
        let report = await store.report()
        #expect(report.contains("circuitOpen=false"))
    }
}
