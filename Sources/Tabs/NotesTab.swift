import SwiftUI

struct NotesTab: View {
    @ObservedObject private var notes = NotesService.shared
    @State private var copied = false
    var body: some View {
        VStack(spacing: 6) {
            TextEditor(text: $notes.text).font(.system(size: 13)).scrollContentBackground(.hidden).padding(8)
                .card()
                .overlay(alignment: .topLeading) {
                    if notes.text.isEmpty {
                        Text("Click and start typing…").font(.system(size: 13)).foregroundStyle(
                            .white.opacity(0.35)
                        ).padding(.leading, 13).padding(.top, 8).allowsHitTesting(false)
                    }
                }
            HStack {
                Text(notes.problem ?? "Saved only on this Mac").font(.system(size: 10)).foregroundStyle(
                    notes.problem == nil ? .white.opacity(0.45) : .red)
                Spacer()
                Button(copied ? "Copied" : "Copy all") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(notes.text, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { copied = false }
                }.buttonStyle(.plain).font(.system(size: 11, weight: .medium)).disabled(notes.text.isEmpty)
            }
        }
    }
}
