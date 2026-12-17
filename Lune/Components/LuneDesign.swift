import AppKit
import CoreText
import SwiftUI

// Lune's brand system: the standard components of sahilsaleem.com docs/redesign/design.md,
// sections 1e (page rules) and 1f (components). DESIGN.md says how Lune applies them. Only the
// accent is Lune's own; every size, radius, state and colour below is the shared standard.

// MARK: - Colour

enum LuneColor {
    /// Page background: pure white, or #111111 in dark.
    static let ground = dynamic(light: 0xFFFFFF, dark: 0x111111)
    /// Text and icons.
    static let ink = dynamic(light: 0x111111, dark: 0xFFFFFF)
    /// Secondary text, section headings, chevrons.
    static let inkMuted = dynamic(light: 0x555555, dark: 0xBDBDBD)
    /// `surface`: fields, Back, the segmented track, pressed rows, the sidebar.
    static let fill = dynamic(light: 0xF0F0F0, dark: 0x242424)
    static var surface: Color { fill }
    /// Sheets, drawers and dialogs.
    static let raised = dynamic(light: 0xFFFFFF, dark: 0x1E1E1E)
    /// Hover on a `surface` control, a touch stronger than the fill.
    static let fillStrong = dynamic(light: 0xE4E4E4, dark: 0x303030)
    /// Rarely used: the edge of the playback progress track.
    static let rule = dynamic(light: 0xE2E2E2, dark: 0x333333)
    /// Keyboard focus: the ink colour, #111 in light and white in dark, so the one ring reads on
    /// the ground, on surfaces and around the pink selected row alike.
    static let focus = dynamic(light: 0x111111, dark: 0xFFFFFF)
    /// Destructive button fill and error text.
    static let danger = dynamic(light: 0xC8102E, dark: 0xFF6B7D)
    static var dangerFill: Color { danger }
    /// Text on the danger fill: white in light, #111 in dark.
    static let onDanger = dynamic(light: 0xFFFFFF, dark: 0x111111)
    /// Error box and error field fill.
    static let dangerTint = dynamic(light: 0xFDE2E7, dark: 0x4A1521)
    /// Lune's accent: pink, with #111 on it in both themes. Selected sidebar row, switch on,
    /// accent chip, progress. Never behind more than a short label.
    static let accent = Color(nsColor: rgb(0xFF2E88))
    static let onAccent = Color(nsColor: rgb(0x111111))
    static var pink: Color { accent }
    /// Warning chip: amber with #111 in both themes.
    static let warning = Color(nsColor: rgb(0xFFB000))
    /// The one filled action: ink with white text in light, white with #111 text in dark.
    static let primaryFill = dynamic(light: 0x111111, dark: 0xFFFFFF)
    static let onPrimary = dynamic(light: 0xFFFFFF, dark: 0x111111)
    /// Selected sidebar row.
    static var selectedFill: Color { accent }
    static var onSelected: Color { onAccent }
    /// Behind sheets, drawers and dialogs.
    static let scrim = Color(nsColor: NSColor(name: nil) { appearance in
        NSColor.black.withAlphaComponent(appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.6 : 0.5)
    })

    static func rgb(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    private static func dynamic(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? rgb(dark) : rgb(light)
        })
    }
}

// MARK: - Type

