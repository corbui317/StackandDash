// Compiled into both the app and the widgets.
import StackKit
import SwiftUI

extension Theme {
    var colorScheme: ColorScheme { self == .dark ? .dark : .light }
}

/// The soft colour behind the main window's detail area, showing through the glass, and behind the desktop widgets.
struct PageBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        LinearGradient(colors: [.blue.opacity(dark ? 0.30 : 0.32), .purple.opacity(dark ? 0.24 : 0.26), .teal.opacity(dark ? 0.24 : 0.30)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .ignoresSafeArea()
    }
}
