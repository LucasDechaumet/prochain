import SwiftUI

/// Une perturbation annoncée par TCL sur la ligne. Se déplie au toucher.
struct AlertCard: View {
    let alert: LineAlert
    let now: Date
    @State private var isOpen = false

    private var title: String {
        alert.start > now ? "À venir : \(alert.title)" : alert.title
    }

    var body: some View {
        Button {
            withAnimation(.snappy) { isOpen.toggle() }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(alert.message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(isOpen ? nil : 3)
                }
                .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.orange.opacity(0.15), in: .rect(cornerRadius: 20))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
