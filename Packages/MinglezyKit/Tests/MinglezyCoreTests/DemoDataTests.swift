import Foundation
import GRDB
import Testing

@testable import MinglezyCore

@Suite("Données d'exemple")
struct DemoDataTests {
    @Test("Les données d'exemple s'installent en entier")
    func installsEverything() async throws {
        let services = try AppServices.inMemory()
        try await DemoData.install(into: services)
        let counts = try await services.database.reader.read { db in
            (try Space.fetchCount(db), try Note.fetchCount(db), try TaskItem.fetchCount(db))
        }
        #expect(counts.0 == 4)
        #expect(counts.1 == 5)
        #expect(counts.2 == 7)
    }
}
