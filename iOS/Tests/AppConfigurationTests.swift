import XCTest
@testable import YunxinDrift

final class AppConfigurationTests: XCTestCase {
    func testEnglishAndChineseResourcesIncludePlayableAndSupportText() throws {
        let app = Bundle(for: AppDelegate.self)
        for (language, start, name) in [("en", "Start race", "Yunxin Drift"), ("zh-Hans", "开始比赛", "云鑫漂移")] {
            let path = try XCTUnwrap(app.path(forResource: language, ofType: "lproj"))
            let localized = try XCTUnwrap(Bundle(path: path))
            XCTAssertEqual(localized.localizedString(forKey: "Start race", value: nil, table: nil), start)
            XCTAssertEqual(localized.localizedString(forKey: "CFBundleDisplayName", value: nil, table: "InfoPlist"), name)
            XCTAssertTrue(localized.localizedString(forKey: "support.body", value: nil, table: nil).contains("yunxinzc@gmail.com"))
            XCTAssertTrue(localized.localizedString(forKey: "privacy.body", value: nil, table: nil).contains("yunxinzc@gmail.com"))
        }
        XCTAssertEqual(app.developmentLocalization, "en")
    }

    func testReleaseMetadataAndPrivacyManifestAreBundled() throws {
        let bundle = Bundle(for: AppDelegate.self)
        XCTAssertEqual(bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String, "1.2.0")
        XCTAssertEqual(bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String, "18")
        XCTAssertEqual(bundle.object(forInfoDictionaryKey: "ITSAppUsesNonExemptEncryption") as? Bool, false)
        let url = try XCTUnwrap(bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        XCTAssertEqual(manifest["NSPrivacyTracking"] as? Bool, false)
        let entries = try XCTUnwrap(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        XCTAssertTrue(entries.contains { $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults" && $0["NSPrivacyAccessedAPITypeReasons"] as? [String] == ["CA92.1"] })
        XCTAssertTrue(entries.contains { $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategorySystemBootTime" && $0["NSPrivacyAccessedAPITypeReasons"] as? [String] == ["35F9.1"] })
    }

    func testAppBundleUsesNativeDisplayName() {
        XCTAssertEqual(
            Bundle(for: AppDelegate.self).object(forInfoDictionaryKey: "CFBundleDisplayName") as? String,
            Bundle(for: AppDelegate.self).preferredLocalizations.first == "zh-Hans" ? "云鑫漂移" : "Yunxin Drift"
        )
    }

    func testAppBundleDeclaresSceneDelegateConfiguration() {
        let manifest = Bundle(for: AppDelegate.self)
            .object(forInfoDictionaryKey: "UIApplicationSceneManifest") as? [String: Any]
        let configurations = manifest?["UISceneConfigurations"] as? [String: Any]
        let applicationConfigurations = configurations?["UIWindowSceneSessionRoleApplication"] as? [[String: Any]]

        XCTAssertEqual(applicationConfigurations?.count, 1)
        XCTAssertEqual(
            applicationConfigurations?.first?["UISceneDelegateClassName"] as? String,
            "YunxinDrift.SceneDelegate"
        )
    }

    func testAppBundleDeclaresCompiledAppIcon() throws {
        let bundle = Bundle(for: AppDelegate.self)
        let data = try Data(contentsOf: XCTUnwrap(bundle.url(forResource: "Info", withExtension: "plist")))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let icons = plist["CFBundleIcons"] as? [String: Any]
        let primaryIcon = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        let iPadIcons = plist["CFBundleIcons~ipad"] as? [String: Any]
        let iPadPrimary = iPadIcons?["CFBundlePrimaryIcon"] as? [String: Any]

        XCTAssertEqual(primaryIcon?["CFBundleIconName"] as? String, "AppIcon")
        XCTAssertTrue((primaryIcon?["CFBundleIconFiles"] as? [String])?.contains("AppIcon60x60") == true)
        XCTAssertEqual(iPadPrimary?["CFBundleIconName"] as? String, "AppIcon")
        XCTAssertNotNil(bundle.url(forResource: "Assets", withExtension: "car"))
    }

    func testSimplifiedChineseCheckpointShareFormatDoesNotCrash() throws {
        let app = Bundle(for: AppDelegate.self)
        let zhPath = try XCTUnwrap(app.path(forResource: "zh-Hans", ofType: "lproj"))
        let zhBundle = try XCTUnwrap(Bundle(path: zhPath))
        let key = "I cleared %ld / %ld gates in %@ with %ld precision lines. Yunxin Drift!"
        let format = zhBundle.localizedString(forKey: key, value: nil, table: nil)
        let formatted = String(format: format, 4, 6, "落日海岸", 2)
        XCTAssertTrue(formatted.contains("落日海岸"))
        XCTAssertTrue(formatted.contains("4 / 6"))
        XCTAssertTrue(formatted.contains("2"))
    }
}
