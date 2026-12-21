import Foundation

package enum AxolotlResources {
    private final class BundleFinder {}

    package static let kit = bundle(for: "AxolotlKit")
    package static let app = bundle(for: "AxolotlApp")
    package static let modules = bundle(for: "AxolotlModules")

    // SwiftPM places bundles beside the executable. build_app.sh embeds them
    // in Contents/Resources. Bundle.module can trap before callers can recover.
    package static func bundle(for target: String, main: Bundle = .main) -> Bundle? {
        let name = "Axolotl_\(target).bundle"
        var roots = [main.resourceURL, main.bundleURL, main.executableURL?.deletingLastPathComponent()]
        // XCTest can host the package in a test bundle beside SwiftPM's products.
        let host = Bundle(for: BundleFinder.self)
        if main === Bundle.main, host.bundleURL.pathExtension == "xctest" {
            roots += [host.resourceURL, host.bundleURL.deletingLastPathComponent()]
        }
        for root in roots {
            if let root, let bundle = Bundle(url: root.appendingPathComponent(name)) {
                return bundle
            }
        }
        return nil
    }
}
