import AppKit
import CoreText
import SwiftUI

// Lune's 2026 brand system. See DESIGN.md: the palette is black and white (artwork brings the
// colour), headings are Archivo condensed, and every screen has one filled primary action.

// MARK: - Colour

enum LuneColor {
    /// Content ground: pure white, or #111111 in dark appearance.
    static let ground = dynamic(light: 0xFFFFFF, dark: 0x111111)
    /// Main text.
    static let ink = dynamic(light: 0x111111, dark: 0xFFFFFF)
    /// Secondary text.
    static let inkMuted = dynamic(light: 0x555555, dark: 0xBDBDBD)
    /// Control and alert fills, inputs, the playback bar.
    static let fill = dynamic(light: 0xF0F0F0, dark: 0x242424)
    /// A slightly stronger fill for hover and pressed states.
    static let fillStrong = dynamic(light: 0xE2E2E2, dark: 0x333333)
    static let rule = dynamic(light: 0xE2E2E2, dark: 0x333333)
    /// Keyboard focus: cobalt in light, lime in dark.
    static let focus = dynamic(light: 0x1F35C9, dark: 0xC6E33A)
    static let danger = dynamic(light: 0xC8102E, dark: 0xFF6B7D)
    /// Text on the danger fill.
    static let onDanger = Color.white
    /// Fill of destructive buttons: the same deep red in both appearances, so it never reads as pink.
    static let dangerFill = Color(nsColor: rgb(0xC8102E))
    /// Pink is for marks and small accents only, never behind words.
    static let pink = Color(nsColor: rgb(0xFF2E88))
    /// The primary action is black with white text in both appearances.
    static let primaryFill = Color(nsColor: rgb(0x111111))
    static let onPrimary = Color.white
    /// Selected navigation flips: black with white text in light, white with black in dark.
    static let selectedFill = ink
    static let onSelected = ground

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

/// Archivo, bundled (SIL Open Font License, see Resources/Fonts). Condensed heavy headings,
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

    /// Library and page headings: width 62, weight 900.
    static let display = archivo(38, weight: 900, width: 62)
    /// Smaller headings: drawers, settings panes, sections.
    static let heading = archivo(26, weight: 900, width: 62)
    static let section = archivo(20, weight: 900, width: 62)
    /// The one big number on a screen.
    static let numeral = archivo(56, weight: 900, width: 62)
    static let title = archivo(17, weight: 700)
    static let body = archivo(14)
    static let bodyStrong = archivo(14, weight: 600)
    static let meta = archivo(12)
    static let metaStrong = archivo(12, weight: 600)
    static let button = archivo(14, weight: 600)
}

// MARK: - Metrics

enum LuneMetric {
    static let radiusSmall: CGFloat = 6
    static let radiusControl: CGFloat = 8
    static let radiusPanel: CGFloat = 14
    /// Space between major groups.
    static let groupSpacing: CGFloat = 28
    /// Space from an image to its title.
    static let imageToTitle: CGFloat = 12
    static let pagePadding: CGFloat = 32
}

// MARK: - Keyboard focus

/// Lune's keyboard focus mark: a 2 pt ring in cobalt (light) or lime (dark), 3 pt outside the
/// control. It replaces the system focus ring on Lune's own controls; native controls (menus,
/// pickers, toggles, alerts) keep theirs.
struct LuneFocusRing: View {
    var radius: CGFloat = LuneMetric.radiusControl
    let isFocused: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: radius + 3, style: .continuous)
            .strokeBorder(LuneColor.focus, lineWidth: 2)
            .padding(-3)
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

/// The one filled action on a screen: black with white text in both appearances.
struct LunePrimaryButtonStyle: ButtonStyle {
    var fullWidth = true
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(LuneFont.button)
            .lineLimit(1)
            .foregroundStyle(LuneColor.onPrimary)
            .padding(.horizontal, 18)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 36)
            .background(LuneColor.primaryFill.opacity(configuration.isPressed ? 0.82 : 1),
                        in: RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous))
            // On the #111 dark ground a hairline keeps the black button's edge visible.
            .overlay {
                if colorScheme == .dark {
                    RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                }
            }
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: LuneMetric.radiusControl))
            .luneButtonFocus()
    }
}

/// Neutral secondary actions: plain text, no fill and no box.
struct LunePlainButtonStyle: ButtonStyle {
    var muted = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(LuneFont.button)
            .lineLimit(1)
            .foregroundStyle(muted ? LuneColor.inkMuted : LuneColor.ink)
            .underline(isHovered && isEnabled)
            .padding(.vertical, 6)
            .opacity(configuration.isPressed ? 0.6 : (isEnabled ? 1 : 0.4))
            .contentShape(Rectangle())
            .luneButtonFocus(radius: LuneMetric.radiusSmall)
            .onHover { isHovered = $0 }
    }
}

