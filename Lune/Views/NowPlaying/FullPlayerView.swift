import SwiftUI
import AppKit

struct FullPlayerView: View {
    @Binding var isShowing: Bool
    @Environment(PlayerEngine.self) private var player

    @State private var showControls = true
    @State private var showLyrics = false
    @State private var useRecord = false
    @State private var hideTask: DispatchWorkItem?

    private var song: Song? { player.currentSong }
    private var lyrics: LyricsData? { player.currentLyrics }

    var body: some View {
        ZStack(alignment: .center) {
            // Solid black — no tint, no translucency
            Color.black.ignoresSafeArea()

            // Center art + optional lyrics, sized from the window so a big display is actually used.
            GeometryReader { geo in
                let size = geo.size
                let artSide = min(size.height * 0.58, size.width * (showLyrics ? 0.36 : 0.5), 900)
                let gap = max(40, size.width * 0.04)
                let lyricsWidth = min(size.width * 0.42, 820)
                let lyricsSize = max(20, min(size.height / 24, 44))

                HStack(spacing: gap) {
                    Group {
                        if useRecord {
                            RecordView(coverArtId: song?.coverArtId, isPlaying: player.isPlaying, size: artSide)
                        } else {
                            AsyncArtwork(coverArtId: song?.coverArtId, size: 1000, cornerRadius: LuneMetric.radiusControl)
                                .frame(width: artSide, height: artSide)
                        }
                    }
                    .animation(.easeInOut(duration: 0.3), value: useRecord)

                    if showLyrics {
                        Group {
                            if let lyrics, !lyrics.isEmpty {
                                LyricsPanelView(lyrics: lyrics, baseSize: lyricsSize)
                            } else {
                                NoLyricsView(isLoading: lyrics == nil)
                            }
                        }
                        .frame(width: lyricsWidth, height: size.height * 0.66)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .animation(.spring(duration: 0.35), value: showLyrics)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Controls overlay — always fills the full frame so Spacer() works
            if showControls {
                VStack(spacing: 0) {
                    // Top bar: Back on the left, the view choices on the right.
                    HStack(alignment: .center) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.25)) { isShowing = false }
                        } label: {
                            Label("Back", systemImage: "chevron.left")
                        }
                        .buttonStyle(LunePlainButtonStyle())
                        .help("Back to the expanded player (Esc)")

                        Spacer()

                        HStack(spacing: 12) {
                            LuneSegmented(options: [("Artwork", false), ("Vinyl", true)],
                                          selection: $useRecord.animation(.easeInOut(duration: 0.3)))
                                .fixedSize()
                                .accessibilityLabel("Artwork style")
                            Button {
                                withAnimation(.spring(duration: 0.35)) { showLyrics.toggle() }
                            } label: {
                                Label("Lyrics", systemImage: "quote.bubble")
                                    .font(LuneFont.button)
                                    .foregroundStyle(showLyrics ? LuneColor.onSelected : LuneColor.ink)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 36)
                                    .background(showLyrics ? LuneColor.selectedFill : LuneColor.fill,
                                                in: RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous))
                            }
                            .buttonStyle(LuneBareButtonStyle())
                            .accessibilityValue(showLyrics ? "Shown" : "Hidden")
                        }
                    }
                    .padding(.horizontal, 36)
                    .padding(.top, 28)

                    Spacer()

                    // ── Bottom controls ───────────────────────────────────
                    VStack(spacing: 14) {
                        VStack(spacing: 6) {
                            Text(song?.title ?? "Not playing")
                                .font(LuneFont.display)
                                .lineLimit(1)
                            Text(song.map { "\($0.artist) · \($0.album)" } ?? "")
                                .font(LuneFont.title)
                                .foregroundStyle(LuneColor.inkMuted)
                                .lineLimit(1)
                        }

                        SeekBar()
                            .frame(maxWidth: 900)

                        HStack(spacing: 28) {
                            ShuffleButton()
                            SkipBackButton()
                            FullPlayerPlayPauseButton()
                            SkipForwardButton()
                            RepeatButton()
                        }

                        VolumeSlider().frame(maxWidth: 220)
                    }
                    .padding(.top, 28)
                    .padding(.bottom, 44)
                    .padding(.horizontal, 60)
                    .frame(maxWidth: .infinity)
                    .background(Color.black.ignoresSafeArea())
                    .ignoresSafeArea(edges: .bottom)
                }
                // *** This is the key fix: controls VStack must fill the whole frame ***
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
            }
        }
        // Lives outside `if showControls`, so Esc still closes the player once the controls hide.
        .background {
            Button("Close Full Player") {
                withAnimation(.easeInOut(duration: 0.25)) { isShowing = false }
            }
            .keyboardShortcut(.escape, modifiers: [])
            .opacity(0)
            .accessibilityHidden(true)
        }
        // contentShape ensures hover events hit the full black background
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            guard case .active = phase else { return }
            revealControls()
        }
        .onAppear { scheduleHide() }
        .onDisappear {
            hideTask?.cancel()
            NSCursor.unhide()
        }
        .animation(.easeInOut(duration: 0.3), value: showControls)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        // The listening space stays dark in both appearances.
        .environment(\.colorScheme, .dark)
        .foregroundStyle(LuneColor.ink)
    }

    private func revealControls() {
        if !showControls {
            withAnimation(.easeIn(duration: 0.15)) { showControls = true }
        }
        scheduleHide()
    }

    private func scheduleHide() {
        hideTask?.cancel()
        let item = DispatchWorkItem {
            withAnimation(.easeOut(duration: 0.4)) { showControls = false }
            NSCursor.setHiddenUntilMouseMoves(true)
        }
        hideTask = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: item)
    }
}

