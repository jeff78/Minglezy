import SwiftUI

extension ShapeStyle where Self == Color {
    /// Texte secondaire plus contrasté que `.secondary` du système : au moins 4,5 pour 1 sur fond clair
    /// comme sur fond sombre (WCAG AA), alors que le gris système de petit texte reste autour de 3,3 pour 1.
    public static var readableSecondary: Color {
        Color.primary.opacity(0.72)
    }
}

private struct AdaptiveLineLimit: ViewModifier {
    let normal: Int
    let accessibility: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content.lineLimit(dynamicTypeSize.isAccessibilitySize ? accessibility : normal)
    }
}

extension View {
    /// Limite les lignes d'un texte en taille normale, mais laisse tout lire aux tailles d'accessibilité,
    /// où un titre coupé (« Réunion d… ») ne dit plus rien.
    public func adaptiveLineLimit(_ normal: Int, accessibility: Int = 5) -> some View {
        modifier(AdaptiveLineLimit(normal: normal, accessibility: accessibility))
    }
}
