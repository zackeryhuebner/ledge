import SwiftUI

struct Track: Equatable {
    var title = "", artist = "", album = "", bundle = ""
    var duration = 0.0, elapsed = 0.0
    var stamp = Date()
    var playing = false
    func position(at date: Date) -> Double {
        let raw = playing ? elapsed + date.timeIntervalSince(stamp) : elapsed
        return duration > 0 ? min(max(0, raw), duration) : max(0, raw)
    }
}

final class MediaService: ObservableObject {
    static let shared = MediaService()
    @Published var track: Track?
    @Published var artwork: NSImage?
    @Published var artColor: Color = .white
    @Published var problem: String?

    private var process: Process?
    private var input: FileHandle?
    private var buffer = Data()
    private var restarts = 0
    /// Bumped per track so a slow artwork decode cannot overwrite a newer one.
    private var artGeneration = 0

    func start() {
        guard let script = Bundle.main.path(forResource: "nowplaying", ofType: "pl"),
            let lib = Bundle.main.path(forResource: "libNowPlaying", ofType: "dylib")
        else {
            problem = "Now Playing helper is missing"
            return
        }
        let p = Process(), out = Pipe(), inp = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [script, lib]
        // Perl reads options from the environment. Don't let anyone slip some in.
        p.environment = [:]
        p.standardOutput = out
        p.standardInput = inp
        p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            DispatchQueue.main.async { self?.consume(data) }
        }
        p.terminationHandler = { [weak self] _ in DispatchQueue.main.async { self?.helperEnded() } }
        do { try p.run() } catch {
            problem = "Now Playing helper could not start"
            return
        }
        process = p
        input = inp.fileHandleForWriting
    }

    func stop() {
        process?.terminationHandler = nil
        process?.terminate()
        process = nil
    }

    private func helperEnded() {
        process = nil
        input = nil
        buffer.removeAll()
        track = nil
        restarts += 1
        guard restarts <= 5 else {
            problem = "Now Playing isn't available on this macOS version"
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(restarts) * 2) { [weak self] in self?.start()
        }
    }

    private func consume(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = Data(buffer[buffer.startIndex..<newline])
            buffer = Data(buffer[buffer.index(after: newline)...])
            if let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any] { apply(o) }
        }
    }

    private func apply(_ o: [String: Any]) {
        if let error = o["error"] as? String {
            problem = error
            restarts = 99
            return
        }
        problem = nil
        if o["empty"] != nil {
            track = nil
            artwork = nil
            artColor = .white
            return
        }
        var t = Track()
        t.title = o["title"] as? String ?? ""
        t.artist = o["artist"] as? String ?? ""
        t.album = o["album"] as? String ?? ""
        t.bundle = o["bundle"] as? String ?? ""
        t.duration = o["duration"] as? Double ?? 0
        t.elapsed = o["elapsed"] as? Double ?? 0
        t.playing = o["playing"] as? Bool ?? false
        t.stamp = (o["timestamp"] as? Double).map { Date(timeIntervalSince1970: $0) } ?? Date()
        if t != track { track = t }
        if let base64 = o["artwork"] as? String {
            artGeneration += 1
            let generation = artGeneration
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let image = Data(base64Encoded: base64).flatMap(Self.thumbnail)
                let color = image.map(Self.dominantColor) ?? .white
                DispatchQueue.main.async {
                    guard let self, generation == self.artGeneration else { return }
                    self.artwork = image
                    self.artColor = color
                }
            }
        }
    }

    func togglePlay() {
        send("cmd 2")
        track?.elapsed = track?.position(at: Date()) ?? 0
        track?.stamp = Date()
        track?.playing.toggle()
    }
    func next() { send("cmd 4") }
    func previous() { send("cmd 5") }
    func seek(to seconds: Double) {
        send("seek \(seconds)")
        track?.elapsed = seconds
        track?.stamp = Date()
    }

    private func send(_ command: String) {
        guard process?.isRunning == true else { return }
        try? input?.write(contentsOf: Data((command + "\n").utf8))
    }

    func openPlayer() {
        guard let id = track?.bundle, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
        else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    private static func thumbnail(_ data: Data) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let cg = CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 360,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                ] as CFDictionary)
        else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    /// Average colour, lifted so it stays readable on black.
    private static func dominantColor(_ image: NSImage) -> Color {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .white }
        var px = [UInt8](repeating: 0, count: 8 * 8 * 4)
        guard
            let ctx = CGContext(
                data: &px, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return .white }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        var r = 0.0, g = 0.0, b = 0.0, total = 0.0
        for i in stride(from: 0, to: px.count, by: 4) {
            let (x, y, z) = (Double(px[i]) / 255, Double(px[i + 1]) / 255, Double(px[i + 2]) / 255)
            let weight = 0.05 + (max(x, y, z) - min(x, y, z))
            r += x * weight
            g += y * weight
            b += z * weight
            total += weight
        }
        let c = NSColor(red: r / total, green: g / total, blue: b / total, alpha: 1)
        return Color(
            hue: c.hueComponent, saturation: min(0.75, c.saturationComponent * 1.2),
            brightness: max(0.85, c.brightnessComponent))
    }
}
