import Darwin
import Foundation

/// What a process is grouped under in the menu: an app, or a named command-line or system process.
struct ProcessIdentity: Equatable {
    enum Kind: Equatable {
        case app(bundlePath: String)
        case commandLine
        case system
    }

    /// Outermost `.app` bundle path, or `proc:<binary name>` for processes outside an app.
    let key: String
    static let processKeyPrefix = "proc:"
    let name: String
    let kind: Kind

    static func of(pid: pid_t) -> ProcessIdentity {
        let path = LibProc.executablePath(of: pid)
        // XPC services (Safari's web pages, for example) belong to the app that launched them.
        let responsiblePath = path.contains(".xpc/")
            ? LibProc.responsiblePID(for: pid).map(LibProc.executablePath(of:))
            : nil
        return classify(path: path, processName: LibProc.name(of: pid), responsiblePath: responsiblePath)
    }

    /// The grouping rule, free of system calls so it can be unit tested.
    static func classify(path: String, processName: String, responsiblePath: String?) -> ProcessIdentity {
        if let bundlePath = appBundlePath(in: path) ?? responsiblePath.flatMap(appBundlePath(in:)) {
            return ProcessIdentity(key: bundlePath, name: appName(bundlePath), kind: .app(bundlePath: bundlePath))
        }

        let binaryName = path.isEmpty ? processName : toolName(in: path)
        let name = binaryName == "com.apple.WebKit.WebContent" ? L10n.webPages : binaryName
        let isSystem = path.isEmpty || (systemPrefixes.contains { path.hasPrefix($0) } && !path.hasPrefix(userToolsPrefix))
        return ProcessIdentity(key: processKeyPrefix + binaryName, name: name, kind: isSystem ? .system : .commandLine)
    }

    /// The binary's name. Some installers name it after the version, so ".../foo/versions/2.1.3" → "foo".
    private static func toolName(in path: String) -> String {
        let fileName = (path as NSString).lastPathComponent
        guard isVersion(fileName) else { return fileName }
        return (path as NSString).pathComponents.last { $0 != "/" && $0 != "versions" && !isVersion($0) } ?? fileName
    }

    private static func isVersion(_ name: String) -> Bool {
        name.contains(".") && name.allSatisfy { $0 == "." || $0.isNumber }
    }

    /// "/Applications/Foo.app/Contents/MacOS/Foo" → "/Applications/Foo.app" (outermost bundle).
    static func appBundlePath(in path: String) -> String? {
        var start = path.startIndex
        while let range = path.range(of: ".app/", range: start..<path.endIndex) {
            let inside = path[range.upperBound...]
            if !inside.contains("/") || bundleFolders.contains(where: inside.hasPrefix) {
                let bundlePath = String(path[..<range.lowerBound]) + ".app"
                return bundlePath.hasSuffix(hiddenPythonApp) ? nil : bundlePath
            }
            start = range.upperBound  // a plain folder that happens to be called "something.app"
        }
        return nil
    }

    /// The app a command-line process was started from, e.g. "Terminal" for a `node` run in it.
    static func launchingApp(of pid: pid_t) -> String? {
        LibProc.responsiblePID(for: pid)
            .map(LibProc.executablePath(of:))
            .flatMap(appBundlePath(in:))
            .map { appName($0) }
    }

    private static let systemPrefixes = ["/System/", "/usr/", "/sbin/", "/bin/", "/Library/Apple/"]
    /// Homebrew on Intel, the Node.js installer and others put their tools here. macOS puts nothing in it.
    private static let userToolsPrefix = "/usr/local/"
    /// What an app bundle has inside: Mac apps, then iPhone apps (in the Simulator, the binary can also be at the top).
    private static let bundleFolders = ["Contents/", "Wrapper/", "PlugIns/", "Frameworks/"]
    /// Python from Homebrew, python.org or Apple runs every script inside this hidden app. It is a command-line tool.
    private static let hiddenPythonApp = "/Resources/Python.app"

    /// Names already looked up, by bundle path. Asking macOS again for every process was most of the cost of a refresh.
    private static var appNames: [String: String] = [:]

    static func appName(_ bundlePath: String,
                        lookUp: (String) -> String = FileManager.default.displayName(atPath:)) -> String {
        if let known = appNames[bundlePath] { return known }
        let fileName = lookUp(bundlePath)
        let name = fileName.hasSuffix(".app") ? String(fileName.dropLast(4)) : fileName
        appNames[bundlePath] = name
        return name
    }
}
