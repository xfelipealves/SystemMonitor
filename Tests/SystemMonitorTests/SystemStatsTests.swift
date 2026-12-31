import Darwin
import XCTest
@testable import SystemMonitor

final class SystemStatsTests: XCTestCase {
    /// Same order as the kernel: user, system, idle, nice.
    private typealias Ticks = (UInt32, UInt32, UInt32, UInt32)

    private func usage(from old: Ticks, to new: Ticks) -> Double {
        SystemStats.cpuUsage(from: host_cpu_load_info(cpu_ticks: old), to: host_cpu_load_info(cpu_ticks: new))
    }

    func testCPUUsageIsTheBusyShareOfTheTicks() {
        XCTAssertEqual(usage(from: (100, 100, 100, 100), to: (105, 103, 130, 102)), 25)
        XCTAssertEqual(usage(from: (100, 100, 100, 100), to: (100, 100, 100, 100)), 0)
    }

    func testEveryCPUCounterCanWrapAround() {
        let last = UInt32.max  // the next tick restarts the counter from 0, so 4 means 5 ticks later
        XCTAssertEqual(usage(from: (last, 0, 0, 0), to: (4, 3, 30, 2)), 25)
        XCTAssertEqual(usage(from: (0, last, 0, 0), to: (5, 2, 30, 2)), 25)
        XCTAssertEqual(usage(from: (0, 0, last, 0), to: (5, 3, 29, 2)), 25)
        XCTAssertEqual(usage(from: (0, 0, 0, last), to: (5, 3, 30, 1)), 25)
        XCTAssertEqual(usage(from: (last, last, last, last), to: (4, 2, 29, 1)), 25)
    }

    func testCPUCounterThatGoesBackwardsCountsAsZero() {
        XCTAssertEqual(usage(from: (100, 100, 100, 100), to: (90, 103, 130, 102)), 5.0 / 35 * 100)
        XCTAssertEqual(usage(from: (100, 100, 100, 100), to: (105, 103, 90, 102)), 100)
        XCTAssertEqual(usage(from: (100, 100, 100, 100), to: (90, 90, 90, 90)), 0)
    }
}
