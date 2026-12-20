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
                LunePageHeader(title: "Queue", size: LuneFont.sheetTitle)
                    .padding(.horizontal, 24)
                    .padding(.top, 22)
                LuneMessageView(
                    title: "Nothing queued",
                    message: "Play an album or playlist, or choose Add to Queue on any song.",
                    systemImage: "list.bullet")
                .padding(.horizontal, 24)
                Spacer(minLength: 0)
            } else {
                LunePageHeader(title: "Queue", subtitle: subtitle, size: LuneFont.sheetTitle)
                    .padding(.horizontal, 24)
                    .padding(.top, 22)
                    .padding(.bottom, 8)

                List {
                    ForEach(Array(player.queue.enumerated()), id: \.offset) { index, song in
                        QueueRow(song: song, index: index, isCurrent: index == player.currentIndex,
                                 isPlaying: player.isPlaying)
                            .listRowBackground(
                                RoundedRectangle(cornerRadius: LuneMetric.radiusPanel, style: .continuous)
                                    .fill(index == player.currentIndex ? LuneColor.fill : Color.clear)
                                    .padding(.horizontal, 8))
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 0, trailing: 24))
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
                    .onMove { offsets, destination in
                        let order = player.queue.map(\.id)
                        player.move(fromOffsets: offsets, toOffset: destination)
                        // A row dropped back where it started moved nothing.
                        if player.queue.map(\.id) != order { Haptics.drop() }
                    }
                    .onDelete { player.remove(at: $0) }

                    // Destructive, alone at the end of the content, and confirmed. It only
                    // removes songs from the queue; nothing is deleted from the library.
                    LuneDestructiveButton(title: "Clear the queue",
                                          systemImage: "minus.circle",
                                          confirmTitle: "Clear the queue?",
                                          message: "This removes every song from the queue and stops playback.") {
                        player.clearQueue()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 32)
                    .padding(.bottom, 8)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 0, trailing: 24))
                    .moveDisabled(true)
                    .deleteDisabled(true)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }

            // The 1f.5 dock, on the sheet's `raised` rather than `ground`.
            Button("Done") { dismiss() }
                .buttonStyle(LunePrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .frame(maxWidth: LuneMetric.buttonMaxWidth)
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
        }
        .frame(width: 440, height: 600)
        .background(LuneColor.raised)
    }
}

private struct QueueRow: View {
    let song: Song
    let index: Int
    let isCurrent: Bool
    let isPlaying: Bool

    var body: some View {
        HStack(spacing: 14) {
            LuneRowContent(name: song.title, detail: song.artist, value: song.formattedDuration, accessory: .none) {
            if isCurrent {
                Image(systemName: "waveform")
                    .symbolEffect(.variableColor.iterative, isActive: isPlaying)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(LuneColor.ink)
                    .frame(width: 40, height: 40)
                    .background(LuneColor.ground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityLabel("Now playing")
            } else {
                AsyncArtwork(coverArtId: song.coverArtId, size: 100, cornerRadius: 12)
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)
            }
            }
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(LuneColor.inkMuted)
                .frame(width: 24)
                .accessibilityLabel("Drag to reorder")
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}
