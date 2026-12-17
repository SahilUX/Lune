import AppKit
import SwiftUI

// The Mac navigation chrome of design.md 1f.2 and 1f.3: Lune draws its own sidebar and top bar
// from the tokens instead of the system's split view and window toolbar.

// MARK: - Top bar

/// 1f.3, the top bar above a page: 56 tall, `ground`, 12 at the sides. Back on the left on every
/// page that isn't a sidebar destination, the bar title in the centre once the large title has
/// scrolled away, and at most one round button on the right. The title bar is hidden, so the bar
/// is also the window's drag area.
struct LuneTopBar<Trailing: View>: View {
    var title: String? = nil
    var showsTitle = false
    var back: (() -> Void)? = nil
    var backLabel = "Back"
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ZStack {
            WindowDragArea()
            HStack(spacing: 12) {
                if let back {
                    LuneBackButton(label: backLabel, action: back)
                }
                Spacer(minLength: 0)
                trailing
            }
            if let title {
                Text(title)
                    .font(LuneFont.barTitle)
                    .foregroundStyle(LuneColor.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 120)
                    .opacity(showsTitle ? 1 : 0)
                    .animation(.easeOut(duration: 0.15), value: showsTitle)
                    .allowsHitTesting(false)
                    .accessibilityHidden(!showsTitle)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .frame(maxWidth: .infinity)
        .background(LuneColor.ground)
    }
}

extension LuneTopBar where Trailing == EmptyView {
    init(title: String? = nil, showsTitle: Bool = false, back: (() -> Void)? = nil, backLabel: String = "Back") {
        self.init(title: title, showsTitle: showsTitle, back: back, backLabel: backLabel) { EmptyView() }
    }
}

/// 1f.3, Back: a 44 tall capsule filled `surface`, a left chevron and the word Back. Command-[
/// goes back too.
struct LuneBackButton: View {
    var label = "Back"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 20)
                Text("Back").font(LuneFont.action)
            }
            .foregroundStyle(LuneColor.ink)
            .padding(.leading, 10)
            .padding(.trailing, 14)
            .frame(height: 44)
            .background(LuneColor.fill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(BackButtonStyle())
        .keyboardShortcut("[", modifiers: .command)
        .accessibilityLabel(label)
    }
}

private struct BackButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .luneButtonFocus(radius: 22)
    }
}

/// Lets the window be dragged by an empty part of the bar (the title bar is hidden).
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                window?.performZoom(nil)
            } else {
                window?.performDrag(with: event)
            }
        }
    }
}

// MARK: - Scroll position of the large title

/// Tracks whether a page's large title has scrolled under the top bar, so the bar title can
/// fade in (1f.3). Put `.luneTitleAnchor()` on the large title and read the binding.
private struct TitleOffsetKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

extension View {
    /// Marks the large title. `isHidden` becomes true once it has scrolled out of sight.
    func luneTitleAnchor(isHidden: Binding<Bool>) -> some View {
        background {
            GeometryReader { geo in
                Color.clear.preference(key: TitleOffsetKey.self, value: geo.frame(in: .named("lunePage")).maxY)
            }
        }
        .onPreferenceChange(TitleOffsetKey.self) { maxY in
            let hidden = maxY < 0
            if hidden != isHidden.wrappedValue { isHidden.wrappedValue = hidden }
        }
    }

    /// The scroll view a page's title anchor measures against.
    func lunePageScrollSpace() -> some View {
        coordinateSpace(name: "lunePage")
    }
}
