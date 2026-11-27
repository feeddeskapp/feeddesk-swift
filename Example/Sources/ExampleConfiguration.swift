import Foundation

enum ExampleConfiguration {
    static let defaultAPI = "http://localhost:17430"

    static var key: String {
        value(for: "FEEDDESK_KEY") ?? "pk_test_example"
    }

    static var apiURL: URL {
        URL(string: value(for: "FEEDDESK_API") ?? defaultAPI) ?? URL(string: defaultAPI)!
    }

    private static func value(for name: String) -> String? {
        if let environment = ProcessInfo.processInfo.environment[name], !environment.isEmpty {
            return environment
        }
        if let plist = Bundle.main.object(forInfoDictionaryKey: name) as? String, !plist.isEmpty, !plist.hasPrefix("$(") {
            return plist
        }
        return nil
    }
}
