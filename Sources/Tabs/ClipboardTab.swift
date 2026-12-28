import SwiftUI

struct ClipboardTab: View {
    @ObservedObject private var board = ClipboardService.shared
    @ObservedObject private var prefs = Prefs.shared
    var body: some View {
        if !prefs.d.clipboardEnabled {
            EmptyState(
                icon: "doc.on.clipboard", title: "Clipboard history is off",
                detail:
                    "Keeps your last 30 copies in memory. Passwords marked private are skipped.\nmacOS may ask you to allow it.",
                button: "Turn on"
            ) {
                prefs.d.clipboardEnabled = true
                board.refresh()
            }
        } else if board.clips.isEmpty {
            EmptyState(icon: "doc.on.clipboard", title: "Nothing copied yet")
        } else {
            VStack(alignment: .trailing, spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { ForEach(board.clips) { ClipCell(clip: $0) } }
                }
                Button("Clear all") { board.clear() }.buttonStyle(.plain).font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
    }
}

struct ClipCell: View {
    let clip: Clip
    @State private var hover = false
    @State private var used = false
    var body: some View {
        Button {
            ClipboardService.shared.use(clip)
            used = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { used = false }
        } label: {
            Group {
                switch clip.content {
                case .text(let s):
                    Text(s.prefix(400)).font(.system(size: 11)).multilineTextAlignment(.leading).frame(
                        maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading
                    ).padding(9)
                case .image(let i, _): Image(nsImage: i).resizable().aspectRatio(contentMode: .fit).padding(6)
                case .files(let u):
                    VStack(spacing: 6) {
                        Image(systemName: "doc.fill").font(.system(size: 22))
                        Text(u.map(\.lastPathComponent).joined(separator: ", ")).font(.system(size: 10))
                            .lineLimit(3)
                    }.padding(8)
                }
            }
            .frame(width: 138).frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(hover ? 0.15 : 0.07)))
            .overlay {
                if used {
                    RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.7)).overlay(
                        Label("Copied", systemImage: "checkmark").font(.system(size: 12, weight: .semibold)))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain).onHover { hover = $0 }
        .overlay(alignment: .topTrailing) {
            if hover {
                IconButton(icon: "xmark.circle.fill", size: 11, help: "Forget") {
                    ClipboardService.shared.remove(clip)
                }
            }
        }
    }
}
