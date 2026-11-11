import AppIntents
import MinglezyCore

/// Siri, Raccourcis, Spotlight et le bouton Action : créer une note ou ajouter du texte à une note, sans ouvrir l'app (décision D119).
///
/// Les intentions tournent dans le processus de l'app, qui crée ses services au lancement (`MinglezyApp`). Elles ne lisent jamais une
/// note verrouillée, ne l'écrivent jamais, et n'écrivent pas dans ce qui est partagé en lecture seule.
enum IntentServices {
    /// Les services de l'app, posés au lancement. Une intention lancée avant la fin du démarrage les attend un instant.
    nonisolated(unsafe) static var current: AppServices?

    static func ready() async throws -> AppServices {
        for _ in 0..<50 {
            if let current { return current }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw QuickNoteIntentError.appUnavailable
    }
}

/// Ce que Siri dit quand l'intention échoue : une phrase simple, au tutoiement (décision D6).
enum QuickNoteIntentError: Error, CustomLocalizedStringResourceConvertible {
    case appUnavailable
    case empty
    case notFound
    case locked
    case readOnly
    case failed

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .appUnavailable: "Minglezy n'est pas prête. Essaie encore dans un instant."
        case .empty: "Il n'y a rien à écrire."
        case .notFound: "Je ne trouve plus cette note."
        case .locked: "Cette note est verrouillée. Ouvre Minglezy pour l'écrire."
        case .readOnly: "Tu peux lire cet endroit, pas y écrire."
        case .failed: "La note n'a pas pu être enregistrée."
        }
    }

    /// Traduit une erreur du cœur de l'app.
    static func from(_ error: any Error) -> QuickNoteIntentError {
        if let error = error as? QuickNoteIntentError { return error }
        if let error = error as? QuickNoteError {
            switch error {
            case .emptyText: return .empty
            case .notFound: return .notFound
            case .locked: return .locked
            }
        }
        if error is ReadOnlyError { return .readOnly }
        return .failed
    }
}

// MARK: - Entités

/// Un dossier où créer la note.
struct FolderEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Dossier"
    static let defaultQuery = FolderQuery()

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct FolderQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [FolderEntity] {
        try await IntentServices.ready().spaces.quickFolders(ids: identifiers).map { FolderEntity(id: $0.id, name: $0.name) }
    }

    func entities(matching string: String) async throws -> [FolderEntity] {
        try await IntentServices.ready().spaces.quickFolders(matching: string).map { FolderEntity(id: $0.id, name: $0.name) }
    }

    func suggestedEntities() async throws -> [FolderEntity] {
        try await entities(matching: "")
    }
}

/// Une note où ajouter du texte.
struct NoteEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Note"
    static let defaultQuery = NoteQuery()

    let id: UUID
    let title: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

struct NoteQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [NoteEntity] {
        let services = try await IntentServices.ready()
        // Seules les notes qu'on peut écrire : une note verrouillée ou en lecture seule n'est jamais rendue à Siri.
        // Par identifiant, sans limite : un raccourci enregistré retrouve sa note même si 50 autres ont été modifiées depuis (D147).
        var entities: [NoteEntity] = []
        for id in identifiers {
            guard let note = try await services.notes.note(id: id), note.deletedAt == nil, !note.isLocked,
                services.shares.infoNow(forNote: id)?.canEdit != false, let title = note.suggestedTitle
            else { continue }
            entities.append(NoteEntity(id: note.id, title: title))
        }
        return entities
    }

    func entities(matching string: String) async throws -> [NoteEntity] {
        try await IntentServices.ready().notes.quickNoteTargets(matching: string).map { NoteEntity(id: $0.id, title: $0.title) }
    }

    func suggestedEntities() async throws -> [NoteEntity] {
        try await entities(matching: "")
    }
}

// MARK: - Intentions

struct CreateNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Créer une note"
    static let description = IntentDescription("Crée une note dans Minglezy avec le texte que tu donnes.")
    /// Les titres des notes et l'écriture dans une note demandent un iPhone déverrouillé (D147).
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Texte", requestValueDialog: "Que veux-tu écrire dans la note ?")
    var text: String

    @Parameter(title: "Titre")
    var noteTitle: String?

    @Parameter(title: "Dossier")
    var folder: FolderEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Créer une note \(\.$text)") {
            \.$noteTitle
            \.$folder
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let services = try await IntentServices.ready()
        do {
            let note = try await services.notes.createQuickNote(title: noteTitle ?? "", text: text, spaceId: folder?.id)
            let name = note.suggestedTitle ?? ""
            return .result(dialog: name.isEmpty ? "C'est fait, la note est créée." : "C'est fait, la note « \(name) » est créée.")
        } catch {
            throw QuickNoteIntentError.from(error)
        }
    }
}

struct AppendToNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Ajouter à une note"
    static let description = IntentDescription("Ajoute du texte à la fin d'une note de Minglezy.")
    /// Les titres des notes et l'écriture dans une note demandent un iPhone déverrouillé (D147).
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Note", requestValueDialog: "Dans quelle note ?")
    var note: NoteEntity

    @Parameter(title: "Texte", requestValueDialog: "Que veux-tu ajouter ?")
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Ajouter \(\.$text) à \(\.$note)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let services = try await IntentServices.ready()
        do {
            try await services.notes.appendQuickText(text, toNote: note.id)
            return .result(dialog: "C'est fait, j'ai ajouté le texte à « \(note.title) ».")
        } catch {
            throw QuickNoteIntentError.from(error)
        }
    }
}

/// Les phrases que Siri comprend, toutes avec le nom de l'app.
struct MinglezyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CreateNoteIntent(),
            phrases: [
                "Crée une note dans \(.applicationName)",
                "Nouvelle note dans \(.applicationName)",
                "Écris une note dans \(.applicationName)",
            ],
            shortTitle: "Nouvelle note",
            systemImageName: "square.and.pencil"
        )
        AppShortcut(
            intent: AppendToNoteIntent(),
            phrases: [
                "Ajoute à une note dans \(.applicationName)",
                "Complète une note dans \(.applicationName)",
            ],
            shortTitle: "Ajouter à une note",
            systemImageName: "text.append"
        )
    }
}
