import SwiftUI

struct NowPlayingBar: View {
    @Binding var showNowPlaying: Bool
    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @State private var showQueue = false

    private var lyricsSnippet: String? {
        player.currentLyrics?.snippet(at: player.currentTime)
    }

    private var secondLine: String {
        guard let song = player.currentSong else { return "Choose a song, or press Play to shuffle everything." }
        return "\(song.artist) · \(song.album)"
    }

    var body: some View {
        HStack(spacing: 16) {
            // Left: artwork + track info
            Button {
                guard player.currentSong != nil else { return }
                withAnimation(.easeOut(duration: 0.3)) { showNowPlaying = true }
            } label: {
                HStack(spacing: 12) {
                    AsyncArtwork(coverArtId: player.currentSong?.coverArtId, size: 120)
                        .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(player.currentSong?.title ?? "Not playing")
                            .font(LuneFont.bodyStrong)
                            .foregroundStyle(LuneColor.ink)
                            .lineLimit(1)
                        Text(lyricsSnippet ?? secondLine)
                            .font(LuneFont.meta)
                            .foregroundStyle(LuneColor.inkMuted)
                            .lineLimit(2)
                            .animation(.easeInOut(duration: 0.3), value: lyricsSnippet)
                    }
                    .frame(width: 190, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(LuneBareButtonStyle())
            .disabled(player.currentSong == nil)
            .accessibilityLabel(player.currentSong.map { "Now playing: \($0.title) by \($0.artist)" } ?? "Not playing")
            .accessibilityHint(player.currentSong == nil ? "" : "Opens the expanded player")

            // Center: controls + seek
            VStack(spacing: 6) {
                HStack(spacing: 14) {
                    ShuffleButton()
                    SkipBackButton()
                    PlayPauseButton()
                    SkipForwardButton()
                    RepeatButton()
                }
                SeekBar().frame(maxWidth: 360)
            }
            .frame(maxWidth: .infinity)

            // Right: volume + heart + queue + pip + expanded
            HStack(spacing: 6) {
                VolumeSlider().frame(width: 130)

                if let song = player.currentSong {
                    HeartButton(song: song)
                        .id(song.id)
                        .frame(width: 28, height: 28)
                }

                Button { showQueue.toggle() } label: {
                    Image(systemName: "list.bullet")
                }
                .buttonStyle(LuneIconButtonStyle(isActive: showQueue))
                .keyboardShortcut("u", modifiers: .command)
                .help("Queue")
                .accessibilityLabel("Queue")

                Button {
                    let hidesMain = UserDefaults.standard.bool(forKey: "pipHidesMainWindow")
                    PiPWindowController.shared.open(hidingMainWindow: hidesMain)
                } label: {
                    Image(systemName: "pip.enter")
                }
                .buttonStyle(LuneIconButtonStyle())
                .help("Picture in Picture")
                .accessibilityLabel("Picture in Picture")

                Button {
                    withAnimation(.easeOut(duration: 0.3)) { showNowPlaying = true }
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(LuneIconButtonStyle())
                .disabled(player.currentSong == nil)
                .help("Expanded Player")
                .accessibilityLabel("Expanded player")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 76)
        .background(LuneColor.fill, in: RoundedRectangle(cornerRadius: LuneMetric.radiusPanel, style: .continuous))
        .sheet(isPresented: $showQueue) { QueueView().luneWindowStyle() }
        #if DEBUG
        .task {
            if let s = SnapshotState.current, s == .queue || s == .queueEmpty {
                try? await Task.sleep(for: .milliseconds(300))
                showQueue = true
            }
        }
        #endif
    }
}

// MARK: - Shared controls

struct SeekBar: View {
    @Environment(PlayerEngine.self) private var player
    @State private var isDragging = false
    @State private var dragValue: Double = 0

    var body: some View {
        // Sample AVPlayer every frame while playing so the thumb glides instead of
        // jumping on the engine's 0.5s time-observer ticks.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !player.isPlaying || isDragging)) { _ in
            let position = isDragging ? dragValue : player.livePosition()
            HStack(spacing: 8) {
                Text(format(position))
                    .font(LuneFont.meta).foregroundStyle(LuneColor.inkMuted)
                    .monospacedDigit().frame(width: 38, alignment: .trailing)

                // One binding for the whole gesture. Swapping bindings when the drag
                // starts (or re-creating one every TimelineView frame) makes the slider
                // lose the drag, so the thumb snaps back to the playback position.
                Slider(
                    value: Binding(
                        get: { isDragging ? dragValue : position },
                        set: { newValue in
                            dragValue = newValue
                            // A change outside a drag (keyboard, accessibility) seeks right away.
                            if !isDragging { player.seek(to: newValue) }
                        }
                    ),
                    in: 0...(max(player.duration, 1))
                ) { editing in
                    if editing { dragValue = player.livePosition() }
                    isDragging = editing
                    if !editing { player.seek(to: dragValue) }
                }
                .controlSize(.small)
                .accessibilityLabel("Position")
                .accessibilityValue("\(format(position)) of \(format(player.duration))")

                Text(format(player.duration))
                    .font(LuneFont.meta).foregroundStyle(LuneColor.inkMuted)
                    .monospacedDigit().frame(width: 38, alignment: .leading)
            }
        }
    }

    private func format(_ t: Double) -> String {
        guard t.isFinite else { return "0:00" }
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct VolumeSlider: View {
    @Environment(PlayerEngine.self) private var player
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "speaker.fill").font(.system(size: 10)).foregroundStyle(LuneColor.inkMuted)
                .accessibilityHidden(true)
            Slider(value: Binding(
                get: { Double(player.volume) },
                set: { player.volume = Float($0) }
            ), in: 0...1)
            .controlSize(.small)
            .accessibilityLabel("Volume")
            Image(systemName: "speaker.wave.3.fill").font(.system(size: 10)).foregroundStyle(LuneColor.inkMuted)
                .accessibilityHidden(true)
        }
    }
}

struct ShuffleButton: View {
    @Environment(PlayerEngine.self) private var player

    var body: some View {
        Button {
            player.isShuffling.toggle()
            if player.isShuffling { player.shuffle() }
        } label: {
            Image(systemName: "shuffle")
        }
        .buttonStyle(LuneIconButtonStyle(isActive: player.isShuffling))
        .help("Shuffle")
        .accessibilityLabel("Shuffle")
        .accessibilityValue(player.isShuffling ? "On" : "Off")
    }
}

struct RepeatButton: View {
    @Environment(PlayerEngine.self) private var player

    var body: some View {
        Button {
            player.repeatMode = switch player.repeatMode {
            case .none: .all
            case .all: .one
            case .one: .none
            }
        } label: {
            Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
        }
        .buttonStyle(LuneIconButtonStyle(isActive: player.repeatMode != .none))
        .help("Repeat")
        .accessibilityLabel("Repeat")
        .accessibilityValue(repeatDescription)
    }

    private var repeatDescription: String {
        switch player.repeatMode {
        case .none: "Off"
        case .all: "All"
        case .one: "One"
        }
    }
}

struct SkipBackButton: View {
    @Environment(PlayerEngine.self) private var player

    var body: some View {
        Button { player.skipBackward() } label: {
            Image(systemName: "backward.fill")
        }
        .buttonStyle(LuneIconButtonStyle())
        .disabled(player.currentSong == nil)
        .accessibilityLabel("Previous")
    }
}

/// Play and pause: the filled square in the middle of the transport.
struct PlayPauseButton: View {
    var size: CGFloat = 40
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
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(LuneColor.onPrimary)
                .frame(width: size, height: size)
                .background(LuneColor.primaryFill, in: RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous)
                        .strokeBorder(LuneColor.ink.opacity(0.25), lineWidth: 1)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(LuneBareButtonStyle())
        .keyboardShortcut(" ", modifiers: [])
        .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
    }
}

struct SkipForwardButton: View {
    @Environment(PlayerEngine.self) private var player

    var body: some View {
        Button { player.skipForward() } label: {
            Image(systemName: "forward.fill")
        }
        .buttonStyle(LuneIconButtonStyle())
        .disabled(player.currentSong == nil)
        .accessibilityLabel("Next")
    }
}
