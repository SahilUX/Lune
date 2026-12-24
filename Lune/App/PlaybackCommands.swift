import AppKit
import SwiftUI

struct PlaybackCommands: Commands {
    var body: some Commands {
        CommandMenu("Playback") {
            Button("Play / Pause") { PlayerEngine.shared.togglePlayPause() }
                .keyboardShortcut(" ", modifiers: [])

            Button("Next Track") { PlayerEngine.shared.skipForward() }
                .keyboardShortcut(.rightArrow, modifiers: .command)

            Button("Previous Track") { PlayerEngine.shared.skipBackward() }
                .keyboardShortcut(.leftArrow, modifiers: .command)

            Divider()

            Button("Volume Up") { PlayerEngine.shared.volume = min(1, PlayerEngine.shared.volume + 0.1) }
                .keyboardShortcut(.upArrow, modifiers: .command)

            Button("Volume Down") { PlayerEngine.shared.volume = max(0, PlayerEngine.shared.volume - 0.1) }
                .keyboardShortcut(.downArrow, modifiers: .command)

            Divider()

            Button("Star Current Track") { PlayerEngine.shared.starCurrentTrack() }
                .keyboardShortcut("d", modifiers: .command)
        }
    }
}

/// Adds the playing song and its transport to the Dock icon's menu.
@MainActor
final class LuneAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let player = PlayerEngine.shared
        guard let song = player.currentSong else { return nil }
        let menu = NSMenu()
        menu.autoenablesItems = false
        let title = NSMenuItem(title: "\(song.title) · \(song.artist)", action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(item(player.isPlaying ? "Pause" : "Play", #selector(togglePlayPause)))
        menu.addItem(item("Next Track", #selector(nextTrack)))
        menu.addItem(item("Previous Track", #selector(previousTrack)))
        return menu
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func togglePlayPause() { PlayerEngine.shared.togglePlayPause() }
    @objc private func nextTrack() { PlayerEngine.shared.skipForward() }
    @objc private func previousTrack() { PlayerEngine.shared.skipBackward() }
}
