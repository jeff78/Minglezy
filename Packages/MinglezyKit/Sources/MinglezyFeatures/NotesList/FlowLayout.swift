import SwiftUI

/// Dispose ses vues en lignes qui passent à la ligne suivante quand il n'y a plus de place, comme des mots dans un texte.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(in: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(in: bounds.width, subviews: subviews)
        for (index, origin) in result.origins.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(in width: CGFloat, subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var origins: [CGPoint] = []
        var left: CGFloat = 0
        var top: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if left > 0, left + size.width > width {
                left = 0
                top += lineHeight + spacing
                lineHeight = 0
            }
            origins.append(CGPoint(x: left, y: top))
            left += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            maxX = max(maxX, left - spacing)
        }
        return (CGSize(width: maxX, height: top + lineHeight), origins)
    }
}
