import Charts
import MinglezyCore
import SwiftUI

/// La courbe d'une fonction avec ses axes (décision D119).
struct GraphChartView: View {
    let plot: GraphPlot

    var body: some View {
        Chart {
            if plot.xRange.contains(0) {
                RuleMark(x: .value("x", 0)).foregroundStyle(.gray.opacity(0.5))
            }
            if plot.yRange.contains(0) {
                RuleMark(y: .value("y", 0)).foregroundStyle(.gray.opacity(0.5))
            }
            ForEach(Array(plot.segments.enumerated()), id: \.offset) { index, segment in
                ForEach(Array(segment.enumerated()), id: \.offset) { _, point in
                    LineMark(x: .value("x", point.position), y: .value("y", point.value), series: .value("morceau", index))
                        .foregroundStyle(Color.blue)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .chartXScale(domain: plot.xRange)
        .chartYScale(domain: plot.yRange)
        .chartPlotStyle { $0.clipped() }
        .accessibilityHidden(true)
    }
}

/// Dessine un graphique en image, pour la carte de la note et pour le PDF.
enum GraphRenderer {
    /// `nil` quand le texte n'est pas une fonction qu'on sait tracer. Toujours sur fond blanc, comme le papier d'un dessin.
    @MainActor
    static func image(for text: String, size: CGSize = CGSize(width: 360, height: 216)) -> UIImage? {
        guard let plot = GraphFunction(text: text)?.plot() else { return nil }
        let content = GraphChartView(plot: plot)
            .padding(8)
            .frame(width: size.width, height: size.height)
            .background(Color.white)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        return renderer.uiImage
    }
}

/// Le graphique qu'on écrit ou qu'on reprend : un identifiant de bloc pour le reprendre, `nil` pour un nouveau.
struct GraphSession: Identifiable, Equatable {
    let id = UUID()
    var blockId: UUID?
    var text: String
}

/// Saisir ou changer la fonction d'un graphique, avec un aperçu en direct.
struct GraphEditorSheet: View {
    let session: GraphSession
    let onDone: (String) -> Void
    @State private var text: String
    @Environment(\.dismiss) private var dismiss

    init(session: GraphSession, onDone: @escaping (String) -> Void) {
        self.session = session
        self.onDone = onDone
        _text = State(initialValue: session.text)
    }

    private var plot: GraphPlot? { GraphFunction(text: text)?.plot() }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $text, prompt: Text("y = 2x + 1")) { EmptyView() }
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .accessibilityIdentifier("graph.function")
                } footer: {
                    Text("Écris une fonction d'une seule variable, par exemple y = 2x + 1, f(x) = x² ou √x.", bundle: .module)
                }
                Section {
                    if let plot {
                        GraphChartView(plot: plot)
                            .frame(height: 220)
                            .accessibilityIdentifier("graph.preview")
                    } else {
                        Text(text.trimmingCharacters(in: .whitespaces).isEmpty ? "" : "Je ne sais pas tracer ça.")
                            .foregroundStyle(.readableSecondary)
                            .frame(maxWidth: .infinity, minHeight: 60)
                            .accessibilityIdentifier("graph.invalid")
                    }
                }
            }
            .navigationTitle(Text("Graphique", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) {
                        dismiss()
                    }
                    .accessibilityIdentifier("graph.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    // « Ajouter » pour un graphique neuf, la coche du système pour une modification (D133).
                    Button(role: .confirm) {
                        onDone(text.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    } label: {
                        if session.blockId == nil {
                            Text("Ajouter", bundle: .module)
                        } else {
                            Image(systemName: "checkmark")
                                .accessibilityLabel(Text("Terminé", bundle: .module))
                        }
                    }
                    .disabled(plot == nil)
                    .accessibilityIdentifier("graph.done")
                }
            }
        }
        .presentationDetents([.large])
    }
}
