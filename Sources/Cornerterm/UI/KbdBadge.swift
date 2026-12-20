import SwiftUI

struct KbdBadge: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(CornertermTheme.textKbd)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(CornertermTheme.kbdBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(CornertermTheme.kbdBorder, lineWidth: 1)
            )
            .shadow(color: CornertermTheme.kbdBorder, radius: 0, x: 0, y: 1)
    }
}
