import AppKit
import SwiftUI

/// The logos you can pick for the menu bar. Images are generated into
/// Assets.xcassets/Logos by scripts/make_logos.sh.
enum SchoolLogo: String, CaseIterable, Identifiable {
    case washington, stanford, berkeley, ucla, michigan, harvard, mit, yale

    var id: Self { self }

    var name: String {
        switch self {
        case .washington: "Washington"
        case .stanford: "Stanford"
        case .berkeley: "Berkeley"
        case .ucla: "UCLA"
        case .michigan: "Michigan"
        case .harvard: "Harvard"
        case .mit: "MIT"
        case .yale: "Yale"
        }
    }

    /// The menu bar image. The color version has light and dark menu bar
    /// variants; the monochrome one is a template image macOS tints itself.
    func menuBarImage(monochrome: Bool) -> NSImage {
        let name = monochrome ? "MenuBar-\(rawValue)-Template" : "MenuBar-\(rawValue)"
        return NSImage(named: name)
            ?? NSImage(systemSymbolName: "graduationcap.fill", accessibilityDescription: "CanvasBar")!
    }

    /// A larger version for the picker in Settings.
    func preview(monochrome: Bool) -> some View {
        Image(monochrome ? "Preview-\(rawValue)-Template" : "Preview-\(rawValue)")
            .renderingMode(monochrome ? .template : .original)
            .resizable()
            .scaledToFit()
    }
}

/// A grid of logo tiles, like the Appearance picker in System Settings.
struct SchoolLogoPicker: View {
    @Binding var selection: SchoolLogo
    var monochrome: Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(SchoolLogo.allCases) { logo in
                LogoTile(logo: logo, isSelected: logo == selection, monochrome: monochrome) {
                    withAnimation(.snappy(duration: 0.2)) { selection = logo }
                }
            }
        }
        .padding(.vertical, 6)
    }
}

private struct LogoTile: View {
    let logo: SchoolLogo
    let isSelected: Bool
    let monochrome: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                logo.preview(monochrome: monochrome)
                    .foregroundStyle(.primary)
                    .frame(height: 30)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(.primary.opacity(isHovering && !isSelected ? 0.08 : 0.04))
                    )
                    // Selection ring with a small gap, as in System Settings.
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.accentColor, lineWidth: 2.5)
                            .padding(-4)
                            .opacity(isSelected ? 1 : 0)
                    )
                Text(logo.name)
                    .font(.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .padding(4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel(logo.name)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
