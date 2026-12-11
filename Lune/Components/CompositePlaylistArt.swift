import SwiftUI

/// Up to four covers in a square, for a playlist with no cover of its own or a genre.
struct CoverMosaic: View {
    let coverArtIds: [String?]

    var body: some View {
        let covers = Array(coverArtIds.prefix(4))
        GeometryReader { geo in
            let half = (geo.size.width - 2) / 2
            if covers.count >= 4 {
                VStack(spacing: 2) {
                    HStack(spacing: 2) {
                        AsyncArtwork(coverArtId: covers[0], size: 200, cornerRadius: 0).frame(width: half, height: half)
                        AsyncArtwork(coverArtId: covers[1], size: 200, cornerRadius: 0).frame(width: half, height: half)
                    }
                    HStack(spacing: 2) {
                        AsyncArtwork(coverArtId: covers[2], size: 200, cornerRadius: 0).frame(width: half, height: half)
                        AsyncArtwork(coverArtId: covers[3], size: 200, cornerRadius: 0).frame(width: half, height: half)
                    }
                }
            } else {
                AsyncArtwork(coverArtId: covers.first ?? nil, size: 400, cornerRadius: 0)
                    .frame(width: geo.size.width, height: geo.size.width)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: LuneMetric.radiusSmall, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// A small playlist thumbnail built from its songs' covers.
struct CompositePlaylistArt: View {
    let songs: [Song]
    var size: CGFloat = 36

    var body: some View {
        CoverMosaic(coverArtIds: songs.map(\.coverArtId))
            .frame(width: size, height: size)
    }
}
