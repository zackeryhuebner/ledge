import SwiftUI

final class DotService: ObservableObject {
    static let shared = DotService()

    enum Reaction { case eating, playing, loved }

    @Published private(set) var state: DotState { didSet { save() } }
    @Published private(set) var reaction: Reaction?
    private var reactionEnd: DispatchWorkItem?

    private init() {
        let saved = UserDefaults.app.data(forKey: "dot")
        state = saved.flatMap { try? JSONDecoder().decode(DotState.self, from: $0) } ?? DotState()
    }

    func catchUp() { state = state.caughtUp(to: Date()) }

    func snack() { change(.eating) { $0.snack() } }
    func treat() { change(.eating) { $0.giveTreat() } }
    func play() { change(.playing) { $0.play() } }
    func pet() { change(.loved) { $0.pet() } }

    func toggleNap() {
        catchUp()
        reaction = nil
        state.asleep.toggle()
    }

    /// Called when a focus timer finishes.
    func earnTreat() { state.treats = min(99, state.treats + 1) }

    private func change(_ new: Reaction, _ action: (inout DotState) -> Void) {
        var next = state.caughtUp(to: Date())
        next.asleep = false
        action(&next)
        state = next

        reaction = new
        reactionEnd?.cancel()
        let end = DispatchWorkItem { [weak self] in self?.reaction = nil }
        reactionEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: end)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(state) { UserDefaults.app.set(data, forKey: "dot") }
    }
}
