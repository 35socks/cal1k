import SwiftUI

/// Colour tags map to Apple's system colours, which already adapt to light
/// and dark appearance and to Increase Contrast.
public extension ColorTag {
    var color: Color {
        switch self {
        case .blue: return .blue
        case .indigo: return .indigo
        case .purple: return .purple
        case .pink: return .pink
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .mint: return .mint
        case .teal: return .teal
        case .cyan: return .cyan
        case .brown: return .brown
        case .graphite: return .gray
        }
    }
}
