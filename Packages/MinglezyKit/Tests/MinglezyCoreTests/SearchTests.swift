import Foundation
import GRDB
import Testing

@testable import MinglezyCore

private let now = Date(timeIntervalSince1970: 1_790_000_000)

private func note(_ title: String, _ text: String = "") -> Note {
    Note(title: title, blocks: text.isEmpty ? "[]" : #"[{"kind":"paragraph","text":"x"}]"#, plainText: text, now: now)
}

/// Les titres des résultats, sans les marques de mise en valeur.
private func titles(_ results: [SearchResult]) -> [String] {
    results.map { $0.title.replacingOccurrences(of: SearchMarkup.start, with: "").replacingOccurrences(of: SearchMarkup.end, with: "") }
}

@Suite("Requête de recherche")
struct SearchPatternTests {
    @Test("Chaque mot devient un début de mot entre guillemets")
    func quotesEveryWordAsPrefix() {
        #expect(SearchRepository.matchPattern(for: "école primaire") == #""école"* "primaire"*"#)
    }

    @Test("Les mots d'une lettre sont ignorés, sauf s'ils sont seuls")
    func dropsSingleLetters() {
        #expect(SearchRepository.matchPattern(for: "l'école") == #""école"*"#)
        #expect(SearchRepository.matchPattern(for: "a") == #""a"*"#)
    }

    @Test("Les opérateurs de FTS5 sont écrits entre guillemets, jamais interprétés")
    func neutralizesOperators() {
        #expect(SearchRepository.matchPattern(for: "pain AND lait OR NOT") == #""pain"* "AND"* "lait"* "OR"* "NOT"*"#)
        #expect(SearchRepository.matchPattern(for: "title:pain -lait \"x") == #""title"* "pain"* "lait"*"#)
    }

    @Test("Sans mot, il n'y a pas de requête")
    func emptyQuery() {
        #expect(SearchRepository.matchPattern(for: "") == nil)
        #expect(SearchRepository.matchPattern(for: "  * \" - ") == nil)
    }
}

@Suite("Recherche plein texte")
struct SearchRepositoryTests {
    @Test("« ecole » trouve « école », et l'inverse, sans tenir compte de la casse")
    func ignoresAccentsAndCase() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("Réunion à l'École", "Parler du budget"))

        for query in ["ecole", "école", "ÉCOLE", "ECOLE", "reunion"] {
            let results = try await services.search.search(query)
            #expect(results.count == 1, "La requête \(query) doit trouver la note")
        }
    }

    @Test("Un début de mot suffit, et tous les mots sont exigés, dans n'importe quel ordre")
    func prefixAndAllWords() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("Liste de courses", "Acheter du pain et du lait"))
        try await services.notes.save(note("Idées", "Pain d'épices pour Noël"))

        #expect(try await services.search.search("cour").count == 1)
        #expect(try await services.search.search("lait pain").count == 1)
        #expect(try await services.search.search("pain").count == 2)
        #expect(try await services.search.search("pain voiture").isEmpty)
    }

    @Test("Le titre compte davantage que le texte")
    func titleRanksFirst() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("Divers", "Penser au dentiste cette semaine"))
        try await services.notes.save(note("Dentiste", "Rendez-vous à prendre"))

        let results = try await services.search.search("dentiste")
        #expect(titles(results) == ["Dentiste", "Divers"])
    }

    @Test("Le titre et l'extrait mettent les mots trouvés en valeur")
    func marksMatchedWords() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("Budget", "Le budget de l'école pour la rentrée"))

        let result = try #require(try await services.search.search("ecole").first)
        #expect(result.snippet.contains("\(SearchMarkup.start)école\(SearchMarkup.end)"))
        let byTitle = try #require(try await services.search.search("budg").first)
        #expect(byTitle.title == "\(SearchMarkup.start)Budget\(SearchMarkup.end)")
    }

    @Test("Les tâches sont cherchées par titre et par détails, terminées comprises")
    func findsTasks() async throws {
        let services = try AppServices.inMemory()
        let open = TaskItem(title: "Appeler le dentiste", details: "Demander un créneau le matin", now: now)
        let done = TaskItem(title: "Payer la facture", now: now)
        try await services.tasks.save(open)
        try await services.tasks.save(done)
        try await services.tasks.setDone(true, id: done.id, now: now)

        #expect(try await services.search.search("creneau").map(\.id) == [open.id])
        #expect(try await services.search.search("facture").map(\.id) == [done.id])
        guard case .task(let found) = try #require(try await services.search.search("facture").first).item else {
            Issue.record("Un résultat de tâche était attendu")
            return
        }
        #expect(found.status == .done)
    }

    @Test("Une note modifiée n'est plus trouvée par son ancien texte")
    func reindexesOnUpdate() async throws {
        let services = try AppServices.inMemory()
        var item = note("Projet", "Le brouillon initial")
        try await services.notes.save(item)

        item.plainText = "La version finale"
        item.updatedAt = now
        try await services.notes.save(item)

        #expect(try await services.search.search("brouillon").isEmpty)
        #expect(try await services.search.search("finale").count == 1)
    }

    @Test("Une note à la corbeille disparaît de la recherche, et revient quand on la restaure")
    func trashAndRestore() async throws {
        let services = try AppServices.inMemory()
        let item = note("Secret", "Code du coffre")
        try await services.notes.save(item)
        #expect(try await services.search.search("coffre").count == 1)

        try await services.notes.trash(id: item.id, now: now)
        #expect(try await services.search.search("coffre").isEmpty)

        try await services.trash.restoreNote(id: item.id, now: now)
        #expect(try await services.search.search("coffre").count == 1)
    }

    @Test("Une tâche supprimée disparaît de la recherche")
    func trashedTask() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Arroser les plantes", now: now)
        try await services.tasks.save(task)
        try await services.tasks.trash(id: task.id, now: now)

        #expect(try await services.search.search("plantes").isEmpty)
    }

    @Test("Une note vide n'est pas indexée, et le devient dès qu'on y écrit")
    func blankNotes() async throws {
        let services = try AppServices.inMemory()
        var item = Note(now: now)
        try await services.notes.save(item)
        #expect(try await services.search.search("anything").isEmpty)

        item.title = "Enfin du texte"
        try await services.notes.save(item)
        #expect(try await services.search.search("texte").count == 1)
    }

    @Test("La purge de la corbeille retire aussi les éléments de l'index")
    func purgeCleansTheIndex() async throws {
        let services = try AppServices.inMemory()
        let item = note("Vieille note", "Contenu périmé")
        try await services.notes.save(item)
        try await services.notes.trash(id: item.id, now: now.addingTimeInterval(-40 * 86_400))

        try await services.trash.purgeExpired(now: now)

        let counts = try await services.database.reader.read { db in
            (
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM searchIndex") ?? -1,
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM searchEntry") ?? -1
            )
        }
        #expect(counts.0 == 0)
        #expect(counts.1 == 0)
    }

    @Test("Déplacer ou mettre en favori ne change pas les résultats")
    func unrelatedUpdatesKeepTheIndex() async throws {
        let services = try AppServices.inMemory()
        let space = Space(name: "Dossier", now: now)
        let item = note("Voyage", "Billets de train")
        try await services.spaces.save(space)
        try await services.notes.save(item)

        try await services.notes.move(id: item.id, to: space.id, now: now)
        try await services.notes.setFavorite(true, id: item.id, now: now)

        #expect(try await services.search.search("billets").map(\.id) == [item.id])
    }

    @Test("Des requêtes bizarres ne font pas d'erreur")
    func weirdQueriesDoNotThrow() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("Test", "contenu"))
        for query in ["\"", "*", "NEAR(", "a OR", "-x", "title:foo", "(((", "AND", "'", "💥", "   "] {
            _ = try await services.search.search(query)
        }
    }

    @Test("Les éléments déjà en base avant la recherche sont indexés par la migration")
    func migrationBackfillsExistingData() async throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        try AppDatabase.migrator.migrate(queue, upTo: "v2-priorite-aucune")
        let item = note("Ancienne note", "Écrite avant la recherche")
        let task = TaskItem(title: "Ancienne tâche", now: now)
        var deleted = note("Supprimée", "Écrite avant la recherche aussi")
        deleted.deletedAt = now
        let trashed = deleted
        try await queue.write { db in
            try item.insert(db)
            // La table n'a pas encore la colonne du rythme : on écrit comme l'ancienne version, pas avec le modèle actuel.
            try db.execute(
                sql: """
                    INSERT INTO task (id, createdAt, updatedAt, title, details, priority, status, isFavorite)
                    VALUES (?, '2026-01-01 00:00:00.000', '2026-01-01 00:00:00.000', ?, '', 0, 'todo', 0)
                    """,
                arguments: [task.id, task.title]
            )
            try trashed.insert(db)
        }

        let database = try AppDatabase(queue)
        let search = SearchRepository(database: database)

        #expect(try await search.search("avant").map(\.id) == [item.id])
        #expect(try await search.search("ancienne").count == 2)
    }

    @Test("10 000 éléments : une recherche prend bien moins de 200 ms")
    func staysFastWithTenThousandItems() async throws {
        let services = try AppServices.inMemory()
        let words = ["budget", "école", "voyage", "dentiste", "projet", "courses", "facture", "idée", "réunion", "pain"]
        try await services.database.writer.write { db in
            for index in 0..<8_000 {
                let text = (0..<40).map { words[(index * 7 + $0 * 3) % words.count] + String($0 % 13) }.joined(separator: " ")
                try note("Note \(index) \(words[index % words.count])", text).insert(db)
            }
            for index in 0..<2_000 {
                try TaskItem(title: "Tâche \(index) \(words[index % words.count])", details: "détail \(index)", now: now).insert(db)
            }
        }

        // Les suites tournent en parallèle sur la même machine : on garde le meilleur de trois essais
        // par requête, pour mesurer la recherche et non la charge du moment.
        let clock = ContinuousClock()
        var worst = Duration.zero
        for query in ["ecole", "budget voyage", "dent", "facture12", "zzzzz"] {
            var best = Duration.seconds(60)
            for _ in 0..<3 {
                let elapsed = try await clock.measure { _ = try await services.search.search(query) }
                best = min(best, elapsed)
            }
            worst = max(worst, best)
        }
        #expect(worst < .milliseconds(200), "Recherche la plus lente : \(worst)")
    }
}

