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
    static let archivo = URL(string: "https://openfontlicense.org")!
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
                .buttonStyle(LunePrimaryButtonStyle(fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close About Lune")
        }
        .padding(28)
        .frame(width: 440, height: 480)
        .background(LuneColor.ground)
        #if DEBUG
        .onAppear { showsLicences = SnapshotState.current == .licences }
        #endif
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                Text("Lune")
                    .font(LuneFont.display)
            }
            .accessibilityElement(children: .combine)

            Text("Version \(version) · Build \(build)")
                .font(LuneFont.meta)
                .foregroundStyle(LuneColor.inkMuted)
                .accessibilityLabel("Version \(version), build \(build)")

            Text("A macOS music player for Navidrome and Subsonic servers, with Last.fm scrobbling.")
                .font(LuneFont.body)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 12) {
                aboutLink("Made by Sahil Saleem", destination: AboutLink.creator, hint: "Opens sahilsaleem.com in your browser")
                aboutLink("Privacy policy", destination: AboutLink.privacy, hint: "Opens the privacy policy in your browser")
                aboutLink("Send feedback", destination: AboutLink.feedback, hint: "Opens an email to support")
                Button("Open-source licences") { showsLicences = true }
                    .buttonStyle(LuneBareButtonStyle())
                    .font(LuneFont.body)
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
            .buttonStyle(LunePlainButtonStyle())
            .accessibilityLabel("Back to About Lune")

            Text("Open-source licences")
                .font(LuneFont.heading)
                .accessibilityAddTraits(.isHeader)

            Text("Lune is free software, licensed under the GNU General Public License, version 3. You may use, study, change and share it, and anything you distribute that includes it must stay under the same licence with its source.")
                .font(LuneFont.body)
                .fixedSize(horizontal: false, vertical: true)

            Text("Lune comes with no warranty, to the extent permitted by law.")
                .font(LuneFont.body)
                .foregroundStyle(LuneColor.inkMuted)
                .fixedSize(horizontal: false, vertical: true)

            aboutLink("Lune licence ↗", destination: AboutLink.licence, label: "Lune licence on GitHub", hint: "Opens the full licence text in your browser")

            Text("Lune has no third-party code dependencies. It bundles the Archivo typeface by the Archivo Project Authors (Omnibus-Type), used under the SIL Open Font License 1.1.")
                .font(LuneFont.body)
                .foregroundStyle(LuneColor.inkMuted)
                .fixedSize(horizontal: false, vertical: true)

            aboutLink("SIL Open Font License ↗", destination: AboutLink.archivo, label: "SIL Open Font License", hint: "Opens the font licence in your browser")
        }
    }

    private func aboutLink(_ title: String, destination: URL, label: String? = nil, hint: String) -> some View {
        Link(title, destination: destination)
            .font(LuneFont.body)
            .underline()
            .foregroundStyle(LuneColor.ink)
            .accessibilityLabel(label ?? title)
            .accessibilityHint(hint)
    }

    private func closeWindow() {
        NSApp.keyWindow?.performClose(nil)
    }
}
