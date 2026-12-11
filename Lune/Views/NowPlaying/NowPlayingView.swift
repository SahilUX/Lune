import SwiftUI
import AppKit

/// The expanded player: the artwork leads, black and white controls, one filled Play.
struct NowPlayingView: View {
    @Binding var isShowing: Bool
    var openFullPlayer: () -> Void = {}
    @Environment(PlayerEngine.self) private var player

    @State private var showLyrics = false
    @State private var useRecord = false

    private var song: Song? { player.currentSong }
    private var lyrics: LyricsData? { player.currentLyrics }

    var body: some View {
        VStack(spacing: 0) {
            // Top: Back on the left, full screen on the right.
            HStack {
                Button {
                    withAnimation(.easeOut(duration: 0.25)) { isShowing = false }
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .buttonStyle(LunePlainButtonStyle())
                .keyboardShortcut(.escape, modifiers: [])
                .help("Back to the library (Esc)")

                Spacer()

                Button {
                    withAnimation(.easeOut(duration: 0.25)) { openFullPlayer() }
                } label: {
                    Label("Full screen", systemImage: "arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(LunePlainButtonStyle())
                .help("Full player (F)")
            }
            .padding(.horizontal, 36)
            .padding(.top, 22)

            GeometryReader { geo in
                let side = min(geo.size.height - 20, geo.size.width * (showLyrics ? 0.32 : 0.42), 420)
                HStack(alignment: .center, spacing: 40) {
                    Group {
                        if useRecord {
                            RecordView(coverArtId: song?.coverArtId, isPlaying: player.isPlaying, size: side)
                        } else {
                            AsyncArtwork(coverArtId: song?.coverArtId, size: 800, cornerRadius: LuneMetric.radiusControl)
                                .frame(width: side, height: side)
                        }
                    }
                    .animation(.easeInOut(duration: 0.3), value: useRecord)
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 12) {
                        Text(song?.title ?? "Not playing")
                            .font(LuneFont.display)
                            .lineLimit(3)
                            .accessibilityAddTraits(.isHeader)
                        if let song {
                            Text("\(song.artist) · \(song.album)")
                                .font(LuneFont.title)
                                .foregroundStyle(LuneColor.inkMuted)
                            AudioFormatBadge(song: song)
                        }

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
                            .help(showLyrics ? "Hide lyrics" : "Show lyrics")
                        }
                        .padding(.top, 12)
                    }
                    .frame(maxWidth: showLyrics ? 300 : 420, alignment: .leading)

                    if showLyrics {
                        Group {
                            if let lyrics, !lyrics.isEmpty {
                                LyricsPanelView(lyrics: lyrics, baseSize: 17)
                            } else {
                                NoLyricsView(isLoading: lyrics == nil)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 20)

            // Bottom: seek, transport, volume.
            VStack(spacing: 14) {
                SeekBar()
                HStack {
                    VolumeSlider().frame(width: 160)
                    Spacer()
                    HStack(spacing: 18) {
                        ShuffleButton()
                        SkipBackButton()
                        PlayPauseButton(size: 52)
                        SkipForwardButton()
                        RepeatButton()
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        if let song {
                            HeartButton(song: song).id(song.id).frame(width: 28, height: 28)
                        }
                        Button {
                            let hidesMain = UserDefaults.standard.bool(forKey: "pipHidesMainWindow")
                            PiPWindowController.shared.open(hidingMainWindow: hidesMain)
                        } label: {
                            Image(systemName: "pip.enter")
                        }
                        .buttonStyle(LuneIconButtonStyle())
                        .help("Picture in Picture")
                        .accessibilityLabel("Picture in Picture")
                    }
                    .frame(width: 160, alignment: .trailing)
                }
            }
            .padding(.horizontal, 36)
            .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LuneColor.ground)
        #if DEBUG
        .onAppear {
            useRecord = SnapshotState.current == .record
            showLyrics = SnapshotState.current == .lyrics || SnapshotState.current == .noLyrics
        }
        #endif
    }
}

/// Shown when a song has no lyrics. Lune never makes lyrics up.
struct NoLyricsView: View {
    var isLoading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isLoading ? "Looking for lyrics" : "No lyrics for this song")
                .font(LuneFont.section)
            Text(isLoading ? "One moment." : "Your server has no lyrics for it.")
                .font(LuneFont.body)
                .foregroundStyle(LuneColor.inkMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// The file and stream format, as one plain line.
struct AudioFormatBadge: View {
    let song: Song

    private var originalFormat: String { (song.suffix ?? "?").uppercased() }
    private var streamFormat: String { (song.transcodedSuffix ?? song.suffix ?? "?").uppercased() }
    private var isTranscoded: Bool { song.transcodedSuffix != nil && song.transcodedSuffix != song.suffix }

    private var text: String {
        var parts = [isTranscoded ? "\(originalFormat) to \(streamFormat)" : originalFormat]
        if let br = song.bitRate { parts.append("\(br.formatted()) kbps") }
        if let bytes = song.size { parts.append(String(format: "%.1f MB", Double(bytes) / 1_048_576)) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Text(text)
            .font(LuneFont.meta)
            .foregroundStyle(LuneColor.inkMuted)
            .monospacedDigit()
    }
}

// MARK: - Picture-in-Picture Window

@MainActor
final class PiPWindowController {
    static let shared = PiPWindowController()

    private var panel: NSPanel?
    private var hostingController: NSViewController?
    /// Set only when this controller hid the main window, so closing restores just that.
    private var hidMainWindow = false

    func open(hidingMainWindow: Bool) {
        if let existingPanel = panel {
            existingPanel.makeKeyAndOrderFront(nil)
            return
        }

        let panel = NSPanel(
            contentRect: NSRect(x: 100, y: 100, width: 300, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let content = PiPContentView(onClose: { [weak self] in
            self?.close()
        })

        let hostingController = NSHostingController(rootView: content
            .environment(PlayerEngine.shared)
            .environment(LibraryStore.shared))
        panel.contentView = hostingController.view

        panel.orderFrontRegardless()

        self.panel = panel
        self.hostingController = hostingController

        if hidingMainWindow, let main = MainWindow.shared.window {
            main.orderOut(nil)
            hidMainWindow = true
        }
    }

    func close() {
        panel?.close()
        panel = nil
        hostingController = nil

        if hidMainWindow {
            hidMainWindow = false
            MainWindow.shared.window?.makeKeyAndOrderFront(nil)
        }
    }
}

struct PiPContentView: View {
    let onClose: () -> Void
    @Environment(PlayerEngine.self) private var player

    var body: some View {
        HStack(spacing: 12) {
            AsyncArtwork(coverArtId: player.currentSong?.coverArtId, size: 160)
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.currentSong?.title ?? "Not playing")
                        .font(LuneFont.bodyStrong)
                        .lineLimit(1)
                    Text(player.currentSong?.artist ?? "")
                        .font(LuneFont.meta)
                        .foregroundStyle(LuneColor.inkMuted)
                        .lineLimit(1)
                }

                HStack(spacing: 8) {
                    Button { player.skipBackward() } label: { Image(systemName: "backward.fill") }
                        .buttonStyle(LuneIconButtonStyle(size: 24))
                        .accessibilityLabel("Previous")
                    PlayPauseButton(size: 28)
                    Button { player.skipForward() } label: { Image(systemName: "forward.fill") }
                        .buttonStyle(LuneIconButtonStyle(size: 24))
                        .accessibilityLabel("Next")
                }
                .font(.system(size: 11))
            }

            Spacer(minLength: 0)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
            }
            .buttonStyle(LuneIconButtonStyle(size: 22))
            .accessibilityLabel("Close picture in picture")
        }
        .padding(12)
        .frame(width: 300, height: 100)
        .background(LuneColor.ground, in: RoundedRectangle(cornerRadius: LuneMetric.radiusPanel, style: .continuous))
        .luneWindowStyle()
    }
}