@Suite("Recherche par étiquettes")
struct SearchTagTests {
    @Test("Un mot avec un dièse est une étiquette, les autres sont des mots")
    func parsesTags() {
        let query = SearchQuery("#Voyage budget #IDÉE_2 # 2027 #12")
        #expect(query.tags == ["voyage", "idee_2"])
        #expect(query.words == "budget # 2027 #12")
    }

    @Test("#voyage ne trouve que les notes qui portent l'étiquette, pas celles qui citent le mot")
    func findsOnlyTaggedNotes() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("Été", "Préparer #voyage en Grèce"))
        try await services.notes.save(note("Agenda", "Réserver le voyage demain"))
        try await services.notes.save(note("Autre", "Rien à voir #cuisine"))

        let results = try await services.search.search("#voyage")
        #expect(titles(results) == ["Été"])
        #expect(results.first?.snippet == SearchMarkup.start + "#voyage" + SearchMarkup.end)
    }

    @Test("L'étiquette est un début, sans tenir compte des accents ni de la casse")
    func prefixAndAccents() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("Pense-bête", "Une #Idée_2027 à creuser"))

        for query in ["#idee", "#IDÉE_20", "#i"] {
            #expect(try await services.search.search(query).count == 1, "La requête \(query) doit trouver la note")
        }
        #expect(try await services.search.search("#idées").isEmpty)
    }

    @Test("Plusieurs étiquettes sont toutes exigées, et un mot restreint encore")
    func combinesTagsAndWords() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("A", "#voyage #budget Grèce"))
        try await services.notes.save(note("B", "#voyage Italie"))
        try await services.notes.save(note("C", "#budget Grèce"))

        #expect(titles(try await services.search.search("#voyage #budget")) == ["A"])
        #expect(Set(titles(try await services.search.search("#voyage"))) == ["A", "B"])
        #expect(titles(try await services.search.search("#voyage grèce")) == ["A"])
        #expect(try await services.search.search("#voyage japon").isEmpty)
    }

    @Test("Les tâches et les notes à la corbeille ne sortent pas d'une recherche d'étiquette")
    func ignoresTasksAndTrashedNotes() async throws {
        let services = try AppServices.inMemory()
        try await services.tasks.save(TaskItem(title: "Appeler pour le #voyage", now: now))
        let trashed = note("Vieille note", "#voyage")
        try await services.notes.save(trashed)
        try await services.notes.trash(id: trashed.id)

        #expect(try await services.search.search("#voyage").isEmpty)
    }

    @Test("Un dièse sans lettre cherche du texte comme avant")
    func hashWithoutLetterIsText() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("Liste", "Le numéro #12 est gagnant"))

        #expect(try await services.search.search("#12").count == 1)
        #expect(try await services.search.search("#").isEmpty)
    }
}

