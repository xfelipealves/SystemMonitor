import AppKit
import XCTest
@testable import SystemMonitor

final class ProcessIdentityTests: XCTestCase {
    func testHelperIsGroupedUnderOutermostApp() {
        let identity = ProcessIdentity.classify(
            path: "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/"
                + "Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)",
            processName: "Google Chrome He",
            responsiblePath: nil)

        XCTAssertEqual(identity.key, "/Applications/Google Chrome.app")
        XCTAssertEqual(identity.name, "Google Chrome")
        XCTAssertEqual(identity.kind, .app(bundlePath: "/Applications/Google Chrome.app"))
    }

    func testXPCServiceIsGroupedUnderResponsibleApp() {
        let identity = ProcessIdentity.classify(
            path: "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/"
                + "com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent",
            processName: "com.apple.WebKi",
            responsiblePath: "/System/Applications/Calculator.app/Contents/MacOS/Calculator")

        XCTAssertEqual(identity.key, "/System/Applications/Calculator.app")
        XCTAssertEqual(identity.name, "Calculator")
    }

    func testWebContentWithoutResponsibleAppGetsFriendlyName() {
        let identity = ProcessIdentity.classify(
            path: "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/"
                + "com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent",
            processName: "com.apple.WebKi",
            responsiblePath: nil)

        XCTAssertEqual(identity.key, "proc:com.apple.WebKit.WebContent")
        XCTAssertEqual(identity.name, L10n.webPages)
        XCTAssertEqual(identity.kind, .system)
    }

    func testCommandLineToolsAreGroupedByBinaryName() {
        let identity = ProcessIdentity.classify(path: "/opt/homebrew/bin/node", processName: "node", responsiblePath: nil)

        XCTAssertEqual(identity.key, "proc:node")
        XCTAssertEqual(identity.name, "node")
        XCTAssertEqual(identity.kind, .commandLine)
    }

    func testToolNamedAfterItsVersionGetsTheNameOfItsFolder() {
        let identity = ProcessIdentity.classify(path: "/Users/me/.local/share/foo/versions/2.1.3", processName: "2.1.3",
                                                responsiblePath: nil)
        XCTAssertEqual(identity, ProcessIdentity(key: "proc:foo", name: "foo", kind: .commandLine))
        XCTAssertEqual(ProcessIdentity.classify(path: "/opt/homebrew/bin/python3.13", processName: "python3.13",
                                                responsiblePath: nil).name, "python3.13")
    }

    func testToolsInUsrLocalAreNotSystemProcesses() {
        for path in ["/usr/local/bin/node", "/usr/local/Cellar/node/24.2.0/bin/node"] {
            let identity = ProcessIdentity.classify(path: path, processName: "node", responsiblePath: nil)
            XCTAssertEqual(identity.name, "node")
            XCTAssertEqual(identity.kind, .commandLine, path)
        }
    }

    func testPythonIsACommandLineToolNotAnApp() {
        let binary = "Resources/Python.app/Contents/MacOS/Python"
        for path in ["/opt/homebrew/Cellar/python@3.13/3.13.1/Frameworks/Python.framework/Versions/3.13/" + binary,
                     "/usr/local/Cellar/python@3.13/3.13.1/Frameworks/Python.framework/Versions/3.13/" + binary,
                     "/Library/Frameworks/Python.framework/Versions/3.13/" + binary,
                     "/Library/Developer/CommandLineTools/Library/Frameworks/Python3.framework/Versions/3.9/" + binary] {
            let identity = ProcessIdentity.classify(path: path, processName: "Python", responsiblePath: nil)
            XCTAssertEqual(identity, ProcessIdentity(key: "proc:Python", name: "Python", kind: .commandLine), path)
        }
        XCTAssertEqual(ProcessIdentity.appBundlePath(in: "/Applications/Foo.app/Contents/Resources/Python.app/Contents/MacOS/Python"),
                       "/Applications/Foo.app")  // a Python that an app brings along still belongs to it
    }

    func testSystemProcesses() {
        XCTAssertEqual(ProcessIdentity.classify(path: "/usr/libexec/trustd", processName: "trustd", responsiblePath: nil).kind,
                       .system)
        XCTAssertEqual(ProcessIdentity.classify(path: "", processName: "kernel_task", responsiblePath: nil).name,
                       "kernel_task")
    }

    func testAppBundlePath() {
        XCTAssertEqual(ProcessIdentity.appBundlePath(in: "/Applications/Foo.app/Contents/MacOS/Foo"), "/Applications/Foo.app")
        XCTAssertNil(ProcessIdentity.appBundlePath(in: "/usr/bin/apparent"))
        XCTAssertEqual(ProcessIdentity.appBundlePath(in: "/Applications/Phone.app/Wrapper/Phone.app/Phone"), "/Applications/Phone.app")
        XCTAssertEqual(ProcessIdentity.appBundlePath(in: "/Users/me/Simulator/Runner.app/Runner"), "/Users/me/Simulator/Runner.app")
    }

    func testFolderNamedLikeAnAppIsNotAnApp() {
        XCTAssertNil(ProcessIdentity.appBundlePath(in: "/Users/me/sites/shop.app/server/bin/api"))
        XCTAssertEqual(ProcessIdentity.appBundlePath(in: "/Users/me/sites/shop.app/build/Shop.app/Contents/MacOS/Shop"),
                       "/Users/me/sites/shop.app/build/Shop.app")
    }

    func testAppNameIsLookedUpOnlyOnce() {
        let app = UUID().uuidString  // names stay known, so a repeated test needs a new one
        var lookUps = 0
        for _ in 0..<3 {
            let name = ProcessIdentity.appName("/Applications/\(app).app") {
                lookUps += 1
                return ($0 as NSString).lastPathComponent
            }
            XCTAssertEqual(name, app)
        }
        XCTAssertEqual(lookUps, 1)
    }

    func testDisplayNameShowsSingleLaunchingApp() {
        var group = ProcessGroup(key: "proc:node", name: "node", icon: NSImage())
        XCTAssertEqual(group.displayName, "node")
        group.launchedBy = ["Terminal"]
        XCTAssertEqual(group.displayName, "node · Terminal")
        group.launchedBy = ["Terminal", "Orca"]
        XCTAssertEqual(group.displayName, "node")  // ambiguous, so the tooltip lists them instead
    }
}
