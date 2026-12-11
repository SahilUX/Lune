import SwiftUI

/// The play queue, in a sheet. Rows reorder by dragging their handles; Done stays in the footer.
struct QueueView: View {
    @Environment(PlayerEngine.self) private var player
    @Environment(\.dismiss) private var dismiss

    private var subtitle: String {
        let count = player.queue.count
        let minutes = player.queue.reduce(0) { $0 + $1.duration } / 60
        return count == 1 ? "1 song · \(minutes) min" : "\(count) songs · \(minutes) min"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if player.queue.isEmpty {
                LunePageHeader(title: "Queue", size: LuneFont.heading)
                    .padding(.horizontal, 24)
                    .padding(.top, 22)
                LuneMessageView(
                    title: "Nothing queued",
                    message: "Play an album or playlist, or choose Add to Queue on any song.",
                    systemImage: "list.bullet")
                .padding(.horizontal, 24)
                Spacer(minLength: 0)
            } else {
                LunePageHeader(title: "Queue", subtitle: subtitle, size: LuneFont.heading)
                    .padding(.horizontal, 24)
                    .padding(.top, 22)
                    .padding(.bottom, 8)

                List {
                    ForEach(Array(player.queue.enumerated()), id: \.offset) { index, song in
                        QueueRow(song: song, index: index, isCurrent: index == player.currentIndex,
                                 isPlaying: player.isPlaying)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .contentShape(Rectangle())
                            .contextMenu {
                                Button("Play Now") { player.play(songs: player.queue, startingAt: index) }
                                Button("Remove from Queue", role: .destructive) {
                                    player.remove(at: IndexSet(integer: index))
                                }
                            }
                            .onTapGesture(count: 1) {
                                player.play(songs: player.queue, startingAt: index)
                            }
                    }
                    .onMove { player.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { player.remove(at: $0) }

                    // Destructive, alone at the bottom of the list, and confirmed.
                    HStack {
                        LuneDestructiveButton(title: "Clear queue",
                                              confirmTitle: "Clear the queue?",
                                              message: "This removes every song from the queue and stops playback.") {
                            player.clearQueue()
                        }
                        Spacer()
                    }
                    .padding(.top, 18)
                    .padding(.bottom, 8)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .moveDisabled(true)
                    .deleteDisabled(true)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }

            LuneFooter {
                Button("Done") { dismiss() }
                    .buttonStyle(LunePrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .frame(width: 440, height: 600)
        .background(LuneColor.ground)
    }
}

private struct QueueRow: View {
    let song: Song
    let index: Int
    let isCurrent: Bool
    let isPlaying: Bool

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if isCurrent {
                    Image(systemName: "waveform")
                        .symbolEffect(.variableColor.iterative, isActive: isPlaying)
                        .foregroundStyle(LuneColor.ink)
                        .accessibilityLabel("Now playing")
                } else {
                    Text("\(index + 1)")
                        .foregroundStyle(LuneColor.inkMuted)
                        .monospacedDigit()
                }
            }
            .font(LuneFont.meta)
            .frame(width: 22, alignment: .trailing)

            AsyncArtwork(coverArtId: song.coverArtId, size: 100)
                .frame(width: 38, height: 38)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(isCurrent ? LuneFont.bodyStrong : LuneFont.body)
                    .lineLimit(1)
                Text(song.artist)
                    .font(LuneFont.meta)
                    .foregroundStyle(LuneColor.inkMuted)
                    .lineLimit(1)
            }

            Spacer()

            Text(song.formattedDuration)
                .font(LuneFont.meta)
                .foregroundStyle(LuneColor.inkMuted)
                .monospacedDigit()

            Image(systemName: "line.3.horizontal")
                .foregroundStyle(LuneColor.inkMuted)
                .frame(width: 20)
                .accessibilityLabel("Drag to reorder")
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}
