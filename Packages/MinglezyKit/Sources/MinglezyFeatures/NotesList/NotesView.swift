import MinglezyCore
import Observation
import SwiftUI

/// L'onglet Notes : toutes les notes, épinglées en tête, avec le tri, le filtre et les deux affichages (D80).
/// Les tâches ont leur onglet.
public struct NotesView: View {
    private let services: AppServices

    public init(services: AppServices) {
        self.services = services
    }

    public var body: some View {
        NoteCollectionView(services: services, mode: .all)
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { NotesView(services: services) }
    }
}
