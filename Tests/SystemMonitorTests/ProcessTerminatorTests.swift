import AppKit
import XCTest
@testable import SystemMonitor

final class ProcessTerminatorTests: XCTestCase {
    func testHelpersAreLeftToTheirApp() {
        XCTAssertEqual(ProcessTerminator.pidsToSignal([10, 11, 12], appPIDs: [10], isApp: true), [])
        XCTAssertEqual(ProcessTerminator.pidsToSignal([11, 12], appPIDs: [], isApp: true), [11, 12])
    }

    func testProcessesThatOnlyShareANameAreAllSignaled() {
        XCTAssertEqual(ProcessTerminator.pidsToSignal([10, 11, 12], appPIDs: [10], isApp: false), [11, 12])
        XCTAssertEqual(ProcessTerminator.pidsToSignal([10, 11], appPIDs: [], isApp: false), [10, 11])
    }

    func testQuitEndsAProcess() throws {
        let sleeper = try start("/bin/sleep", ["60"])
        XCTAssertEqual(ProcessTerminator.quit(group("proc:sleep", sleeper)), 0)
        sleeper.waitUntilExit()
        XCTAssertEqual(sleeper.terminationReason, .uncaughtSignal)
        XCTAssertEqual(sleeper.terminationStatus, SIGTERM)
    }

    func testAProcessThatIgnoresQuitIsReportedAsStillRunning() throws {
        let output = Pipe()  // without a reader, the script ends: nothing else would stop it if the tests were killed
        let script = "trap '' TERM; while echo running; do sleep 0.1; done"
        let stubborn = try start("/bin/zsh", ["-f", "-c", script], output: output)
        _ = output.fileHandleForReading.availableData  // waits until the script has set its trap
        let shells = group("proc:zsh", stubborn)

        XCTAssertEqual(ProcessTerminator.quit(shells), 0)
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertEqual(ProcessTerminator.stillRunning(shells), 1)
        XCTAssertEqual(ProcessTerminator.stillRunning(shells, appPIDs: [stubborn.processIdentifier]), 0)  // may be asking to save

        XCTAssertEqual(ProcessTerminator.forceQuit(shells), 0)
        stubborn.waitUntilExit()
        XCTAssertEqual(ProcessTerminator.stillRunning(shells), 0)
    }

    func testAPIDReusedByAnotherProgramIsLeftAlone() throws {
        let sleeper = try start("/bin/sleep", ["60"])
        XCTAssertEqual(ProcessTerminator.forceQuit(group("proc:another-program", sleeper)), 0)
        sleeper.terminate()
        sleeper.waitUntilExit()
        XCTAssertEqual(sleeper.terminationStatus, SIGTERM)  // SIGKILL if Force Quit had reached it first
    }

    private func start(_ path: String, _ arguments: [String], output: Pipe? = nil) throws -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        if let output { process.standardOutput = output }
        try process.run()
        addTeardownBlock { if process.isRunning { kill(process.processIdentifier, SIGKILL) } }
        return process
    }

    private func group(_ key: String, _ process: Process) -> ProcessGroup {
        ProcessGroup(key: key, name: key, icon: NSImage(), pids: [process.processIdentifier])
    }
}
