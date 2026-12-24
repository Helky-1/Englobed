import SwiftUI

enum EnglobedFocusKind {
    case card
    case button
    case row

    func scale(metrics: EnglobedMetrics) -> CGFloat {
        switch self {
        case .card: return metrics.cardFocusScale
        case .button, .row: return metrics.buttonFocusScale
        }
    }

    func cornerRadius(metrics: EnglobedMetrics) -> CGFloat? {
        switch self {
        case .card, .row: return metrics.cardCornerRadius
        case .button: return nil
        }
    }
}