@Suite("Recherche dans toutes les langues (D147)")
struct SearchLanguageTests {
    @Test("Un mot au milieu d'une phrase japonaise ou chinoise est trouvé")
    func findsWordsInsideJapaneseAndChineseSentences() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("旅行", "東京タワーに行きました。"))
        try await services.notes.save(note("会议", "我们明天去北京开会"))

        #expect(try await services.search.search("タワー").count == 1)
        #expect(try await services.search.search("北京").count == 1)
        #expect(try await services.search.search("开会").count == 1)
        #expect(try await services.search.search("東京").count == 1)
    }

    @Test("Le coréen et l'hindi gardent leurs mots entiers")
    func keepsKoreanAndHindiWords() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("학교", "학교에 갑니다"))
        try await services.notes.save(note("भाषा", "मुझे हिंदी पसंद है"))
        try await services.notes.save(note("Autre", "हां दो"))

        #expect(try await services.search.search("학교").count == 1)
        #expect(try await services.search.search("हिंदी").count == 1)
    }

    @Test("Un mot retiré de l'index ne reste pas dans ses segments")
    func removedWordsLeaveNoTrace() async throws {
        let services = try AppServices.inMemory()
        var item = note("Coffre", "code zorglubsecret 4417")
        try await services.notes.save(item)
        item.plainText = "rien à voir"
        item.updatedAt = now.addingTimeInterval(1)
        try await services.notes.save(item)

        #expect(try await services.search.search("zorglubsecret").isEmpty)
        let blobs = try await services.database.writer.read { db in
            try Data.fetchAll(db, sql: "SELECT block FROM searchIndex_data")
        }
        let secret = Data("zorglubsecret".utf8)
        #expect(!blobs.contains { $0.range(of: secret) != nil })
    }
}
