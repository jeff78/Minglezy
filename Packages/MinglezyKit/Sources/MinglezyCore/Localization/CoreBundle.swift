import Foundation

private final class CoreBundleFinder {}

extension Bundle {
    /// Les ressources de MinglezyCore : ses textes traduits (décision D140).
    ///
    /// Core est un framework dynamique. L'accès `Bundle.module` que génère SwiftPM cherche ses ressources dans l'app
    /// ou dans le framework, et s'arrête net (`fatalError`) dans les tests de package, où elles sont à côté du bundle de test.
    /// Celui-ci cherche aussi à côté du framework et dans les bundles chargés, et retombe sur l'app : les textes restent
    /// alors ceux des clés, en français, plutôt que de faire tomber l'app.
    static let minglezyCore: Bundle = {
        let name = "MinglezyKit_MinglezyCore.bundle"
        let framework = Bundle(for: CoreBundleFinder.self)
        let places = [Bundle.main.resourceURL, framework.resourceURL, framework.bundleURL.deletingLastPathComponent()]
            + Bundle.allBundles.map(\.resourceURL)
        for place in places.compactMap({ $0 }) {
            if let bundle = Bundle(url: place.appending(path: name)) { return bundle }
        }
        let parent = framework.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        return Bundle(url: parent.appending(path: name)) ?? .main
    }()
}
