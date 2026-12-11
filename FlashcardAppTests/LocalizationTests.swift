import XCTest
@testable import FlashcardApp

/// Vietnamese, English and Japanese are all required. These tests read the tables Xcode compiled from
/// `Localizable.xcstrings` into the app bundle, so a missing or broken translation fails the build's tests.
final class LocalizationTests: XCTestCase {

    private let appBundle = Bundle(for: HomePresenter.self)
    private let required = ["en", "vi", "ja"]

    private func table(_ language: String) throws -> [String: String] {
        let path = try XCTUnwrap(
            appBundle.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: language),
            "Localizable.strings is missing for \(language)")
        return try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String])
    }

    /// `%@`, `%lld`, `%1$@` … reduced to their conversion, in positional order.
    private func placeholders(_ text: String) -> [String] {
        let pattern = try! NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:\\.\\d+)?(@|lld|ld|d|f)")
        let range = NSRange(text.startIndex..., in: text)
        return pattern.matches(in: text, range: range).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        }
    }

    func test_appShipsExactlyVietnameseEnglishAndJapanese() {
        let shipped = Set(appBundle.localizations).subtracting(["Base"])
        XCTAssertEqual(shipped, Set(required))
    }

    func test_everyLanguageHasTheSameKeys() throws {
        let tables = try required.map { ($0, try table($0)) }
        let reference = Set(tables[0].1.keys)
        XCTAssertGreaterThan(reference.count, 80, "The catalog looks empty")
        for (language, strings) in tables {
            XCTAssertEqual(Set(strings.keys), reference, "\(language) has different keys than \(tables[0].0)")
        }
    }

    func test_translationsAreFilledInAndKeepTheirPlaceholders() throws {
        let english = try table("en")
        // Brand names, addresses and loanwords that legitimately read the same in the other languages.
        let sameAsKey: Set<String> = ["email@domain.com", "OK", "Kanji", "Loto", "Loto 6", "Loto 7"]
        for language in ["vi", "ja"] {
            let strings = try table(language)
            for (key, value) in strings {
                XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(language): empty value for \(key)")
                if !sameAsKey.contains(key), key == english[key] {
                    XCTAssertNotEqual(value, key, "\(language): \(key) is still untranslated")
                }
                XCTAssertEqual(placeholders(value), placeholders(english[key] ?? key),
                               "\(language): placeholders of \(key) differ from English")
            }
        }
    }

    func test_japaneseCopyIsActuallyJapaneseAndVietnameseKeepsItsDiacritics() throws {
        let japanese = try table("ja")
        let kana = CharacterSet(charactersIn: "\u{3040}"..."\u{30FF}").union(CharacterSet(charactersIn: "\u{4E00}"..."\u{9FFF}"))
        let latinOnlyAllowed: Set<String> = ["email@domain.com", "OK"]
        for (key, value) in japanese where !latinOnlyAllowed.contains(key) {
            XCTAssertNotNil(value.unicodeScalars.first(where: kana.contains), "ja: \(key) → \(value) has no Japanese characters")
        }
        XCTAssertEqual(try table("vi")["Levels"], "Cấp độ")
        XCTAssertEqual(japanese["Levels"], "レベル")
        XCTAssertEqual(try table("en")["Levels"], "Levels")
    }

    func test_appLanguageFollowsPreferredLocalizationAndFallsBackToEnglish() {
        XCTAssertEqual(AppLanguage.resolve(["vi"]), .vietnamese)
        XCTAssertEqual(AppLanguage.resolve(["ja-JP"]), .japanese)
        XCTAssertEqual(AppLanguage.resolve(["en_GB"]), .english)
        XCTAssertEqual(AppLanguage.resolve(["fr", "ja"]), .japanese, "The first supported preference wins")
        XCTAssertEqual(AppLanguage.resolve(["fr", "de"]), .english)
        XCTAssertEqual(AppLanguage.resolve([]), .english)
    }

    func test_numbersFollowTheAppLanguageNotTheRegion() {
        XCTAssertEqual(1538.formatted(.number.locale(AppLanguage.vietnamese.locale)), "1.538")
        XCTAssertEqual(1538.formatted(.number.locale(AppLanguage.english.locale)), "1,538")
        XCTAssertEqual(1538.formatted(.number.locale(AppLanguage.japanese.locale)), "1,538")
    }

    func test_languageNamesAreWrittenInTheirOwnLanguage() {
        XCTAssertEqual(AppLanguage.allCases.map(\.nativeName), ["Tiếng Việt", "English", "日本語"])
    }

    func test_languageOptionPinsOnlyTheLanguagesItNamesAndFallsBackToTheSystem() {
        XCTAssertNil(LanguageOption.system.appleLanguages, "System removes the override so iOS picks the device language")
        XCTAssertEqual(LanguageOption.japanese.appleLanguages, ["ja"])
        XCTAssertNil(LanguageOption.system.appLanguage)
        XCTAssertEqual(LanguageOption.vietnamese.appLanguage, .vietnamese)
        XCTAssertEqual(LanguageOption.resolve("en"), .english)
        XCTAssertEqual(LanguageOption.resolve("fr"), .system, "An unsupported stored value follows the system")
        XCTAssertEqual(LanguageOption.allCases.map(\.title), [NSLocalizedString("System", comment: ""), "Tiếng Việt", "English", "日本語"])
    }

    /// Changing the language in the app must change the strings at once, without a relaunch.
    func test_activatingALanguageChangesTheStringsWhileTheAppRuns() {
        // Other suites read strings built at launch; leave the process in the launch-time language.
        defer { AppLocalization.reset() }

        AppLocalization.activate(.vietnamese)
        XCTAssertEqual(NSLocalizedString("Cancel", comment: ""), "Huỷ")
        XCTAssertEqual(AppLanguage.current, .vietnamese)

        AppLocalization.activate(.japanese)
        XCTAssertEqual(NSLocalizedString("Cancel", comment: ""), "キャンセル")
        XCTAssertEqual(AppLanguage.current, .japanese)

        AppLocalization.activate(.english)
        XCTAssertEqual(NSLocalizedString("Cancel", comment: ""), "Cancel")
        XCTAssertEqual(AppLanguage.current, .english)
    }

    /// iOS reads `AppleLanguages` when the app launches, so the in-app choice has to be written there.
    func test_savedLanguageIsWrittenToAppleLanguagesForTheNextLaunch() throws {
        let preferences = UserDefaultsPreferences.shared
        let defaults = UserDefaults.standard
        defer { preferences.language = LanguageOption.system.rawValue }

        preferences.language = LanguageOption.vietnamese.rawValue

        XCTAssertEqual(preferences.language, "vi")
        XCTAssertEqual(defaults.stringArray(forKey: "AppleLanguages"), ["vi"])

        preferences.language = LanguageOption.system.rawValue

        // Read the app's own domain: the global list still answers `object(forKey:)` once the override is gone.
        let appDomain = try XCTUnwrap(Bundle.main.bundleIdentifier)
        XCTAssertNil(defaults.persistentDomain(forName: appDomain)?["AppleLanguages"], "Following the system must not keep a stale language")
    }

    /// iOS terminates an app that reads the microphone (voice search, shadowing) or motion (Loto drum) without a purpose string,
    /// and App Review rejects one that is not shown in the learner's language.
    func test_everyPermissionPromptHasAPurposeInAllThreeLanguages() throws {
        let info = try XCTUnwrap(appBundle.infoDictionary)
        let keys = info.keys.filter { $0.hasSuffix("UsageDescription") }
        XCTAssertTrue(keys.contains("NSMicrophoneUsageDescription"))
        XCTAssertTrue(keys.contains("NSMotionUsageDescription"))
        for language in required {
            let path = try XCTUnwrap(appBundle.path(forResource: "InfoPlist", ofType: "strings", inDirectory: nil, forLocalization: language),
                                     "InfoPlist.strings is missing for \(language)")
            let strings = try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String])
            for key in keys {
                let value = strings[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                XCTAssertFalse(value.isEmpty, "\(language): no purpose string for \(key)")
            }
        }
    }

    func test_locationPermissionNamesTheMapsServiceInEveryLanguage() throws {
        let key = "NSLocationWhenInUseUsageDescription"
        let fallback = try XCTUnwrap(appBundle.infoDictionary?[key] as? String)
        XCTAssertTrue(fallback.contains("Apple Maps"))
        for (language, mapsName) in [("en", "Apple Maps"), ("vi", "Apple Maps"), ("ja", "Appleマップ")] {
            let path = try XCTUnwrap(appBundle.path(forResource: "InfoPlist", ofType: "strings", inDirectory: nil, forLocalization: language))
            let table = try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String])
            let purpose = try XCTUnwrap(table[key])
            XCTAssertTrue(purpose.contains(mapsName), "\(language): the location prompt must identify the service looking up nearby places")
        }
    }

    /// The archive's Privacy Report is built from this file; every collected type needs all four fields.
    func test_privacyManifestDeclaresTrackingCollectedDataAndRequiredReasons() throws {
        let url = try XCTUnwrap(appBundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        XCTAssertEqual(manifest["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((manifest["NSPrivacyTrackingDomains"] as? [String])?.isEmpty, true)
        let collected = try XCTUnwrap(manifest["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        XCTAssertFalse(collected.isEmpty)
        let collectedTypes = Set(collected.compactMap { $0["NSPrivacyCollectedDataType"] as? String })
        XCTAssertTrue(collectedTypes.contains("NSPrivacyCollectedDataTypePhotosorVideos"))
        for entry in collected {
            XCTAssertNotNil(entry["NSPrivacyCollectedDataType"] as? String)
            XCTAssertNotNil(entry["NSPrivacyCollectedDataTypeLinked"] as? Bool)
            XCTAssertEqual(entry["NSPrivacyCollectedDataTypeTracking"] as? Bool, false)
            XCTAssertFalse((entry["NSPrivacyCollectedDataTypePurposes"] as? [String] ?? []).isEmpty)
        }
        let apis = try XCTUnwrap(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let reasons = Dictionary(uniqueKeysWithValues: apis.compactMap { entry in
            (entry["NSPrivacyAccessedAPIType"] as? String).map { ($0, entry["NSPrivacyAccessedAPITypeReasons"] as? [String] ?? []) }
        })
        XCTAssertEqual(reasons["NSPrivacyAccessedAPICategoryUserDefaults"], ["CA92.1"])
        XCTAssertEqual(reasons["NSPrivacyAccessedAPICategoryFileTimestamp"], ["C617.1"])
        XCTAssertEqual(reasons["NSPrivacyAccessedAPICategoryDiskSpace"], ["E174.1"])
        XCTAssertEqual(reasons["NSPrivacyAccessedAPICategorySystemBootTime"], ["35F9.1"])
        XCTAssertTrue(reasons.values.allSatisfy { !$0.isEmpty })
    }

    func test_displayNameAndPermissionPromptsUseKiokotoBrand() throws {
        let info = try XCTUnwrap(appBundle.infoDictionary)
        XCTAssertEqual(info["CFBundleDisplayName"] as? String, "Kiokoto")
        let usageKeys = info.keys.filter { $0.hasSuffix("UsageDescription") }
        for language in required {
            let path = try XCTUnwrap(appBundle.path(forResource: "InfoPlist", ofType: "strings", inDirectory: nil, forLocalization: language))
            let strings = try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String])
            XCTAssertEqual(strings["CFBundleDisplayName"], "Kiokoto", "\(language): display name must be Kiokoto")
            for key in usageKeys {
                let value = strings[key] ?? ""
                XCTAssertFalse(value.localizedCaseInsensitiveContains("Flashcard"), "\(language): \(key) still mentions Flashcard")
            }
            let localizable = try table(language)
            XCTAssertNotNil(localizable["About Kiokoto"], "\(language): missing About Kiokoto")
        }
        XCTAssertTrue(OnboardingWireframe(isTrial: true).viewController.hidesBottomBarWhenPushed)
        XCTAssertTrue(LifeLessonWireframe(cityID: "tokyo", lesson: nil).viewController.hidesBottomBarWhenPushed)
    }
}
