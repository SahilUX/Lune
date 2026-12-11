import SwiftUI

/// Edit > Find (Cmd-F) opens the Search page and puts the cursor in its field, as Find does
/// in Music. It replaces the text-editing Find submenu, which only searched inside a text field.
struct SearchCommands: Commands {
    @FocusedValue(\.showSearch) private var showSearch

    var body: some Commands {
        CommandGroup(replacing: .textEditing) {
            Button("Find") { showSearch?() }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(showSearch == nil)
        }
    }
}