// MARK: - Shared lyrics panel

/// Reads the playback position itself, so the views that show it don't re-render
/// every half second just to move the highlight.
struct LyricsPanelView: View {
    let lyrics: LyricsData
    /// Text size of a normal line; the current line is drawn larger.
    var baseSize: CGFloat = 15
    @Environment(PlayerEngine.self) private var player

    /// Index of the line being sung: the last line that has started. Lines are in time order.
    private var currentIndex: Int? {
        guard lyrics.isSynced else { return nil }
        let ms = Int(player.currentTime * 1000)
        var low = 0, high = lyrics.lines.count
        while low < high {
            let mid = (low + high) / 2
            if lyrics.lines[mid].startMs <= ms { low = mid + 1 } else { high = mid }
        }
        return low == 0 ? nil : low - 1
    }

    var body: some View {
        let current = currentIndex
        let currentID = current.map { lyrics.lines[$0].id }

        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: baseSize * 1.3) {
                    ForEach(lyrics.lines) { line in
                        if !line.text.isEmpty {
                            LyricRow(text: line.text, isCurrent: line.id == currentID, baseSize: baseSize)
                                .id(line.id)
                        }
                    }
                }
                .padding(.vertical, 60)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
            }
            .onAppear {
                // Opening the panel mid-song should land on the current line, not the top.
                if let currentID { proxy.scrollTo(currentID, anchor: .center) }
            }
            .onChange(of: current) { _, idx in
                guard let idx, idx < lyrics.lines.count else { return }
                withAnimation(.easeInOut(duration: 0.5)) {
                    proxy.scrollTo(lyrics.lines[idx].id, anchor: .center)
                }
            }
        }
    }
}

private struct LyricRow: View {
    let text: String
    let isCurrent: Bool
    let baseSize: CGFloat

    var body: some View {
        // The current line is larger, heavier and full contrast; no coloured stripe.
        Text(text)
            .font(LuneFont.archivo(isCurrent ? baseSize * 1.35 : baseSize, weight: isCurrent ? 800 : 400))
            .foregroundStyle(isCurrent ? LuneColor.ink : LuneColor.inkMuted.opacity(0.75))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            // Only the rows that actually change animate.
            .animation(.easeInOut(duration: 0.3), value: isCurrent)
    }
}

// MARK: - Full player play button

/// The full player's play button: white on the black stage, so it stays the brightest control.
struct FullPlayerPlayPauseButton: View {
    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library

    var body: some View {
        Button {
            if player.currentSong == nil {
                var songs = library.songs
                guard !songs.isEmpty else { return }
                songs.shuffle()
                player.play(songs: songs, startingAt: 0)
            } else {
                player.togglePlayPause()
            }
        } label: {
            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.black)
                .frame(width: 60, height: 60)
                .background(Color.white, in: RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(LuneBareButtonStyle())
        .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
    }
}
