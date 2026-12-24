import SwiftUI

/// The streak in the popover's header. It starts out frozen and heats up as
/// the streak grows.
struct StreakBadge: View {
    let days: Int

    private var heat: Heat { Heat(days: days) }

    private var description: String {
        days == 1 ? "1 day without a missed assignment" : "\(days) days without a missed assignment"
    }

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: heat.symbol)
                .foregroundStyle(heat.symbolColor.gradient)
            Text(days == 1 ? "1 day" : "\(days) days")
                .monospacedDigit()
                .foregroundStyle(heat == .burning ? .white : .primary)
        }
        .font(.caption.weight(.semibold))
        .fixedSize()
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(heat.background, in: Capsule())
        .help(description)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
    }
}

private enum Heat {
    case frozen, thawing, warm, hot, blazing, burning

    init(days: Int) {
        switch days {
        case ..<1: self = .frozen
        case ..<3: self = .thawing
        case ..<7: self = .warm
        case ..<14: self = .hot
        case ..<30: self = .blazing
        default: self = .burning
        }
    }

    var symbol: String {
        switch self {
        case .frozen, .thawing: "snowflake"
        default: "flame.fill"
        }
    }

    var symbolColor: Color {
        switch self {
        case .frozen: .blue
        case .thawing: .cyan
        case .warm: .yellow
        case .hot: .orange
        case .blazing: .red
        case .burning: .orange
        }
    }

    /// A light tint of the symbol's color, until the last stage fills in with
    /// a solid dark red.
    var background: AnyShapeStyle {
        self == .burning
            ? AnyShapeStyle(Color(red: 0.55, green: 0.04, blue: 0.06).gradient)
            : AnyShapeStyle(symbolColor.opacity(0.18))
    }
}

#Preview {
    VStack(alignment: .leading) {
        ForEach([0, 1, 3, 7, 14, 30], id: \.self) { StreakBadge(days: $0) }
    }
    .padding()
}
