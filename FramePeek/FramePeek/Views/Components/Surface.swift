import SwiftUI

/// Translucent rounded rectangle with a hairline border, the background of cards and tiles
struct Surface<Border: ShapeStyle>: View {
    let material: Material
    let radius: CGFloat
    let border: Border

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(material)
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(border, lineWidth: DesignSystem.Borders.thin)
            }
    }
}

extension View {
    /// Puts the view on a card: the panels that make up a page
    func card(
        radius: CGFloat = DesignSystem.CornerRadius.xlarge,
        border: some ShapeStyle = .separator.opacity(0.35)
    ) -> some View {
        background { Surface(material: DesignSystem.Materials.thin, radius: radius, border: border) }
    }

    /// Puts the view on a tile: a lighter box inside a card
    func tile(
        radius: CGFloat = DesignSystem.CornerRadius.medium,
        border: some ShapeStyle = .clear
    ) -> some View {
        background { Surface(material: DesignSystem.Materials.ultraThin, radius: radius, border: border) }
    }
}

extension View {
    /// Puts the view on a faint tint, for notices and small labels
    /// - Parameter border: Opacity of the border
    func tinted(_ color: Color, radius: CGFloat = DesignSystem.CornerRadius.small, border: Double = 0) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            shape.fill(color.opacity(0.1))
                .strokeBorder(color.opacity(border), lineWidth: DesignSystem.Borders.thin)
        }
    }
}

extension View {
    /// Lets content fade out under the toolbar on macOS 26 and later
    @ViewBuilder
    func softTopScrollEdge() -> some View {
        if #available(macOS 26.0, *) {
            scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            self
        }
    }
}
