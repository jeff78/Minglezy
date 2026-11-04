/// Les enregistrements automatiques d'un écran : un seul à la fois, et jamais interrompus.
///
/// Fermer un écran annule l'attente de l'enregistrement automatique. Si cette annulation atteignait l'écriture en cours,
/// GRDB l'abandonnerait (une écriture lancée dans une tâche annulée échoue avec `CancellationError`), et la dernière
/// frappe serait perdue. Chaque enregistrement tourne donc dans sa propre tâche, que rien n'annule.
///
/// Ils se suivent dans l'ordre : chacun part de ce que le précédent a écrit. Deux enregistrements simultanés d'une note
/// partiraient de la même version connue, et le second prendrait le premier pour une modification venue d'ailleurs.
@MainActor
final class SaveQueue {
    private var last: Task<Void, Never>?

    /// Lance `operation` après les enregistrements déjà demandés, puis attend qu'elle soit terminée.
    func run(_ operation: @escaping @MainActor () async -> Void) async {
        let previous = last
        let current = Task { @MainActor in
            await previous?.value
            await operation()
        }
        last = current
        await current.value
    }

    /// Attend la fin des enregistrements déjà demandés.
    func drain() async {
        await last?.value
    }
}