/// Remove, clear, disconnect: red with a trash icon, alone at the bottom, and always confirmed.
struct LuneDestructiveButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(LuneFont.button)
            .lineLimit(1)
            .foregroundStyle(LuneColor.onDanger)
            .padding(.horizontal, 16)
            .frame(minHeight: 34)
            .background(LuneColor.dangerFill.opacity(configuration.isPressed ? 0.8 : 1),
                        in: RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: LuneMetric.radiusControl))
            .luneButtonFocus()
    }
}

/// An icon beside the thing it acts on, with a neutral fill on hover.
struct LuneIconButtonStyle: ButtonStyle {
    var size: CGFloat = 28
    var isActive = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isActive ? LuneColor.onSelected : LuneColor.ink)
            .frame(width: size, height: size)
            .background {
                RoundedRectangle(cornerRadius: LuneMetric.radiusSmall, style: .continuous)
                    .fill(isActive ? LuneColor.selectedFill : (isHovered || configuration.isPressed ? LuneColor.fill : .clear))
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
            .contentShape(Rectangle())
            .luneButtonFocus(radius: LuneMetric.radiusSmall)
            .onHover { isHovered = $0 }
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

/// A destructive button with its confirmation, so every destructive action asks first.
struct LuneDestructiveButton: View {
    let title: String
    let confirmTitle: String
    var message: String? = nil
    let action: () -> Void
    @State private var isConfirming = false

    var body: some View {
        Button {
            isConfirming = true
        } label: {
            Label(title, systemImage: "trash")
        }
        .buttonStyle(LuneDestructiveButtonStyle())
        .confirmationDialog(confirmTitle, isPresented: $isConfirming) {
            Button(title, role: .destructive, action: action)
            Button("Cancel", role: .cancel) {}
        } message: {
            if let message { Text(message) }
        }
    }
}

// MARK: - Text fields

/// A neutral filled input with its label above it.
struct LuneField<Field: View>: View {
    let label: String
    var note: String? = nil
    @ViewBuilder var field: Field
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(label).font(LuneFont.bodyStrong).foregroundStyle(LuneColor.ink)
                if let note { Text(note).font(LuneFont.meta).foregroundStyle(LuneColor.inkMuted) }
            }
            field
                .textFieldStyle(.plain)
                .font(LuneFont.body)
                .focused($isFocused)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(LuneColor.fill, in: RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous))
                .overlay { LuneFocusRing(isFocused: isFocused) }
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

/// The search field above a library collection.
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
        .padding(.horizontal, 12)
        .frame(minHeight: 34)
        .background(LuneColor.fill, in: RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous))
        .overlay { LuneFocusRing(isFocused: isFocused || specimen) }
        .onAppear { if focusRequest > 0 { focusSoon() } }
        .onChange(of: focusRequest) { _, _ in focusSoon() }
    }

    private func focusSoon() {
        DispatchQueue.main.async { isFocused = true }
    }
}

// MARK: - Page structure

/// A page's large title and the one line under it. The title is the largest thing on the page.
struct LunePageHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var size: Font = LuneFont.display
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(size)
                    .foregroundStyle(LuneColor.ink)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(LuneFont.body)
                        .foregroundStyle(LuneColor.inkMuted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            trailing
        }
    }
}

extension LunePageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, size: Font = LuneFont.display) {
        self.init(title: title, subtitle: subtitle, size: size) { EmptyView() }
    }
}

/// A plain empty, error or not-yet state: a heading, one line, and at most one action.
struct LuneMessageView: View {
    let title: String
    let message: String
    var systemImage: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(LuneColor.inkMuted)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(LuneFont.heading)
                .foregroundStyle(LuneColor.ink)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(LuneFont.body)
                .foregroundStyle(LuneColor.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(LunePrimaryButtonStyle(fullWidth: false))
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: 420, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 24)
    }
}

/// A bottom bar for a form's flow actions, pinned below the scrolling content.
struct LuneFooter<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(LuneColor.rule).frame(height: 1)
            content
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
        }
        .background(LuneColor.ground)
    }
}

/// A sort or filter menu that reads as plain text with a chevron.
struct LuneMenuLabel: View {
    let title: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage { Image(systemName: systemImage) }
            Text(title).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
        }
        .font(LuneFont.body)
        .foregroundStyle(LuneColor.ink)
        .padding(.horizontal, 12)
        .frame(minHeight: 34)
        .background(LuneColor.fill, in: RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous))
    }
}

/// A two-way choice shown as words, the selected one filled (selected navigation flips with
/// the appearance).
struct LuneSegmented<Value: Hashable>: View {
    let options: [(label: String, value: Value)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let isSelected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.label)
                        .font(LuneFont.button)
                        .lineLimit(1)
                        .foregroundStyle(isSelected ? LuneColor.onSelected : LuneColor.ink)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 30)
                        .background(isSelected ? LuneColor.selectedFill : Color.clear,
                                    in: RoundedRectangle(cornerRadius: LuneMetric.radiusSmall, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(LuneBareButtonStyle())
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(LuneColor.fill, in: RoundedRectangle(cornerRadius: LuneMetric.radiusControl, style: .continuous))
    }
}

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
