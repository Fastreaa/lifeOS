import CoreGraphics

/// Esquina donde descansa Choppa. Lógica pura para poder probarla.
enum SpiritCorner: String, CaseIterable {
    case topLeading
    case topTrailing
    case bottomLeading
    case bottomTrailing

    /// Margen lateral.
    static let sideMargin: CGFloat = 14
    /// Espacio superior para no tapar el título grande ni los botones.
    static let topClearance: CGFloat = 104
    /// Espacio inferior para no tapar la barra de pestañas.
    static let bottomClearance: CGFloat = 70

    /// Centro del avatar en esta esquina, dentro de un área de `size`.
    func point(in size: CGSize, avatarSize: CGFloat) -> CGPoint {
        let radius = avatarSize / 2
        let left = radius + Self.sideMargin
        let right = max(left, size.width - radius - Self.sideMargin)
        let top = radius + Self.topClearance
        let bottom = max(top, size.height - radius - Self.bottomClearance)
        switch self {
        case .topLeading: return CGPoint(x: left, y: top)
        case .topTrailing: return CGPoint(x: right, y: top)
        case .bottomLeading: return CGPoint(x: left, y: bottom)
        case .bottomTrailing: return CGPoint(x: right, y: bottom)
        }
    }

    /// La esquina más cercana a donde se soltó el avatar.
    static func nearest(to point: CGPoint, in size: CGSize, avatarSize: CGFloat) -> SpiritCorner {
        allCases.min { first, second in
            distance(point, first.point(in: size, avatarSize: avatarSize))
                < distance(point, second.point(in: size, avatarSize: avatarSize))
        } ?? .bottomTrailing
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = a.x - b.x
        let dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }
}
