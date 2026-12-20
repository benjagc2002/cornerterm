import SwiftUI

struct ExpandedCardView<TerminalContent: View>: View {
    @Bindable var state: CornertermState
    let terminalContent: TerminalContent

    init(state: CornertermState, @ViewBuilder terminalContent: () -> TerminalContent) {
        self.state = state
        self.terminalContent = terminalContent()
    }

    private var statusColor: Color {
        CornertermTheme.color(for: state.runState.tone)
    }

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                header
                savedCommandsRow
                terminalBody
                footer
            }
            .frame(width: CornertermTheme.expandedWidth)
            .background(
                RoundedRectangle(cornerRadius: CornertermTheme.expandedCornerRadius, style: .continuous)
                    .fill(CornertermTheme.surfaceBlack)
            )
            .overlay(
                RoundedRectangle(cornerRadius: CornertermTheme.expandedCornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
            )
            .clipShape(
                RoundedRectangle(cornerRadius: CornertermTheme.expandedCornerRadius, style: .continuous)
            )
            .compositingGroup()
            .shadow(color: Color.black.opacity(0.55), radius: 22, x: 0, y: 12)

            if state.isSaveSheetPresented {
                RoundedRectangle(cornerRadius: CornertermTheme.expandedCornerRadius, style: .continuous)
                    .fill(Color.black.opacity(0.55))
                    .onTapGesture {
                        state.cancelSaveSheet()
                    }
                    .transition(.opacity)

                SaveCommandSheet(state: state)
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.22, dampingFraction: 0.88), value: state.isSaveSheetPresented)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Text("›_")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(statusColor)

                Text(state.abbreviatedDirectory)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(CornertermTheme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.head)

                if let branch = state.gitBranch, !branch.isEmpty {
                    Text(branch)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(CornertermTheme.textDim)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: 8)

            Button {
                state.onRequestCollapse?()
            } label: {
                Text(state.localized("header.collapse"))
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(CornertermTheme.textDim)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 12)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    // MARK: - Saved Commands Chips

    private var savedCommandsRow: some View {
        ChipFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(Array(state.savedCommands.enumerated()), id: \.element.id) { index, saved in
                let isSelected = state.activeSavedCommandID == saved.id
                let prefix = index < 9 ? "⌘\(index + 1) " : ""
                Button {
                    state.runSavedCommand(saved)
                } label: {
                    Text("\(prefix)\(saved.label)")
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(isSelected ? CornertermTheme.statusBlue : CornertermTheme.textTerminal)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? CornertermTheme.chipSelectedBackground : CornertermTheme.chipBackground)
                        )
                }
                .buttonStyle(.plain)
                .help(saved.command)
                .contextMenu {
                    Button(role: .destructive) {
                        state.deleteSavedCommand(id: saved.id)
                    } label: {
                        Text(state.localized("chip.delete"))
                    }
                }
            }

            Button {
                state.presentSaveSheet()
            } label: {
                Text("+")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(CornertermTheme.textTerminal)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(CornertermTheme.chipBackground)
                    )
            }
            .buttonStyle(.plain)
            .help(state.localized("chip.add_help"))
        }
        .padding(.top, 2)
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    // MARK: - Terminal Body

    private var terminalBody: some View {
        terminalContent
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .frame(height: CornertermTheme.terminalHeight)
            .background(
                RoundedRectangle(cornerRadius: CornertermTheme.terminalCornerRadius, style: .continuous)
                    .fill(CornertermTheme.terminalBackground)
            )
            .clipShape(
                RoundedRectangle(cornerRadius: CornertermTheme.terminalCornerRadius, style: .continuous)
            )
            .padding(.horizontal, 12)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)

                Text(state.footerStatusText)
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(CornertermTheme.textFooter)
                    .monospacedDigit()
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                Button {
                    state.onClearTerminal?()
                } label: {
                    HStack(spacing: 3) {
                        KbdBadge("⌘K")
                        Text(state.localized("hint.clear"))
                    }
                }
                .buttonStyle(.plain)

                Text("·")

                Button {
                    state.onCopyOutput?()
                } label: {
                    HStack(spacing: 3) {
                        KbdBadge("⌘C")
                        Text(state.localized(state.showCopiedFeedback ? "hint.copied" : "hint.copy_output"))
                            .foregroundStyle(
                                state.showCopiedFeedback ? CornertermTheme.statusGreen : CornertermTheme.textFooter
                            )
                    }
                }
                .buttonStyle(.plain)

                Text("·")

                Button {
                    state.presentSaveSheet()
                } label: {
                    HStack(spacing: 3) {
                        KbdBadge("⌘N")
                        Text(state.localized("hint.save_command"))
                    }
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 11.5, weight: .regular))
            .foregroundStyle(CornertermTheme.textFooter)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.top, 8)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }
}

extension ExpandedCardView where TerminalContent == TerminalContainerView {
    init(state: CornertermState, terminalView: CornertermTerminalView) {
        self.init(state: state) {
            TerminalContainerView(terminalView: terminalView)
        }
    }
}
