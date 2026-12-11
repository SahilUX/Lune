import SwiftUI

/// A neutral placeholder block shown while data arrives. It pulses gently, and holds still
/// when Reduce Motion is on.
struct SkeletonBlock: View {
    var cornerRadius: CGFloat = LuneMetric.radiusSmall
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(LuneColor.fill)
            .opacity(dimmed ? 0.55 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dimmed = true }
            }
            .accessibilityHidden(true)
    }
}

/// Placeholder rows for a song or scrobble list.
struct SkeletonRows: View {
    var count = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(0..<count, id: \.self) { index in
                HStack(spacing: 12) {
                    SkeletonBlock().frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 6) {
                        SkeletonBlock(cornerRadius: 3).frame(width: CGFloat(180 + (index * 37) % 120), height: 12)
                        SkeletonBlock(cornerRadius: 3).frame(width: CGFloat(110 + (index * 23) % 80), height: 10)
                    }
                    Spacer()
                    SkeletonBlock(cornerRadius: 3).frame(width: 34, height: 10)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}

/// Placeholder tiles for a grid of albums.
struct SkeletonTileGrid: View {
    var count = 10

    var body: some View {
        LazyVGrid(columns: AlbumTile.columns, alignment: .leading, spacing: 28) {
            ForEach(0..<count, id: \.self) { _ in
                VStack(alignment: .leading, spacing: LuneMetric.imageToTitle) {
                    SkeletonBlock().aspectRatio(1, contentMode: .fit)
                    SkeletonBlock(cornerRadius: 3).frame(height: 12).padding(.trailing, 40)
                    SkeletonBlock(cornerRadius: 3).frame(width: 80, height: 10)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}
