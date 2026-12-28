import SwiftUI
import CoreImage

private struct Found: Decodable {
    struct Item: Decodable { let artworkUrl100: String? }
    let results: [Item]
}

// Blurred once per song, so the moving background costs very little to draw.
private func soften(_ image: NSImage) -> NSImage {
    guard let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return image }
    let input = CIImage(cgImage: picture)
    let blurred = input.clampedToExtent().applyingGaussianBlur(sigma: Double(picture.width) / 12)
    guard let output = CIContext().createCGImage(blurred, from: input.extent) else { return image }
    return NSImage(cgImage: output, size: image.size)
}

extension Model {
    // Spotify hands over a link to the cover. For Apple Music, Apple's public search finds it.
    func loadCover(_ link: String, _ name: String, _ artist: String) {
        cover = nil
        haze = nil
        tone = .white
        let wanted = track
        func fetch(_ url: URL) {
            URLSession.shared.dataTask(with: url) { data, _, _ in
                guard let image = data.flatMap({ NSImage(data: $0) }) else { return }
                let soft = soften(image)
                let colour = vivid(image)
                DispatchQueue.main.async {
                    guard wanted == self.track else { return }
                    self.cover = image
                    self.haze = soft
                    self.tone = colour
                }
            }.resume()
        }
        if let url = URL(string: link), url.scheme?.hasPrefix("http") == true { return fetch(url) }
        var search = URLComponents(string: "https://itunes.apple.com/search")!
        search.queryItems = [URLQueryItem(name: "term", value: "\(artist) \(name)"),
                             URLQueryItem(name: "entity", value: "song"), URLQueryItem(name: "limit", value: "1")]
        URLSession.shared.dataTask(with: search.url!) { data, _, _ in
            guard let data = data, let found = try? JSONDecoder().decode(Found.self, from: data),
                  let small = found.results.first?.artworkUrl100,
                  let url = URL(string: small.replacingOccurrences(of: "100x100", with: "600x600")) else { return }
            fetch(url)
        }.resume()
    }
}

struct ArtBackdrop: View {
    let art: NSImage
    var body: some View {
        Color.black.overlay(
            TimelineView(.animation(minimumInterval: 1 / 12)) { t in
                Image(nsImage: art).resizable().scaledToFill().scaleEffect(1.45)
                    .rotationEffect(.degrees(t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 360)))
            }
        ).overlay(Color.black.opacity(0.35)).clipped()
    }
}

struct TrackCard: View {
    @ObservedObject var model: Model
    @AppStorage("showArt") var showArt = true

    var body: some View {
        if showArt && model.playing {
            HStack(spacing: 16) {
                ZStack {
                    Color.white.opacity(0.12)
                    Text("♪").font(.largeTitle)
                    if let cover = model.cover { Image(nsImage: cover).resizable().scaledToFill() }
                }
                .frame(width: 128, height: 128)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.title).font(.system(size: 22, weight: .bold))
                    Text(model.artist).font(.system(size: 16, weight: .medium)).opacity(0.7)
                }.lineLimit(1).frame(maxWidth: 260, alignment: .leading)
            }
            .foregroundColor(.white).padding(14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .environment(\.colorScheme, .dark)
        }
    }
}

