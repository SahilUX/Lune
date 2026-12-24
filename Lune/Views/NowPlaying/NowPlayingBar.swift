import AppKit
import SwiftUI

struct NowPlayingBar: View {
    @Binding var showNowPlaying: Bool
    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @State private var showQueue = false

    private var lyricsSnippet: String? {
        if player.playbackFailed { return nil }
        return player.currentLyrics?.snippet(at: player.currentTime)
    }

    private var secondLine: String {
        guard let song = player.currentSong else { return "Choose a song, or press Play to shuffle everything." }
        if player.playbackFailed { return "Couldn't play this song. Press Play to try again." }
        return "\(song.artist) · \(song.album)"
    }

    private var accessibilityTitle: String {
        guard let song = player.currentSong else { return "Not playing" }
        return player.playbackFailed
            ? "Couldn't play \(song.title) by \(song.artist)"
            : "Now playing: \(song.title) by \(song.artist)"
    }

    var body: some View {
        HStack(spacing: 12) {
            // Left: artwork + track info
            Button {
                guard player.currentSong != nil else { return }
                withAnimation(.easeOut(duration: 0.3)) { showNowPlaying = true }
            } label: {
                HStack(spacing: 12) {
                    AsyncArtwork(coverArtId: player.currentSong?.coverArtId, size: 120)
                        .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(player.currentSong?.title ?? "Not playing")
                            .font(LuneFont.name)
                            .foregroundStyle(LuneColor.ink)
                            .lineLimit(1)
                        Text(lyricsSnippet ?? secondLine)
                            .font(LuneFont.detail)
                            .foregroundStyle(LuneColor.inkMuted)
                            .lineLimit(1)
                            .animation(.easeInOut(duration: 0.3), value: lyricsSnippet)
                    }
                    .frame(minWidth: 150, maxWidth: 220, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(LuneBareButtonStyle())
            .disabled(player.currentSong == nil)
            .accessibilityLabel(accessibilityTitle)
            .accessibilityHint(player.currentSong == nil ? "" : "Opens the expanded player")
            .layoutPriority(0)

            // Center: controls + seek
            VStack(spacing: 2) {
                HStack(spacing: 0) {
                    ShuffleButton()
                    SkipBackButton()
                    PlayPauseButton()
                    SkipForwardButton()
                    RepeatButton()
                }
                SeekBar().frame(maxWidth: 360)
            }
            .frame(maxWidth: .infinity)
            .layoutPriority(1)

            // Right: volume + heart + queue + pip + expanded. The volume gives way first.
            ViewThatFits(in: .horizontal) {
                rightControls(showsVolume: true)
                rightControls(showsVolume: false)
            }
            .layoutPriority(2)
        }
        .padding(.horizontal, 14)
        .frame(height: 88)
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

    private func rightControls(showsVolume: Bool) -> some View {
        HStack(spacing: 0) {
            if showsVolume {
                VolumeSlider().frame(width: 110).padding(.trailing, 8)
            }

            if let song = player.currentSong {
                HeartButton(song: song)
                    .id(song.id)
                    .frame(width: 44, height: 44)
            }

            Button { showQueue.toggle() } label: {
                Image(systemName: "list.bullet")
            }
            .buttonStyle(LuneIconButtonStyle(size: 44, isActive: showQueue))
            .keyboardShortcut("u", modifiers: .command)
            .help("Queue")
            .accessibilityLabel("Queue")

            Button {
                let hidesMain = UserDefaults.standard.bool(forKey: "pipHidesMainWindow")
                PiPWindowController.shared.open(hidingMainWindow: hidesMain)
            } label: {
                Image(systemName: "pip.enter")
            }
            .buttonStyle(LuneIconButtonStyle(size: 44))
            .help("Picture in Picture")
            .accessibilityLabel("Picture in Picture")

            Button {
                withAnimation(.easeOut(duration: 0.3)) { showNowPlaying = true }
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
            .buttonStyle(LuneIconButtonStyle(size: 44))
            .disabled(player.currentSong == nil)
            .help("Expanded Player")
            .accessibilityLabel("Expanded player")
        }
    }
}

// MARK: - Shared controls

/// A media slider drawn from the tokens: `fillStrong` track, `ink` played part and thumb. No
/// accent here (the accent is for loading progress). Drag, click, arrow keys and the
/// accessibility adjust actions all work.
struct LuneMediaSlider: View {
    /// What VoiceOver reads as the value; a percentage when nil.
    var valueDescription: String? = nil
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var onEditingChanged: (Bool) -> Void = { _ in }
    @Environment(\.isEnabled) private var isEnabled
    @FocusState private var isFocused: Bool
    @Environment(\.showsFocusSpecimen) private var specimen
    @State private var isDragging = false

    private let trackHeight: CGFloat = 4
    private let thumb: CGFloat = 12

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return min(max((value - range.lowerBound) / span, 0), 1)
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let x = fraction * width
            ZStack(alignment: .leading) {
                Capsule().fill(LuneColor.fillStrong).frame(height: trackHeight)
                Capsule().fill(LuneColor.ink).frame(width: max(x, 0), height: trackHeight)
                Circle().fill(LuneColor.ink)
                    .frame(width: thumb, height: thumb)
                    .offset(x: min(max(x - thumb / 2, 0), max(width - thumb, 0)))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !isDragging {
                            isDragging = true
                            onEditingChanged(true)
                        }
                        set(fraction: width > 0 ? drag.location.x / width : 0)
                    }
                    .onEnded { _ in
                        isDragging = false
                        onEditingChanged(false)
                    }
            )
        }
        .frame(height: 24)
        .opacity(isEnabled ? 1 : 0.4)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        // A click also focuses the slider; the ring is for keyboard navigation only (1f.0).
        .overlay { LuneFocusRing(radius: 6, isFocused: (isFocused && NSApp.isFullKeyboardAccessEnabled) || specimen) }
        .onMoveCommand { direction in
            switch direction {
            case .left, .down: nudge(-1)
            case .right, .up: nudge(1)
            default: break
            }
        }
        .accessibilityElement()
        .accessibilityValue(valueDescription.map { Text($0) } ?? Text(Int((fraction * 100).rounded()), format: .percent.scale(1)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: nudge(1)
            case .decrement: nudge(-1)
            @unknown default: break
            }
        }
    }

    private func set(fraction: Double) {
        let f = min(max(fraction, 0), 1)
        value = range.lowerBound + f * (range.upperBound - range.lowerBound)
    }

    private func nudge(_ steps: Double) {
        let span = range.upperBound - range.lowerBound
        value = min(max(value + steps * span / 20, range.lowerBound), range.upperBound)
    }
}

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
                    .font(LuneFont.detail).foregroundStyle(LuneColor.inkMuted)
                    .monospacedDigit().frame(width: 40, alignment: .trailing)

