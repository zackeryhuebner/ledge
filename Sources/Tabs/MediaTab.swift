import SwiftUI

struct MediaTab: View {
    let accent: Color
    let space: Namespace.ID
    @ObservedObject private var media = MediaService.shared
    @State private var scrub: Double?

    var body: some View {
        if let t = media.track {
            HStack(spacing: 20) {
                Button {
                    media.openPlayer()
                } label: {
                    Artwork(image: media.artwork, radius: 14).aspectRatio(1, contentMode: .fit)
                        .matchedGeometryEffect(id: "art", in: space)
                        .shadow(color: accent.opacity(0.3), radius: 14)
                }.buttonStyle(.plain).help("Open player")
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(t.title).font(.system(size: 16, weight: .bold)).lineLimit(1)
                        Spacer()
                        Spectrum(color: accent, playing: t.playing).frame(width: 22, height: 15)
                    }
                    Text([t.artist, t.album].filter { !$0.isEmpty }.joined(separator: " — ")).font(
                        .system(size: 12)
                    ).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    Spacer(minLength: 4)
                    TimelineView(.periodic(from: .now, by: 0.5)) { c in progress(t, now: c.date) }
                    Spacer(minLength: 2)
                    HStack(spacing: 18) {
                        IconButton(icon: "backward.fill", size: 16, help: "Previous") { media.previous() }
                        IconButton(
                            icon: t.playing ? "pause.fill" : "play.fill", size: 21,
                            help: t.playing ? "Pause" : "Play"
                        ) { media.togglePlay() }
                        IconButton(icon: "forward.fill", size: 16, help: "Next") { media.next() }
                    }.frame(maxWidth: .infinity)
                }
            }
        } else {
            EmptyState(
                icon: "music.note", title: media.problem ?? "Nothing playing",
                detail: media.problem == nil ? "Play something in Music, Spotify or your browser." : "")
        }
    }

    private func progress(_ t: Track, now: Date) -> some View {
        let position = scrub ?? t.position(at: now)
        return VStack(spacing: 3) {
            GeometryReader { g in
                let fraction = t.duration > 0 ? position / t.duration : 0
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.16))
                    Capsule().fill(accent).frame(width: g.size.width * min(1, max(0, fraction)))
                }
                .frame(height: scrub == nil ? 5 : 8).frame(maxHeight: .infinity).contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged {
                            if t.duration > 0 {
                                scrub = min(1, max(0, $0.location.x / g.size.width)) * t.duration
                            }
                        }
                        .onEnded { _ in
                            if let s = scrub { media.seek(to: s) }
                            scrub = nil
                        })
            }.frame(height: 12)
            HStack {
                Text(clockString(position))
                Spacer()
                if t.duration > 0 { Text("-" + clockString(t.duration - position)) }
            }.font(.system(size: 10).monospacedDigit()).foregroundStyle(.white.opacity(0.5))
        }
    }
}
