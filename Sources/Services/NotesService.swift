import SwiftUI

/// One scratchpad, saved as a plain text file only this user account can read.
final class NotesService: ObservableObject {
    static let shared = NotesService()
    static let file = appFolder.appendingPathComponent("notes.txt")
    @Published var text: String { didSet { if text != oldValue { scheduleSave() } } }
    @Published private(set) var problem: String?
    private var pending: DispatchWorkItem?

    private init() {
        do { text = try String(contentsOf: Self.file, encoding: .utf8) } catch {
            text = ""
            // A file that exists but can't be read must not be overwritten.
            if FileManager.default.fileExists(atPath: Self.file.path) {
                problem = "Your notes file couldn't be read, so changes won't be saved."
            }
        }
    }
    private func scheduleSave() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.save() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }
    /// Also called when the notch closes and when the app quits.
    func flush() { if pending != nil { save() } }
    private func save() {
        pending?.cancel()
        pending = nil
        guard problem == nil || problem == Self.saveFailed else { return }
        do {
            try makePrivateFolder(appFolder)
            try Data(text.utf8).write(to: Self.file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.file.path)
            problem = nil
        } catch { problem = Self.saveFailed }
    }
    private static let saveFailed = "Your last change couldn't be saved."
}
