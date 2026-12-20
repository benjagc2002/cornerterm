import SwiftUI

struct CollapsedPillView: View {
    let state: CornertermState

    private var statusColor: Color {
        CornertermTheme.color(for: state.runState.tone)
    }

    var body: some View {
        Button {
            state.onRequestExpand?()
        } label: {
            HStack(spacing: 9) {
                Text("›_")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(statusColor)

                HStack(spacing: 6) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 7, height: 7)

                    Text(state.pillStatusText)
                        .font(.system(size: 12.5, weight: .regular))
                        .foregroundStyle(CornertermTheme.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                Text("▴")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(CornertermTheme.textDim)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule(style: .continuous)
                    .fill(CornertermTheme.surfaceBlack)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
            )
            .shadow(color: Color.black.opacity(0.5), radius: 14, x: 0, y: 6)
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .fixedSize()
    }
}
