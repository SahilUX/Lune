import SwiftUI

/// The menu bar popover: track, artist, seek and transport. Not a second library.
struct MenuBarPlayerView: View {
    @Environment(PlayerEngine.self) private var player

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                AsyncArtwork(coverArtId: player.currentSong?.coverArtId, size: 120)
                    .frame(width: 52, height: 52)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(player.currentSong?.title ?? "Not playing")
                        .font(LuneFont.name)
                        .foregroundStyle(LuneColor.ink)
                        .lineLimit(1)
                    Text(player.currentSong?.artist ?? "Choose a song in Lune")
                        .font(LuneFont.detail)
                        .foregroundStyle(LuneColor.inkMuted)
                        .lineLimit(1)
                }
            }

            SeekBar()

            HStack(spacing: 8) {
                Spacer()
                SkipBackButton()
                PlayPauseButton(size: 48)
                SkipForwardButton()
                Spacer()
            }
        }
        .padding(16)
        .frame(width: 290)
        .background(LuneColor.ground)
    }
}
