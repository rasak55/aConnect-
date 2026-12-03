import SwiftUI

struct TransferOverlayView: View {
    let state: TransferProgressState
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: state.direction == .macToAndroid ? "arrow.up.doc.fill" : "arrow.down.doc.fill")
                .font(.title2)
                .foregroundStyle(.tint)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("\(state.mode.label) • \(state.direction.label)")
                        .font(.subheadline)
                        .fontWeight(.semibold)

                    Spacer()

                    Text("ไฟล์ \(min(state.completedItems + 1, max(1, state.totalItems))) / \(max(1, state.totalItems))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ProgressView(value: state.overallFraction)
                    .progressViewStyle(.linear)

                HStack {
                    Text(state.currentFileName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer()

                    if state.currentFileTotal > 0 {
                        Text("\(ByteFormatter.string(from: state.currentFileSent)) / \(ByteFormatter.string(from: state.currentFileTotal))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }

            Button(role: .destructive) {
                onCancel()
            } label: {
                Text(state.isCancelling ? "กำลังยกเลิก..." : "ยกเลิก")
            }
            .disabled(state.isCancelling)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}
