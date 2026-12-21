import SwiftUI

/// Monochrome template mark matching the ModelBar app icon.
struct ModelBarIcon: View {
    var size: CGFloat = 16

    var body: some View {
        Image("ModelBarIcon")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Status bar variant. `MenuBarExtra` renders label images at their intrinsic
/// asset size instead of honoring SwiftUI frame modifiers, so this asset is
/// authored at 12pt.
struct ModelBarMenuBarIcon: View {
    var body: some View {
        Image("ModelBarMenuBarIcon")
            .renderingMode(.template)
            .accessibilityHidden(true)
    }
}
