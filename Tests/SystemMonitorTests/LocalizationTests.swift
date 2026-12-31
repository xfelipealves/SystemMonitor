import XCTest
@testable import SystemMonitor

final class LocalizationTests: XCTestCase {
    private let defaults = InMemoryDefaults()

    override func setUp() {
        L10n.defaults = defaults
    }

    override func tearDown() {
        L10n.defaults = .standard
    }

    func testLanguageIsEnglishUntilTheUserChoosesAnother() {
        XCTAssertEqual(L10n.language, .english)
        defaults.set("a language of another version", forKey: "language")
        XCTAssertEqual(L10n.language, .english)
        L10n.language = .portuguese
        XCTAssertEqual(defaults.string(forKey: "language"), "pt-BR")
    }

    func testSwitchingLanguageChangesStrings() {
        L10n.language = .english
        XCTAssertEqual(L10n.quitButton, "Quit")
        XCTAssertEqual(L10n.quitTitle("Safari"), "Quit “Safari”?")

        L10n.language = .portuguese
        XCTAssertEqual(L10n.quitButton, "Encerrar")
        XCTAssertEqual(L10n.quitTitle("Safari"), "Encerrar “Safari”?")
    }

    func testQuitMessageMentionsProcessCountOnlyForGroups() {
        L10n.language = .english
        XCTAssertFalse(L10n.quitMessage(processCount: 1).contains("processes"))
        XCTAssertTrue(L10n.quitMessage(processCount: 3).contains("3 processes"))
    }

    func testPressureSummaryIsTranslated() {
        L10n.language = .english
        XCTAssertEqual(L10n.pressureSummary(.warning, swapUsed: "1 GB"), "Memory pressure: High   ·   Swap 1 GB")
        L10n.language = .portuguese
        XCTAssertEqual(L10n.pressureSummary(.critical, swapUsed: "1 GB"), "Pressão de memória: Crítica   ·   Swap 1 GB")
    }
}

/// Keeps values for one test. Even an emptied suite of `UserDefaults` would leave a file in the user's Library.
private final class InMemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    override func string(forKey key: String) -> String? { values[key] as? String }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
}
