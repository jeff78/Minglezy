import CoreLocation
import MapKit
import MinglezyCore
import MinglezyUI
import SwiftUI

/// Choisit un lieu à ajouter à une note : une recherche dans Plans, ou la position de l'iPhone (décision D84).
/// La recherche est envoyée à Plans d'Apple seulement quand l'utilisateur tape. La position n'est demandée qu'à « Ma position ».
struct PlacePickerSheet: View {
    let onPick: (NoteBlock) -> Void

    @State private var query = ""
    @State private var results: [PlaceResult] = []
    @State private var isLocating = false
    @State private var locationFailed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        Task { await useCurrentLocation() }
                    } label: {
                        HStack {
                            Label {
                                Text("Ma position", bundle: .module)
                            } icon: {
                                Image(systemName: "location.fill")
                            }
                            if isLocating {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isLocating)
                    .accessibilityIdentifier("place.current")
                } footer: {
                    if locationFailed {
                        Text("Minglezy n'a pas pu trouver où tu es. Vérifie l'autorisation dans les réglages de l'iPhone.", bundle: .module)
                    }
                }

                if !results.isEmpty {
                    Section {
                        ForEach(results) { result in
                            Button {
                                pick(latitude: result.latitude, longitude: result.longitude, name: result.display)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.name).foregroundStyle(.primary)
                                    if !result.address.isEmpty {
                                        Text(result.address).font(.footnote).foregroundStyle(.readableSecondary)
                                    }
                                }
                            }
                        }
                    }
                } else if query.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 {
                    Section {
                        Text("Aucun lieu trouvé.", bundle: .module).foregroundStyle(.readableSecondary)
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Chercher un lieu", bundle: .module))
            .task(id: query) { await search() }
            .navigationTitle(Text("Ajouter un lieu", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Annuler", bundle: .module)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func pick(latitude: Double, longitude: Double, name: String) {
        onPick(NoteBlock(kind: .place, text: name, latitude: latitude, longitude: longitude))
        dismiss()
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else {
            results = []
            return
        }
        // On attend la fin de la frappe : une nouvelle lettre annule cette recherche avant qu'elle parte.
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        let found = await PlaceLookup.search(text)
        guard !Task.isCancelled else { return }
        results = found
    }

    private func useCurrentLocation() async {
        isLocating = true
        locationFailed = false
        defer { isLocating = false }
        guard let location = await PlaceLookup.currentLocation() else {
            locationFailed = true
            return
        }
        let name = await PlaceLookup.name(at: location) ?? String(localized: "Ma position", bundle: .module)
        pick(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude, name: name)
    }
}

/// Un lieu trouvé par la recherche.
struct PlaceResult: Identifiable, Sendable, Equatable {
    let id = UUID()
    let name: String
    let address: String
    let latitude: Double
    let longitude: Double

    /// Le nom enregistré dans la note : le nom du lieu, puis son adresse quand elle n'en fait pas déjà partie.
    var display: String {
        address.isEmpty || address.localizedCaseInsensitiveContains(name) ? (name.isEmpty ? address : name) : "\(name), \(address)"
    }
}

/// Les recherches de lieux et de position, hors de l'écran.
enum PlaceLookup {
    @concurrent
    static func search(_ text: String) async -> [PlaceResult] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.resultTypes = [.address, .pointOfInterest]
        guard let response = try? await MKLocalSearch(request: request).start() else { return [] }
        return response.mapItems.prefix(15).map { item in
            PlaceResult(
                name: item.name ?? "",
                address: item.address?.shortAddress ?? "",
                latitude: item.location.coordinate.latitude,
                longitude: item.location.coordinate.longitude
            )
        }
    }

    /// La position de l'iPhone, `nil` si elle est refusée, introuvable ou trop longue à venir (10 secondes).
    @concurrent
    static func currentLocation() async -> CLLocation? {
        await withTaskGroup(of: CLLocation?.self) { group in
            group.addTask { await locate() }
            group.addTask {
                try? await Task.sleep(for: .seconds(10))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    private static func locate() async -> CLLocation? {
        // La session garde la demande d'autorisation ouverte tant que l'on attend la position.
        let session = CLServiceSession(authorization: .whenInUse)
        defer { withExtendedLifetime(session) {} }
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                if let location = update.location { return location }
                if update.authorizationDenied || update.authorizationDeniedGlobally { return nil }
            }
        } catch {}
        return nil
    }

    /// Un nom lisible pour une position : l'adresse, ou le lieu le plus proche.
    @concurrent
    static func name(at location: CLLocation) async -> String? {
        guard let request = MKReverseGeocodingRequest(location: location),
            let item = try? await request.mapItems.first
        else { return nil }
        let address = item.address?.shortAddress ?? ""
        let name = item.name ?? ""
        let result = address.isEmpty || address.localizedCaseInsensitiveContains(name) ? (name.isEmpty ? address : name) : "\(name), \(address)"
        return result.isEmpty ? nil : result
    }
}
