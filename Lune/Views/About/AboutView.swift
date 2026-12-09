import AppKit
import SwiftUI

/// Identifier of the About Lune window scene declared in `LuneApp`.
enum AboutWindow {
    static let id = "about"
}

/// Replaces the standard About item in the Lune app menu with the About Lune window.
struct AboutCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Lune") { openWindow(id: AboutWindow.id) }
        }
    }
}

private enum AboutLink {
    static let creator = URL(string: "https://sahilsaleem.com")!
    static let privacy = URL(string: "https://sahilsaleem.com/apps/lune/privacy")!
    static let feedback = URL(string: "mailto:support@sahilsaleem.com?subject=Lune%20feedback")!
    static let github = URL(string: "https://github.com/SahilUX/Lune")!
    static let licence = URL(string: "https://github.com/SahilUX/Lune/blob/main/LICENSE")!
}

private extension Color {
    /// White in light appearance, #111111 in dark.
    static let aboutGround = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 17 / 255, green: 17 / 255, blue: 17 / 255, alpha: 1)
            : .white
    })
}

/// Black fill and white text in both appearances. In dark mode a hairline keeps the
/// black fill visible against the #111111 ground.
private struct AboutPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(Color.black.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct AboutView: View {
    @State private var showsLicences = false

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    private var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if showsLicences {
                    licences
                } else {
                    about
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Button("Close") { closeWindow() }
                .buttonStyle(AboutPrimaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close About Lune")
        }
        .padding(28)
        .frame(width: 440, height: 480)
        .background(Color.aboutGround)
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                Text("Lune")
                    .font(.system(size: 30, weight: .bold))
            }
            .accessibilityElement(children: .combine)

            Text("Version \(version) · Build \(build)")
                .foregroundStyle(.secondary)
                .accessibilityLabel("Version \(version), build \(build)")

            Text("A macOS music player for Navidrome and Subsonic servers, with Last.fm scrobbling.")
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 12) {
                aboutLink("Made by Sahil Saleem", destination: AboutLink.creator, hint: "Opens sahilsaleem.com in your browser")
                aboutLink("Privacy policy", destination: AboutLink.privacy, hint: "Opens the privacy policy in your browser")
                aboutLink("Send feedback", destination: AboutLink.feedback, hint: "Opens an email to support")
                Button("Open-source licences") { showsLicences = true }
                    .buttonStyle(.plain)
                    .underline()
                aboutLink("GitHub ↗", destination: AboutLink.github, label: "Lune on GitHub", hint: "Opens GitHub in your browser")
            }
            .padding(.top, 6)
        }
    }

    private var licences: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button {
                showsLicences = false
            } label: {
                Label("Back", systemImage: "chevron.left")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to About Lune")

            Text("Open-source licences")
                .font(.system(size: 22, weight: .bold))
                .accessibilityAddTraits(.isHeader)

            Text("Lune is free software, licensed under the GNU General Public License, version 3. You may use, study, change and share it, and anything you distribute that includes it must stay under the same licence with its source.")
                .fixedSize(horizontal: false, vertical: true)

            Text("Lune comes with no warranty, to the extent permitted by law.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            aboutLink("Lune licence ↗", destination: AboutLink.licence, label: "Lune licence on GitHub", hint: "Opens the full licence text in your browser")

            Text("Lune has no third-party app dependencies.")
                .foregroundStyle(.secondary)
        }
    }

    private func aboutLink(_ title: String, destination: URL, label: String? = nil, hint: String) -> some View {
        Link(title, destination: destination)
            .underline()
            .foregroundStyle(.primary)
            .accessibilityLabel(label ?? title)
            .accessibilityHint(hint)
    }

    private func closeWindow() {
        NSApp.keyWindow?.performClose(nil)
    }
}
