import SwiftUI

struct ShelfTab: View {
    let targeted: Bool
    @ObservedObject private var shelf = ShelfService.shared
    var body: some View {
        HStack(spacing: 12) {
            Group {
                if shelf.items.isEmpty {
                    EmptyState(
                        icon: "tray.and.arrow.down.fill",
                        title: targeted ? "Drop to keep here" : "Drop files here",
                        detail: "Drag them back out whenever you need them.")
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) { ForEach(shelf.items) { ShelfCell(item: $0) } }.padding(10)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(targeted ? 0.14 : 0.05)))
            .overlay(
                RoundedRectangle(cornerRadius: 14).strokeBorder(
                    .white.opacity(targeted ? 0.6 : 0.15), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            if !shelf.items.isEmpty {
                VStack(spacing: 8) {
                    PillButton(title: "AirDrop", icon: "dot.radiowaves.left.and.right") { shelf.airDrop() }
                    PillButton(title: "Clear", icon: "xmark") { shelf.clear() }
                }
            }
        }
    }
}

struct ShelfCell: View {
    let item: ShelfItem
    @State private var image: NSImage?
    @State private var hover = false
    var body: some View {
        VStack(spacing: 5) {
            Group {
                if let image {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Color.clear
                }
            }.frame(width: 64, height: 64)
            Text(item.url.lastPathComponent).font(.system(size: 10)).lineLimit(2).multilineTextAlignment(
                .center
            ).truncationMode(.middle).frame(width: 80)
        }
        .padding(6).background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(hover ? 0.1 : 0)))
        .overlay(alignment: .topTrailing) {
            if hover {
                IconButton(icon: "xmark.circle.fill", size: 11, help: "Remove from shelf") {
                    ShelfService.shared.remove(item)
                }
            }
        }
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(item.url) }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .task { image = await ShelfService.thumbnail(item.url) }
        .help("Drag out, or double-click to open")
    }
}
