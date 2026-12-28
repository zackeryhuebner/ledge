import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct ShelfItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
}

final class ShelfService: ObservableObject {
    static let shared = ShelfService()
    @Published private(set) var items: [ShelfItem] = [] {
        didSet { UserDefaults.app.set(items.map(\.url.path), forKey: "shelf") }
    }
    /// Files the app had to create itself, such as an image dragged from a web page.
    static let folder = appFolder.appendingPathComponent("Shelf", isDirectory: true)

    private init() {
        let paths = UserDefaults.app.stringArray(forKey: "shelf") ?? []
        items = paths.filter { FileManager.default.fileExists(atPath: $0) }.map {
            ShelfItem(url: URL(fileURLWithPath: $0))
        }
    }

    func add(_ url: URL) {
        guard !items.contains(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) else {
            return
        }
        items.append(ShelfItem(url: url))
    }

    /// Takes an item off the shelf. Files on disk are left alone, except copies the app made.
    func remove(_ item: ShelfItem) {
        items.removeAll { $0.id == item.id }
        if item.url.path.hasPrefix(Self.folder.path + "/") {
            try? FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
        }
    }
    func clear() { items.forEach(remove) }

    func accept(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for p in providers {
            if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url, url.isFileURL { DispatchQueue.main.async { self.add(url) } }
                }
            } else if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                accepted = true
                p.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                    guard let url else { return }
                    // The provided file disappears when this block returns, so copy it now.
                    try? makePrivateFolder(Self.folder)
                    let target = Self.folder.appendingPathComponent(
                        "\(UUID().uuidString.prefix(6))-\(url.lastPathComponent)")
                    if (try? FileManager.default.copyItem(at: url, to: target)) != nil {
                        DispatchQueue.main.async { self.add(target) }
                    }
                }
            }
        }
        return accepted
    }

    func airDrop() {
        let urls = items.map(\.url)
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls)
        else { return }
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: urls)
    }

    static func thumbnail(_ url: URL) async -> NSImage {
        let request = QLThumbnailGenerator.Request(
            fileAt: url, size: CGSize(width: 72, height: 72), scale: 2, representationTypes: .thumbnail)
        if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) {
            return rep.nsImage
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}
