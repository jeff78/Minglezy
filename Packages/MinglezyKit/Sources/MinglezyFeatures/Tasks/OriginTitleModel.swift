import Foundation
import MinglezyCore
import Observation

/// Le titre de la note d'où vient chaque tâche, pour montrer « d'où elle vient » dans les listes (décision D58).
@MainActor
@Observable
final class OriginTitleModel {
    private(set) var titles: [UUID: String] = [:]

    func observe(_ repository: NoteRepository) async {
        do {
            for try await titles in repository.observeOriginTitles() {
                self.titles = titles
            }
        } catch {}
    }

    /// Le titre de la note d'origine, `nil` si la tâche ne vient pas d'une note ou si la note n'existe plus.
    func title(for task: TaskItem) -> String? {
        task.sourceNoteId.flatMap { titles[$0] }
    }
}
