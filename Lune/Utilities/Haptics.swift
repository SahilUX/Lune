import AppKit

/// Trackpad haptics, for gestures the user's finger is making only: never for clicks, navigation,
/// scrolling or playback. macOS honours the system trackpad setting, and nothing is felt without
/// a Force Touch trackpad under a finger.
@MainActor
enum Haptics {
    /// A drag and drop completed.
    static func drop() {
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }
}