/// Archivo, bundled (SIL Open Font License, see Resources/Fonts). Condensed heavy titles,
/// regular-width text. Falls back to the system font if the file can't be registered.
enum LuneFont {
    /// Registers the bundled font for this process. Call once, before any view draws.
    static func register() {
        guard let url = Bundle.main.url(forResource: "Archivo", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    private static let weightAxis = 0x7767_6874  // 'wght'
    private static let widthAxis = 0x7764_7468   // 'wdth'

    /// Archivo at a weight (100 to 900) and width (62 to 125, 100 is regular).
    static func archivo(_ size: CGFloat, weight: CGFloat = 400, width: CGFloat = 100) -> Font {
        let attributes: [CFString: Any] = [
            kCTFontFamilyNameAttribute: "Archivo",
            kCTFontVariationAttribute: [weightAxis: weight, widthAxis: width],
        ]
        let descriptor = CTFontDescriptorCreateWithAttributes(attributes as CFDictionary)
        let font = CTFontCreateWithFontDescriptor(descriptor, size, nil)
        guard (CTFontCopyFamilyName(font) as String) == "Archivo" else {
            return .system(size: size, weight: systemWeight(weight), design: .default)
                .width(width < 90 ? .condensed : .standard)
        }
        return Font(font)
    }

    private static func systemWeight(_ weight: CGFloat) -> Font.Weight {
        switch weight {
        case ..<450: .regular
        case ..<550: .medium
        case ..<650: .semibold
        case ..<750: .bold
        case ..<850: .heavy
        default: .black
        }
    }

    // The 1f.0 type scale.
    /// Large title, 44 condensed 900: the page title.
    static let largeTitle = archivo(44, weight: 900, width: 62)
    /// Numeral, 96 condensed 900: the one big number.
    static let numeral = archivo(96, weight: 900, width: 62)
    /// Sheet title, 28 condensed 900: sheets, drawers, dialogs, empty states.
    static let sheetTitle = archivo(28, weight: 900, width: 62)
    /// Bar title, 17 regular 700.
    static let barTitle = archivo(17, weight: 700)
    /// Name, 17 regular 700: list row names, switch row labels.
    static let name = archivo(17, weight: 700)
    /// Button, 17 regular 700: CTA and destructive button.
    static let buttonLabel = archivo(17, weight: 700)
    /// Body, 16 regular 400.
    static let body = archivo(16)
    /// Action, 16 regular 600: text actions, Back, segments.
    static let action = archivo(16, weight: 600)
    /// Detail, 14 regular 400: row detail lines, helper text.
    static let detail = archivo(14)
    /// Heading, 15 regular 700: section headings (muted).
    static let sectionHeading = archivo(15, weight: 700)
    /// Label, 13 regular 600: field labels; chips use 800.
    static let label = archivo(13, weight: 600)
    static let chip = archivo(13, weight: 800)

    // Names the screens already use, mapped onto the scale.
    static var display: Font { largeTitle }
    static var heading: Font { sheetTitle }
    static var section: Font { sectionHeading }
    static var title: Font { name }
    static let bodyStrong = archivo(16, weight: 600)
    static var meta: Font { detail }
    static let metaStrong = archivo(14, weight: 600)
    static var button: Font { action }
}

// MARK: - Metrics

enum LuneMetric {
    static let radiusSmall: CGFloat = 6
    /// Sidebar rows and segments.
    static let radiusControl: CGFloat = 10
    /// Fields.
    static let radiusField: CGFloat = 12
    /// Pressed rows, error boxes, the segmented track.
    static let radiusPanel: CGFloat = 14
    /// Space between major groups.
    static let groupSpacing: CGFloat = 28
    /// Space from an image to its title.
    static let imageToTitle: CGFloat = 12
    /// Page side padding.
    static let pagePadding: CGFloat = 20
    /// The widest a full-width button gets.
    static let buttonMaxWidth: CGFloat = 560
}

// MARK: - Keyboard focus

/// The 1f focus ring: 3 wide in `focus`, 2 outside the shape, following its radius. Shown for
/// keyboard focus only.
struct LuneFocusRing: View {
    var radius: CGFloat = LuneMetric.radiusControl
    let isFocused: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: radius + 5, style: .continuous)
            .strokeBorder(LuneColor.focus, lineWidth: 3)
            .padding(-5)
            .opacity(isFocused ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct ShowsFocusSpecimenKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Draws the focus ring as if focused. Only the Debug screenshot harness sets it, because a
    /// window it captures never has keyboard focus.
    var showsFocusSpecimen: Bool {
        get { self[ShowsFocusSpecimenKey.self] }
        set { self[ShowsFocusSpecimenKey.self] = newValue }
    }
}

/// Reads the focus of the button it sits in (`isFocused` is the nearest focusable ancestor's).
private struct ButtonFocusRing: View {
    let radius: CGFloat
    @Environment(\.isFocused) private var isFocused
    @Environment(\.showsFocusSpecimen) private var specimen

    var body: some View {
        LuneFocusRing(radius: radius, isFocused: isFocused || specimen)
    }
}

extension View {
    /// Swaps the system focus ring for Lune's on a button style's label.
    func luneButtonFocus(radius: CGFloat = LuneMetric.radiusControl) -> some View {
        focusEffectDisabled()
            .overlay { ButtonFocusRing(radius: radius) }
    }
}

// MARK: - Buttons

/// 1f.5, the one filled action: 52 tall, a capsule, `primary` fill. Full width up to 560 in a
/// dock; never accent coloured.
struct LunePrimaryButtonStyle: ButtonStyle {
    var fullWidth = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(LuneFont.buttonLabel)
            .lineLimit(1)
            .labelStyle(LuneButtonLabelStyle())
            // One line, never squeezed (1f.5): a button beside others keeps its words.
            .fixedSize(horizontal: !fullWidth, vertical: false)
            .foregroundStyle(LuneColor.onPrimary)
            .padding(.horizontal, 24)
            .frame(maxWidth: fullWidth ? LuneMetric.buttonMaxWidth : nil, minHeight: 52)
            .background(LuneColor.primaryFill, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
            .animation(.easeOut(duration: configuration.isPressed ? 0.1 : 0.15), value: configuration.isPressed)
            .contentShape(Capsule())
            .luneButtonFocus(radius: 26)
    }
}

/// 1f.7, the destructive button: the CTA's shape in `danger`. Alone at the end of the content,
/// never in the dock, and always confirmed (use `LuneDestructiveButton`).
struct LuneDestructiveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(LuneFont.buttonLabel)
            .lineLimit(1)
            .labelStyle(LuneButtonLabelStyle())
            .foregroundStyle(LuneColor.onDanger)
            .padding(.horizontal, 24)
            .frame(maxWidth: LuneMetric.buttonMaxWidth, minHeight: 52)
            .background(LuneColor.danger, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
            .animation(.easeOut(duration: configuration.isPressed ? 0.1 : 0.15), value: configuration.isPressed)
            .contentShape(Capsule())
            .luneButtonFocus(radius: 26)
    }
}

/// A 20 leading icon, 8 from the words, for the CTA and the destructive button.
private struct LuneButtonLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon.font(.system(size: 17, weight: .semibold)).frame(width: 20)
            configuration.title
        }
    }
}

