import SwiftUI

struct Chips: View {
    let items: [String], selected: String, loading: Bool
    var label: (String) -> String = { $0 }
    let pick: (String) -> Void
    let refresh: () -> Void
    var body: some View {
        HStack(spacing: 5) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(items, id: \.self) { s in
                        Button {
                            pick(s)
                        } label: {
                            Text(label(s)).font(.system(size: 11, weight: .semibold)).foregroundStyle(
                                .white.opacity(s == selected ? 1 : 0.55)
                            )
                            .padding(.horizontal, 10).padding(.vertical, 4).background(
                                Capsule().fill(.white.opacity(s == selected ? 0.18 : 0.05))
                            ).contentShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }
            if loading {
                ProgressView().controlSize(.mini)
            } else {
                IconButton(icon: "arrow.clockwise", size: 10, help: "Refresh", action: refresh)
            }
        }.frame(height: 22)
    }
}

struct LinkRow: View {
    let icon: String, tint: Color, title: String, detail: String, trailing: String, url: String
    @State private var hover = false
    var body: some View {
        Button {
            openLink(url)
        } label: {
            HStack(spacing: 9) {
                Image(systemName: icon).font(.system(size: 11)).foregroundStyle(tint).frame(width: 15)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    if !detail.isEmpty {
                        Text(detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                if !trailing.isEmpty {
                    Text(trailing).font(.system(size: 10, weight: .medium)).foregroundStyle(
                        .white.opacity(0.6))
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5).background(
                RoundedRectangle(cornerRadius: 8).fill(.white.opacity(hover ? 0.1 : 0.03))
            ).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hover = $0 }.help(title)
    }
}

/// Shown in place of an online tab until you switch it on.
struct TurnOn: View {
    let icon: String, title: String, detail: String
    let action: () -> Void
    var body: some View {
        EmptyState(icon: icon, title: title, detail: detail, button: "Turn on", action: action)
    }
}

func openLink(_ s: String) {
    // Links come from the web: only ever open web pages.
    guard let u = URL(string: s), ["http", "https"].contains(u.scheme?.lowercased()) else { return }
    NSWorkspace.shared.open(u)
}
