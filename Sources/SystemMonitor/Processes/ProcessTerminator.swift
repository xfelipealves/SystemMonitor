import AppKit

/// Quits process groups. Both functions return how many processes could not be signaled.
enum ProcessTerminator {
    /// Asks politely: apps get the same request as ⌘Q (and may ask to save), other processes get SIGTERM.
    static func quit(_ group: ProcessGroup) -> Int {
        let pids = Set(livePIDs(of: group))
        let apps = NSWorkspace.shared.runningApplications.filter { pids.contains($0.processIdentifier) }
        let others = pidsToSignal(pids, appPIDs: Set(apps.map(\.processIdentifier)), isApp: group.isApp)
        return apps.filter { !$0.terminate() }.count + send(SIGTERM, to: others)
    }

    /// Which processes need SIGTERM besides the ⌘Q request. An app's helpers exit together with it, but processes that
    /// only share a name don't: one Python script with a window says nothing about the others.
    static func pidsToSignal(_ pids: Set<pid_t>, appPIDs: Set<pid_t>, isApp: Bool) -> Set<pid_t> {
        isApp && !appPIDs.isEmpty ? [] : pids.subtracting(appPIDs)
    }

    /// Ends every process of the group immediately. Unsaved changes are lost.
    static func forceQuit(_ group: ProcessGroup) -> Int {
        send(SIGKILL, to: livePIDs(of: group))
    }

    /// How many processes of the group ignored SIGTERM, as shells do. One with a window doesn't count: it may be asking
    /// to save.
    static func stillRunning(_ group: ProcessGroup, appPIDs: Set<pid_t> = runningAppPIDs()) -> Int {
        livePIDs(of: group)
            .filter { !appPIDs.contains($0) && LibProc.resourceUsage(of: $0) != nil }  // nil once a process has exited
            .count
    }

    static func runningAppPIDs() -> Set<pid_t> {
        Set(NSWorkspace.shared.runningApplications.map(\.processIdentifier))
    }

    /// Skips PIDs that were reused by another program since the group was sampled.
    private static func livePIDs(of group: ProcessGroup) -> [pid_t] {
        group.pids.filter { ProcessIdentity.of(pid: $0).key == group.key }
    }

    private static func send<PIDs: Sequence>(_ signal: Int32, to pids: PIDs) -> Int where PIDs.Element == pid_t {
        pids.filter { kill($0, signal) != 0 }.count
    }
}