/// 1f.6, a plain-text secondary action: words only, 44 tall, no fill or outline. `ink` for a
/// normal action, `muted` for a quiet one.
struct LunePlainButtonStyle: ButtonStyle {
    var muted = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(LuneFont.action)
            .lineLimit(1)
            .labelStyle(TextActionLabelStyle())
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(muted ? LuneColor.inkMuted : LuneColor.ink)
            .frame(minHeight: 44)
            .opacity(configuration.isPressed ? 0.6 : (isEnabled ? 1 : 0.4))
            .contentShape(Rectangle())
            .luneButtonFocus(radius: 22)
    }
}

private struct TextActionLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 15, weight: .semibold)).frame(width: 18)
            configuration.title
        }
    }
}

/// An icon control on a page (transport, view mode): no box at rest, a hover fill that reads on
/// both `ground` and `surface`.
/// `isActive` is the selected one of a pair and takes the `primary` fill, like a segment.
struct LuneIconButtonStyle: ButtonStyle {
    var size: CGFloat = 32
    var isActive = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isActive ? LuneColor.onPrimary : LuneColor.ink)
            .frame(width: size, height: size)
            .background {
                RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous)
                    .fill(isActive ? LuneColor.primaryFill : (isHovered || configuration.isPressed ? LuneColor.fillStrong : .clear))
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
            .contentShape(Rectangle())
            .luneButtonFocus(radius: LuneMetric.radiusControl)
            .onHover { isHovered = $0 }
    }
}

/// 1f.3, the top bar's round buttons: Back's neighbour on the right, a 44 circle filled
/// `surface` with a 22 icon. Never accent coloured.
struct LuneCircleButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(LuneColor.ink)
            .frame(width: 44, height: 44)
            .background(LuneColor.fill, in: Circle())
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
            .contentShape(Circle())
            .luneButtonFocus(radius: 22)
    }
}

/// No chrome at all (artwork tiles, marks, overlays), with Lune's focus ring.
struct LuneBareButtonStyle: ButtonStyle {
    var radius: CGFloat = LuneMetric.radiusSmall

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Rectangle())
            .luneButtonFocus(radius: radius)
    }
}

