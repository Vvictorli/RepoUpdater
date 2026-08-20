import SwiftUI

extension View {
    func appActionControl() -> some View {
        controlSize(.large)
            .buttonBorderShape(.roundedRectangle(radius: 10))
    }
}
