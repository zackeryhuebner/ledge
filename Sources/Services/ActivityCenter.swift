import SwiftUI

/// Something that briefly takes over the closed notch.
struct Activity: Equatable {
    enum Kind: Equatable { case level(Double), text(String) }
    var id: String
    var icon: String
    var kind: Kind
    var tint: Color = .white
    var duration = 1.6
}

final class ActivityCenter: ObservableObject {
    static let shared = ActivityCenter()
    @Published private(set) var current: Activity?
    private var dismissal: DispatchWorkItem?

    func show(_ activity: Activity) {
        dispatchPrecondition(condition: .onQueue(.main))
        current = activity
        dismissal?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.current = nil }
        dismissal = work
        DispatchQueue.main.asyncAfter(deadline: .now() + activity.duration, execute: work)
    }
}