// MARK: - Destructive action and confirm dialog

/// 1f.7 with its 1f.11 confirm: a red button that names the thing, and a dialog that asks first.
/// The icon says what happens: `trash` only when something is deleted.
struct LuneDestructiveButton: View {
    let title: String
    var systemImage: String = "trash"
    let confirmTitle: String
    var message: String? = nil
    /// The dialog's filled button. Defaults to the button's own words.
    var confirmLabel: String? = nil
    let action: () -> Void
    @State private var isConfirming = false

    var body: some View {
        Button {
            isConfirming = true
        } label: {
            Label(title, systemImage: systemImage)
        }
        .buttonStyle(LuneDestructiveButtonStyle())
        .luneConfirmDialog(isPresented: $isConfirming, title: confirmTitle, message: message,
                           actionTitle: confirmLabel ?? title, isDestructive: true, action: action)
    }
}

/// 1f.11, the confirm dialog: a question naming the thing, one sentence, then the filled action
/// over Cancel. On the Mac it is a sheet on the window. Escape is Cancel.
struct LuneConfirmDialog: View {
    let title: String
    var message: String?
    let actionTitle: String
    var isDestructive = true
    let action: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(LuneFont.sheetTitle)
                .foregroundStyle(LuneColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let message {
                Text(message)
                    .font(LuneFont.body)
                    .foregroundStyle(LuneColor.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            VStack(spacing: 4) {
                if isDestructive {
                    Button(actionTitle) { dismiss(); action() }
                        .buttonStyle(LuneDestructiveButtonStyle())
                } else {
                    Button(actionTitle) { dismiss(); action() }
                        .buttonStyle(LunePrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
                Button("Cancel") { dismiss() }
                    .buttonStyle(LunePlainButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
        }
        .padding(24)
        .frame(width: 340)
        .background(LuneColor.raised)
        .luneWindowStyle()
    }
}

extension View {
    func luneConfirmDialog(isPresented: Binding<Bool>, title: String, message: String? = nil,
                           actionTitle: String, isDestructive: Bool = true,
                           action: @escaping () -> Void) -> some View {
        sheet(isPresented: isPresented) {
            LuneConfirmDialog(title: title, message: message, actionTitle: actionTitle,
                              isDestructive: isDestructive, action: action)
        }
    }
}

// MARK: - Text fields

/// 1f.12, a text field: a label above, a 48 tall `surface` field with radius 12, optional
/// helper text under it, replaced by the error when there is one.
struct LuneField<Field: View>: View {
    let label: String
    var note: String? = nil
    var helper: String? = nil
    var error: String? = nil
    @ViewBuilder var field: Field
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(label).font(LuneFont.label).foregroundStyle(LuneColor.ink)
                if let note { Text(note).font(LuneFont.label).foregroundStyle(LuneColor.inkMuted) }
            }
            field
                .textFieldStyle(.plain)
                .font(LuneFont.body)
                .focused($isFocused)
                .focusEffectDisabled()
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(error == nil ? LuneColor.fill : LuneColor.dangerTint,
                            in: RoundedRectangle(cornerRadius: LuneMetric.radiusField, style: .continuous))
                .overlay { LuneFocusRing(radius: LuneMetric.radiusField, isFocused: isFocused) }
            if let error {
                Text(error)
                    .font(LuneFont.detail)
                    .foregroundStyle(LuneColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let helper {
                Text(helper)
                    .font(LuneFont.detail)
                    .foregroundStyle(LuneColor.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A one-line note under a server address field when the address uses plain http to a host other than this Mac.
/// It warns only; nothing is blocked.
struct PlainHTTPNote: View {
    let address: String

    var body: some View {
        if Self.isUnencrypted(address) {
            Label("This address isn't encrypted. Anyone on your network could read your sign-in.",
                  systemImage: "exclamationmark.triangle")
                .font(LuneFont.meta)
                .foregroundStyle(LuneColor.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// True when the trimmed address starts with `http://` and its host is not localhost, 127.0.0.1 or ::1.
    static func isUnencrypted(_ address: String) -> Bool {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("http://"),
              let components = URLComponents(string: trimmed),
              components.scheme?.lowercased() == "http",
              var host = components.host?.lowercased(), !host.isEmpty else { return false }
        if host.hasPrefix("[") && host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        return !["localhost", "127.0.0.1", "::1"].contains(host)
    }
}

/// The search field above a library collection: a 1f.12 field with a search icon.
struct LuneSearchField: View {
    let prompt: String
    @Binding var text: String
    /// Each change moves keyboard focus into the field (Find, Cmd-F). Non-zero also focuses it on appear.
    var focusRequest: Int = 0
    @FocusState private var isFocused: Bool
    @Environment(\.showsFocusSpecimen) private var specimen

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(LuneColor.inkMuted)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(LuneFont.body)
                .focused($isFocused)
                .focusEffectDisabled()
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(LuneBareButtonStyle(radius: 999))
                    .foregroundStyle(LuneColor.inkMuted)
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(LuneColor.fill, in: RoundedRectangle(cornerRadius: LuneMetric.radiusField, style: .continuous))
        .overlay { LuneFocusRing(radius: LuneMetric.radiusField, isFocused: isFocused || specimen) }
        .onAppear { if focusRequest > 0 { focusSoon() } }
        .onChange(of: focusRequest) { _, _ in focusSoon() }
    }

    private func focusSoon() {
        DispatchQueue.main.async { isFocused = true }
    }
}

// MARK: - Page structure

/// 1f.4, the large page title and one muted subtitle line. The title is the largest thing on
/// the page; anything at its right is a single control for the page.
struct LunePageHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var size: Font = LuneFont.largeTitle
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(size)
                    .foregroundStyle(LuneColor.ink)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(LuneFont.detail)
                        .foregroundStyle(LuneColor.inkMuted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            trailing
        }
    }
}

extension LunePageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, size: Font = LuneFont.largeTitle) {
        self.init(title: title, subtitle: subtitle, size: size) { EmptyView() }
    }
}

/// 1f.9, a section heading: names a group of rows. 15 bold, muted, sentence case, no line.
struct LuneSectionHeading: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(LuneFont.sectionHeading)
            .foregroundStyle(LuneColor.inkMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 1f.14, the empty state (and the whole-page error, with a warning icon): centred, a 64 icon,
/// a title, one sentence and the page's one action. The action is a text action unless the page
/// has no other primary, as for "Try again".
struct LuneMessageView: View {
    let title: String
    let message: String
    var systemImage: String? = nil
    var actionTitle: String? = nil
    var actionIsPrimary = false
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 48, weight: .regular))
                    .frame(width: 64, height: 64)
                    .foregroundStyle(LuneColor.inkMuted)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(LuneFont.sheetTitle)
                .foregroundStyle(LuneColor.ink)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(LuneFont.body)
                .foregroundStyle(LuneColor.inkMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                if actionIsPrimary {
                    Button(actionTitle, action: action)
                        .buttonStyle(LunePrimaryButtonStyle(fullWidth: false))
                        .padding(.top, 8)
                } else {
                    Button(actionTitle, action: action)
                        .buttonStyle(LunePlainButtonStyle())
                        .padding(.top, 2)
                }
            }
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 24)
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }
}

/// 1f.14, the inline error box above the content it concerns: `danger-tint`, a bold line in
/// `danger` saying what failed, one sentence on what to do, and Try again when it can help.
struct LuneErrorBox: View {
    let title: String
    var message: String? = nil
    var retry: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: "exclamationmark.triangle.fill")
                .font(LuneFont.bodyStrong)
                .foregroundStyle(LuneColor.danger)
                .fixedSize(horizontal: false, vertical: true)
            if let message {
                Text(message)
                    .font(LuneFont.body)
                    .foregroundStyle(LuneColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let retry {
                Button("Try again", action: retry)
                    .buttonStyle(LunePlainButtonStyle())
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LuneColor.dangerTint, in: RoundedRectangle(cornerRadius: LuneMetric.radiusPanel, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// 1f.5, the dock that holds a page's one pinned action: `ground`, 12 above, 16 at the sides and
/// bottom, the content centred and at most 560 wide. An optional Detail line sits above.
struct LuneFooter<Content: View>: View {
    var detail: String? = nil
    /// `raised` inside a sheet, so the dock doesn't show as a band of another colour.
    var background: Color = LuneColor.ground
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 6) {
            if let detail {
                Text(detail)
                    .font(LuneFont.detail)
                    .foregroundStyle(LuneColor.inkMuted)
                    .multilineTextAlignment(.center)
            }
            content
                .frame(maxWidth: LuneMetric.buttonMaxWidth)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .background(background)
    }
}

/// A sort or filter menu's face: the value in words with a chevron, on a `surface` fill.
struct LuneMenuLabel: View {
    let title: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage { Image(systemName: systemImage) }
            Text(title).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
        }
        .font(LuneFont.action)
        .foregroundStyle(LuneColor.ink)
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(LuneColor.fill, in: RoundedRectangle(cornerRadius: LuneMetric.radiusField, style: .continuous))
    }
}

/// 1f.10, the segmented control: two to four choices that change the page in place. A `surface`
/// track (radius 14, 4 padding), 44 tall segments, the selected one in `primary`.
struct LuneSegmented<Value: Hashable>: View {
    let options: [(label: String, value: Value)]
    @Binding var selection: Value
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let isSelected = option.value == selection
                Button {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { selection = option.value }
                } label: {
                    Text(option.label)
                        .font(LuneFont.action)
                        .lineLimit(1)
                        .foregroundStyle(isSelected ? LuneColor.onPrimary : LuneColor.ink)
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous)
                                    .fill(LuneColor.primaryFill)
                                    .matchedGeometryEffect(id: "selected", in: namespace)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(SegmentButtonStyle())
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(LuneColor.fill, in: RoundedRectangle(cornerRadius: LuneMetric.radiusPanel, style: .continuous))
    }
}

private struct SegmentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .luneButtonFocus(radius: LuneMetric.radiusControl)
    }
}

// MARK: - Rows

/// 1f.8, the press and hover state of a full-width row: a `surface` fill with radius 14 behind
/// the whole row, reaching 8 past its content at each side.
struct RowButtonStyle: ButtonStyle {
    var isSelected = false
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(LuneColor.ink)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: LuneMetric.radiusPanel, style: .continuous)
                    .fill(configuration.isPressed || isHovered || isSelected ? LuneColor.fill : .clear)
            )
            .luneButtonFocus(radius: LuneMetric.radiusPanel)
            .padding(.horizontal, -8)
            .animation(.easeOut(duration: configuration.isPressed ? 0.1 : 0.15), value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }
}