                // One binding for the whole gesture. Swapping bindings when the drag
                // starts (or re-creating one every TimelineView frame) makes the slider
                // lose the drag, so the thumb snaps back to the playback position.
                LuneMediaSlider(
                    valueDescription: "\(format(position)) of \(format(player.duration))",
                    value: Binding(
                        get: { isDragging ? dragValue : position },
                        set: { newValue in
                            dragValue = newValue
                            // A change outside a drag (keyboard, accessibility) seeks right away.
                            if !isDragging { player.seek(to: newValue) }
                        }
                    ),
                    range: 0...(max(player.duration, 1))
                ) { editing in
                    if editing { dragValue = player.livePosition() }
                    isDragging = editing
                    if !editing { player.seek(to: dragValue) }
                }
                .accessibilityLabel("Position")

                Text(format(player.duration))
                    .font(LuneFont.detail).foregroundStyle(LuneColor.inkMuted)
                    .monospacedDigit().frame(width: 40, alignment: .leading)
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
            LuneMediaSlider(value: Binding(
                get: { Double(player.volume) },
                set: { player.volume = Float($0) }
            ), range: 0...1)
            .accessibilityLabel("Volume")
            Image(systemName: "speaker.wave.3.fill").font(.system(size: 10)).foregroundStyle(LuneColor.inkMuted)
                .accessibilityHidden(true)
        }
    }
}

/// The small accent dot under a transport icon that is switched on (shuffle, repeat).
private struct OnDot: ViewModifier {
    let isOn: Bool
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            Circle().fill(LuneColor.accent).frame(width: 5, height: 5)
                .padding(.bottom, 5)
                .opacity(isOn ? 1 : 0)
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
        .buttonStyle(LuneIconButtonStyle(size: 44))
        .modifier(OnDot(isOn: player.isShuffling))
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
        .buttonStyle(LuneIconButtonStyle(size: 44))
        .modifier(OnDot(isOn: player.repeatMode != .none))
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
    var size: CGFloat = 44
    @Environment(PlayerEngine.self) private var player

    var body: some View {
        Button { player.skipBackward() } label: {
            Image(systemName: "backward.fill")
        }
        .buttonStyle(LuneIconButtonStyle(size: size))
        .disabled(player.currentSong == nil)
        .accessibilityLabel("Previous")
    }
}

/// Play and pause: the one filled control on a player, a circle in `primaryFill`.
struct PlayPauseButton: View {
    var size: CGFloat = 44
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
                .background(LuneColor.primaryFill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(LuneBareButtonStyle(radius: size / 2))
        .keyboardShortcut(" ", modifiers: [])
        .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
    }
}

struct SkipForwardButton: View {
    var size: CGFloat = 44
    @Environment(PlayerEngine.self) private var player

    var body: some View {
        Button { player.skipForward() } label: {
            Image(systemName: "forward.fill")
        }
        .buttonStyle(LuneIconButtonStyle(size: size))
        .disabled(player.currentSong == nil)
        .accessibilityLabel("Next")
    }
}
