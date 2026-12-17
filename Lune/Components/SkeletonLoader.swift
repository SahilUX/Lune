import SwiftUI

/// 1f.14 loading: `surface` blocks in the shape of the real content, pulsing between 55% and
/// 100% over 1.1 s, still at 80% with Reduce Motion. Nothing shows for the first 300 ms, so a
/// fast load never flashes.
struct SkeletonBlock: View {
    var cornerRadius: CGFloat = 14
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(LuneColor.fill)
            .opacity(reduceMotion ? 0.8 : (dimmed ? 0.55 : 1))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { dimmed = true }
            }
            .accessibilityHidden(true)
    }
}

/// Waits 300 ms before showing its content.
private struct AfterDelay<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var isShown = false

    var body: some View {
        content
            .opacity(isShown ? 1 : 0)
            .task {
                #if DEBUG
                if SnapshotMode.isActive { isShown = true; return }
                #endif
                try? await Task.sleep(for: .milliseconds(300))
                isShown = true
            }
    }
}

/// Placeholder rows for a song or scrobble list, in the shape of a 1f.8 row: a 40 block, a 60%
/// line and a 40% line.
struct SkeletonRows: View {
    var count = 8

    var body: some View {
        AfterDelay {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(0..<count, id: \.self) { _ in
                    HStack(spacing: 14) {
                        SkeletonBlock(cornerRadius: 12).frame(width: 40, height: 40)
                        GeometryReader { geo in
                            VStack(alignment: .leading, spacing: 8) {
                                SkeletonBlock(cornerRadius: 6).frame(width: geo.size.width * 0.6, height: 14)
                                SkeletonBlock(cornerRadius: 6).frame(width: geo.size.width * 0.4, height: 12)
                            }
                            .frame(maxHeight: .infinity, alignment: .center)
                        }
                    }
                    .frame(height: 72)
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
        AfterDelay {
            LazyVGrid(columns: AlbumTile.columns, alignment: .leading, spacing: 28) {
                ForEach(0..<count, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: LuneMetric.imageToTitle) {
                        SkeletonBlock().aspectRatio(1, contentMode: .fit)
                        SkeletonBlock(cornerRadius: 6).frame(height: 14).padding(.trailing, 40)
                        SkeletonBlock(cornerRadius: 6).frame(width: 80, height: 12)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}
