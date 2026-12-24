import AppKit
import SwiftUI

/// The Lune menu's About Lune and Settings items. Both are pages in the main window (design.md
/// 1f.2: Settings and About sit at the bottom of the sidebar), so they bring that window forward
/// and select the page.
struct AboutCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    let library: LibraryStore

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Lune") { show(.about) }
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { show(.settings) }
                .keyboardShortcut(",", modifiers: .command)
                // Before a server is set up the connect screen is the settings.
                .disabled(library.serverConfig == nil)
        }
    }

    @MainActor
    private func show(_ item: SidebarItem) {
        AppRouter.shared.reveal(item)
        guard NSApp.isHidden else { return bringWindowForward() }
        // Windows of a hidden app report that they aren't visible, like closed ones, until
        // macOS has finished unhiding it.
        Task {
            var unhidden = NotificationCenter.default
                .notifications(named: NSApplication.didUnhideNotification).map { _ in () }
                .makeAsyncIterator()
            NSApp.unhide(nil)
            _ = await unhidden.next()
            bringWindowForward()
        }
    }

    @MainActor
    private func bringWindowForward() {
        if let window = MainWindow.shared.window, window.isVisible || window.isMiniaturized {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: MainWindow.sceneID)
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}

private enum AboutLink {
    static let creator = URL(string: "https://sahilsaleem.com")!
    static let privacy = URL(string: "https://sahilsaleem.com/apps/lune/privacy")!
    static let feedback = URL(string: "mailto:support@sahilsaleem.com?subject=Lune%20feedback")!
    static let github = URL(string: "https://github.com/SahilUX/Lune")!
    #if !APP_STORE
    static let support = URL(string: "https://pay.ziina.com/sahil")!
    #endif
    static let licence = URL(string: "https://github.com/SahilUX/Lune/blob/main/LICENSE")!
    static let archivo = URL(string: "https://openfontlicense.org")!
}

/// 1f.15, the standard About screen: the icon tile at 96 and the name as the large title, the
/// version, one sentence, then the rows in the standard order.
struct AboutView: View {
    /// Set when About is shown over the connect screen, which has no sidebar: Back returns.
    var onBack: (() -> Void)? = nil
    @Environment(\.openURL) private var openURL
    @State private var showsLicences = false

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    private var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }

    var body: some View {
        VStack(spacing: 0) {
            LuneTopBar(back: onBack)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    LuneAppIconTile(size: 96)
                        .padding(.bottom, 16)
                    Text("Lune")
                        .font(LuneFont.largeTitle)
                        .accessibilityAddTraits(.isHeader)
                    Text("Version \(version) (\(build))")
                        .font(LuneFont.detail)
                        .foregroundStyle(LuneColor.inkMuted)
                        .padding(.top, 8)
                        .accessibilityLabel("Version \(version), build \(build)")
                    Text("A Mac music player for Navidrome and Subsonic servers, with Last.fm scrobbling.")
                        .font(LuneFont.body)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16)

                    VStack(spacing: 4) {
                        linkRow("Made by Sahil Saleem", url: AboutLink.creator, hint: "Opens sahilsaleem.com in your browser")
                        linkRow("Privacy policy", url: AboutLink.privacy, hint: "Opens the privacy policy in your browser")
                        Button { openURL(AboutLink.feedback) } label: {
                            LuneRowContent(name: "Send feedback", detail: "support@sahilsaleem.com", accessory: .external)
                        }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityHint("Opens an email to support")
                        Button { showsLicences = true } label: {
                            LuneRowContent(name: "Open-source licences")
                        }
                        .buttonStyle(RowButtonStyle())
                        Button { openURL(AboutLink.github) } label: {
                            LuneRowContent(name: "GitHub", accessory: .external) {
                                GitHubMark()
                            }
                        }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityLabel("Lune on GitHub")
                        .accessibilityHint("Opens GitHub in your browser")
                        // App Store builds must leave out payment links to the web: define APP_STORE for one.
                        #if !APP_STORE
                        linkRow("Support my work", url: AboutLink.support, hint: "Opens the support page in your browser")
                        #endif
                    }
                    .padding(.top, 24)
                }
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.horizontal, LuneMetric.pagePadding)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(LuneColor.ground)
        .sheet(isPresented: $showsLicences) { LicencesSheet() }
        #if DEBUG
        .onAppear { showsLicences = SnapshotState.current == .licences }
        #endif
    }

    private func linkRow(_ title: String, url: URL, hint: String) -> some View {
        Button { openURL(url) } label: {
            LuneRowContent(name: title, accessory: .external)
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityHint(hint)
    }
}

/// The GitHub mark, drawn from its SVG as a template so it takes the ink colour.
private struct GitHubMark: View {
    private static let image: NSImage? = {
        guard let url = Bundle.main.url(forResource: "GitHubMark", withExtension: "svg"),
              let image = NSImage(contentsOf: url) else { return nil }
        image.isTemplate = true
        return image
    }()

    var body: some View {
        Group {
            if let image = Self.image {
                Image(nsImage: image).resizable().interpolation(.high)
                    .frame(width: 20, height: 20)
            } else {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
            }
        }
        .foregroundStyle(LuneColor.ink)
        .frame(width: 40, height: 40)
        .background(LuneColor.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Every licence Lune ships under or with, in a sheet (1f.15).
private struct LicencesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Open-source licences")
                        .font(LuneFont.sheetTitle)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 12)
                    Text("Lune is free software under the GNU General Public License, version 3. You may use, study, change and share it, and anything you distribute that includes it must stay under the same licence with its source. It comes with no warranty, to the extent permitted by law.")
                        .font(LuneFont.body)
                        .foregroundStyle(LuneColor.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 4) {
                        Button { openURL(AboutLink.licence) } label: {
                            LuneRowContent(name: "Lune", detail: "GNU General Public License 3.0", accessory: .external)
                        }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityHint("Opens the full licence text in your browser")
                        Button { openURL(AboutLink.archivo) } label: {
                            LuneRowContent(name: "Archivo typeface", detail: "SIL Open Font License 1.1 · Omnibus-Type",
                                           accessory: .external)
                        }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityHint("Opens the font licence in your browser")
                    }
                    .padding(.top, 16)
                }
                .padding(24)
            }
            LuneFooter(background: LuneColor.raised) {
                Button("Done") { dismiss() }
                    .buttonStyle(LunePrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .frame(width: 460, height: 460)
        .background(LuneColor.raised)
        .luneWindowStyle()
    }
}
