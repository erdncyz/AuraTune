import SwiftUI
import UIKit

/// A song's album cover. Shows a generated cover straight away and fades the
/// real artwork in when it arrives, so a list never has holes in it.
///
/// It is always square; size it with `.frame(width:height:)`.
struct ArtworkView: View {
    let song: SongSuggestion
    var cornerRadius: CGFloat
    var quality: ArtworkService.Quality

    @State private var image: UIImage?

    init(
        song: SongSuggestion,
        cornerRadius: CGFloat = 12,
        quality: ArtworkService.Quality = .thumbnail
    ) {
        self.song = song
        self.cornerRadius = cornerRadius
        self.quality = quality
        _image = State(initialValue: ArtworkService.shared.cachedImage(for: song, quality: quality))
    }

    var body: some View {
        AuraGeneratedCover(song: song)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.auraHairline, lineWidth: 0.5)
            }
            .task(id: "\(song.stableKey)#\(quality.rawValue)") {
                await load()
            }
            // Only a picture: whatever holds it says which area can be tapped.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func load() async {
        let service = ArtworkService.shared

        // The view can be reused for another song: never keep the old cover.
        let cached = service.cachedImage(for: song, quality: quality)
        if image !== cached { image = cached }

        guard let loaded = await service.image(for: song, quality: quality),
              !Task.isCancelled,
              loaded !== image else { return }

        withAnimation(.easeOut(duration: 0.28)) {
            image = loaded
        }
    }
}

/// The cover a song wears when no artwork exists: its own aura, a few vinyl
/// grooves and a note. Stable per song, so it reads as a design, not a gap.
struct AuraGeneratedCover: View {
    let song: SongSuggestion

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)

            ZStack {
                AuraBackdrop(palette: .seeded(song.stableKey))

                ForEach(0..<4, id: \.self) { ring in
                    Circle()
                        .strokeBorder(
                            Color.white.opacity(0.20 - Double(ring) * 0.04),
                            lineWidth: max(0.5, side * 0.008)
                        )
                        .frame(
                            width: side * (0.44 + CGFloat(ring) * 0.22),
                            height: side * (0.44 + CGFloat(ring) * 0.22)
                        )
                }

                Image(systemName: "music.note")
                    .font(.system(size: side * 0.22, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }
}

/// A record peeking out of its sleeve. The label turns slowly while `spinning`.
struct AuraVinyl: View {
    var label: Color = .auraAccent
    var spinning: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turned = false

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(rgb: 0x2B2B31), Color(rgb: 0x09090C)],
                            center: .center,
                            startRadius: 0,
                            endRadius: side / 2
                        )
                    )

                ForEach(0..<6, id: \.self) { groove in
                    Circle()
                        .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6)
                        .padding(side * (0.035 + CGFloat(groove) * 0.045))
                }

                // Light caught by the grooves; it stays put while the record turns.
                Circle()
                    .fill(
                        AngularGradient(
                            stops: [
                                .init(color: .white.opacity(0), location: 0.00),
                                .init(color: .white.opacity(0.16), location: 0.10),
                                .init(color: .white.opacity(0), location: 0.22),
                                .init(color: .white.opacity(0), location: 0.50),
                                .init(color: .white.opacity(0.12), location: 0.60),
                                .init(color: .white.opacity(0), location: 0.72),
                                .init(color: .white.opacity(0), location: 1.00)
                            ],
                            center: .center
                        )
                    )
                    .padding(side * 0.02)

                ZStack {
                    Circle().fill(label)
                    Circle()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: side * 0.035, height: side * 0.035)
                        .offset(x: side * 0.105)
                    Circle()
                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8)
                        .padding(side * 0.03)
                }
                .frame(width: side * 0.36, height: side * 0.36)
                .rotationEffect(.degrees(turned ? 360 : 0))

                Circle()
                    .fill(Color(rgb: 0x09090C))
                    .frame(width: side * 0.045, height: side * 0.045)
            }
            .frame(width: side, height: side)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear(perform: restart)
        .onChange(of: spinning) { _, _ in restart() }
        .accessibilityHidden(true)
    }

    private func restart() {
        turned = false
        guard spinning, !reduceMotion else { return }
        DispatchQueue.main.async {
            withAnimation(.linear(duration: 10).repeatForever(autoreverses: false)) {
                turned = true
            }
        }
    }
}
