import Foundation

/// SwiftPM (`Bundle.module`) と XcodeGen iOS アプリ (`Bundle.main`) の両方で
/// `Resources/*.json` を安全に解決するヘルパー。
public enum EngineResourceLocator {
    private final class BundleToken {}

    public static func url(forResource name: String, withExtension ext: String) -> URL? {
        #if SWIFT_PACKAGE
        if let url = Bundle.module.url(forResource: name, withExtension: ext) {
            return url
        }
        if let url = Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Resources") {
            return url
        }
        #endif

        let candidates: [Bundle] = [Bundle.main, Bundle(for: BundleToken.self)]
        for bundle in candidates {
            if let url = bundle.url(forResource: name, withExtension: ext) {
                return url
            }
            if let url = bundle.url(forResource: name, withExtension: ext, subdirectory: "Resources") {
                return url
            }
        }
        return nil
    }
}
