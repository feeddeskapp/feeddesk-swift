import Foundation

package protocol StringTableSource: Sendable {
    func availableCodes() -> Set<String>
    func table(for code: String) -> [String: String]?
}

package struct InMemoryStringTableSource: StringTableSource {
    private let tables: [String: [String: String]]

    package init(_ tables: [String: [String: String]]) {
        self.tables = tables
    }

    package func availableCodes() -> Set<String> {
        Set(tables.keys)
    }

    package func table(for code: String) -> [String: String]? {
        tables[code]
    }
}

package struct BundleStringTableSource: StringTableSource, @unchecked Sendable {
    private let bundle: Bundle
    private let subdirectory: String

    package init(bundle: Bundle, subdirectory: String = "i18n") {
        self.bundle = bundle
        self.subdirectory = subdirectory
    }

    package func availableCodes() -> Set<String> {
        let urls = bundle.urls(forResourcesWithExtension: "json", subdirectory: subdirectory) ?? []
        return Set(urls.map { $0.deletingPathExtension().lastPathComponent })
    }

    package func table(for code: String) -> [String: String]? {
        guard
            let url = bundle.url(forResource: code, withExtension: "json", subdirectory: subdirectory),
            let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode([String: String].self, from: data)
    }
}