/// 1f.8, a list row's content: an optional 40 leading, the name over one detail line, then an
/// optional value or chip, and an accessory: a chevron when the row opens something, an arrow
/// out for a link that leaves the app, up-down chevrons for a value picked from a menu. At
/// least 72 tall.
struct LuneRowContent<Leading: View, Trailing: View>: View {
    enum Accessory { case chevron, external, menu, none }

    let name: String
    var detail: String? = nil
    var value: String? = nil
    var accessory: Accessory = .chevron
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(LuneFont.name)
                    .foregroundStyle(LuneColor.ink)
                    .lineLimit(1)
                if let detail {
                    Text(detail)
                        .font(LuneFont.detail)
                        .foregroundStyle(LuneColor.inkMuted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 12)
            trailing
            if let value {
                Text(value)
                    .font(LuneFont.detail)
                    .foregroundStyle(LuneColor.inkMuted)
                    .lineLimit(1)
            }
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: accessory == .menu ? 12 : 14, weight: .semibold))
                    .foregroundStyle(LuneColor.inkMuted)
                    .frame(width: 20)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 12)
        .frame(minHeight: 72)
        .contentShape(Rectangle())
    }

    private var symbol: String? {
        switch accessory {
        case .chevron: "chevron.right"
        case .external: "arrow.up.right"
        case .menu: "chevron.up.chevron.down"
        case .none: nil
        }
    }
}

