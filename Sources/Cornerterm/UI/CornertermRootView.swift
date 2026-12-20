import SwiftUI

struct CornertermRootView: View {
    let state: CornertermState
    let terminalView: CornertermTerminalView
    let onPreferredSizeChange: (CGSize) -> Void

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if state.isExpanded {
                ExpandedCardView(state: state, terminalView: terminalView)
                    .transition(
                        .asymmetric(
                            insertion: .scale(scale: 0.92, anchor: .bottomTrailing)
                                .combined(with: .opacity),
                            removal: .scale(scale: 0.94, anchor: .bottomTrailing)
                                .combined(with: .opacity)
                        )
                    )
            } else {
                CollapsedPillView(state: state)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottomTrailing)))
            }
        }
        .padding(CornertermTheme.shadowPadding)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear {
                        onPreferredSizeChange(proxy.size)
                    }
                    .onChange(of: proxy.size) { _, newSize in
                        onPreferredSizeChange(newSize)
                    }
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .preferredColorScheme(.dark)
    }
}
