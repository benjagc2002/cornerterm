import SwiftUI

struct SaveCommandSheet: View {
    @Bindable var state: CornertermState
    @FocusState private var focusedField: Field?

    private enum Field {
        case label
        case command
    }

    private var canSave: Bool {
        !state.draftLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !state.draftCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(state.localized("save_sheet.title"))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(CornertermTheme.textPrimary)
                Spacer()
                Button {
                    state.cancelSaveSheet()
                } label: {
                    Text(state.localized("save_sheet.esc"))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(CornertermTheme.textDim)
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(state.localized("save_sheet.label_field"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(CornertermTheme.textDim)

                TextField(
                    state.localized("save_sheet.label_placeholder"),
                    text: $state.draftLabel
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(CornertermTheme.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(CornertermTheme.chipBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            focusedField == .label ? CornertermTheme.statusBlue.opacity(0.7) : Color.white.opacity(0.08),
                            lineWidth: 1
                        )
                )
                .focused($focusedField, equals: .label)
                .onSubmit {
                    if canSave {
                        state.commitSaveSheet()
                    } else {
                        focusedField = .command
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(state.localized("save_sheet.command_field"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(CornertermTheme.textDim)

                TextField(
                    state.localized("save_sheet.command_placeholder"),
                    text: $state.draftCommand
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(CornertermTheme.textTerminal)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(CornertermTheme.chipBackground)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            focusedField == .command ? CornertermTheme.statusBlue.opacity(0.7) : Color.white.opacity(0.08),
                            lineWidth: 1
                        )
                )
                .focused($focusedField, equals: .command)
                .onSubmit {
                    if canSave {
                        state.commitSaveSheet()
                    }
                }
            }

            HStack(spacing: 8) {
                Spacer()
                Button {
                    state.cancelSaveSheet()
                } label: {
                    Text(state.localized("save_sheet.cancel"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(CornertermTheme.textFooter)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(CornertermTheme.chipBackground)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    state.commitSaveSheet()
                } label: {
                    Text(state.localized("save_sheet.save"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(canSave ? CornertermTheme.statusBlue : CornertermTheme.textDim)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(
                                canSave ? CornertermTheme.chipSelectedBackground : CornertermTheme.chipBackground
                            )
                        )
                }
                .buttonStyle(.plain)
                .disabled(!canSave)
            }
            .padding(.top, 2)
        }
        .padding(16)
        .frame(width: 340)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(CornertermTheme.terminalBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.65), radius: 24, x: 0, y: 10)
        .onAppear {
            focusedField = .label
        }
    }
}