extension LuneRowContent where Leading == EmptyView, Trailing == EmptyView {
    init(name: String, detail: String? = nil, value: String? = nil, accessory: Accessory = .chevron) {
        self.init(name: name, detail: detail, value: value, accessory: accessory,
                  leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

extension LuneRowContent where Trailing == EmptyView {
    init(name: String, detail: String? = nil, value: String? = nil, accessory: Accessory = .chevron,
         @ViewBuilder leading: () -> Leading) {
        self.init(name: name, detail: detail, value: value, accessory: accessory,
                  leading: leading, trailing: { EmptyView() })
    }
}

/// A row's 40 leading icon: a `surface` tile with radius 12.
struct LuneRowIcon: View {
    let systemImage: String

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(LuneColor.ink)
            .frame(width: 40, height: 40)
            .background(LuneColor.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A setting whose value is picked from a menu: a list row with the value before the chevron.
struct LuneMenuRow<MenuContent: View>: View {
    let name: String
    var detail: String? = nil
    let value: String
    @ViewBuilder var menu: MenuContent

    var body: some View {
        Menu {
            menu
        } label: {
            LuneRowContent(name: name, detail: detail, value: value, accessory: .menu)
        }
        // `.button` with a button style draws the whole label; `.borderlessButton` flattens it.
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(RowButtonStyle())
        .accessibilityLabel("\(name): \(value)")
    }
}

/// 1f.10, the switch: a 52 by 32 track, a 24 thumb. Off is `surface` with an `ink` thumb, on is
/// the accent with an `on-accent` thumb.
struct LuneToggleStyle: ToggleStyle {
    /// On a `surface` background the off track is `ground`.
    var onSurface = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { configuration.isOn.toggle() }
        } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 12)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(configuration.isOn ? LuneColor.accent : (onSurface ? LuneColor.ground : LuneColor.fill))
                        .frame(width: 52, height: 32)
                    Circle()
                        .fill(configuration.isOn ? LuneColor.onAccent : LuneColor.ink)
                        .frame(width: 24, height: 24)
                        .padding(4)
                }
                .overlay { ToggleFocusRing() }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

private struct ToggleFocusRing: View {
    @Environment(\.isFocused) private var isFocused
    var body: some View { LuneFocusRing(radius: 16, isFocused: isFocused) }
}

/// 1f.10, a switch row: the label in Name style with an optional detail line, the switch at the
/// right; the whole row toggles. At least 56 tall.
struct LuneSwitchRow: View {
    let name: String
    var detail: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(LuneFont.name).foregroundStyle(LuneColor.ink)
                if let detail {
                    Text(detail)
                        .font(LuneFont.detail)
                        .foregroundStyle(LuneColor.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .toggleStyle(LuneToggleStyle())
        .frame(minHeight: 56)
    }
}

/// 1f.13, a status chip: 24 tall, radius 6, one or two words, no outline.
struct LuneStatusChip: View {
    enum Kind { case neutral, accent, warning, danger }

    let text: String
    var kind: Kind = .neutral

    var body: some View {
        Text(text)
            .font(LuneFont.chip)
            .lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(background, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private var foreground: Color {
        switch kind {
        case .neutral: LuneColor.ink
        case .accent: LuneColor.onAccent
        case .warning: LuneColor.onAccent
        case .danger: LuneColor.danger
        }
    }

    private var background: Color {
        switch kind {
        case .neutral: LuneColor.fill
        case .accent: LuneColor.accent
        case .warning: LuneColor.warning
        case .danger: LuneColor.dangerTint
        }
    }
}

// MARK: - App icon tile

/// 1f.16, the app icon tile, drawn from the approved 88-grid artwork (Resources/AppIconTile.svg,
/// the same file as scripts/app-icon.svg), never from a screenshot of the Dock icon.
struct LuneAppIconTile: View {
    var size: CGFloat = 28

    private static let artwork: NSImage? = {
        guard let url = Bundle.main.url(forResource: "AppIconTile", withExtension: "svg") else { return nil }
        return NSImage(contentsOf: url)
    }()

    var body: some View {
        Group {
            if let artwork = Self.artwork {
                Image(nsImage: artwork).resizable().interpolation(.high)
            } else {
                Image(nsImage: NSApp.applicationIconImage).resizable()
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Window

/// Root styling for every Lune window: brand ground, Archivo, and ink as the control tint.
struct LuneWindowStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(LuneFont.body)
            .tint(LuneColor.ink)
            .foregroundStyle(LuneColor.ink)
    }
}

extension View {
    func luneWindowStyle() -> some View { modifier(LuneWindowStyle()) }
}
