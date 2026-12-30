// SPDX-License-Identifier: AGPL-3.0-or-later
//
// re - a small plain-text scratchpad for macOS
// Copyright (C) 2026 Oleksii Radetskyi
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.

import AppKit
import NaturalLanguage
import Translation

/// A text view that can show its insertion point as a translucent block over the next character.
final class EditorTextView: NSTextView {
    var usesBlockCursor = false {
        didSet { needsDisplay = true }
    }

    /// Draws the insertion point in the selected cursor shape.
    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        guard usesBlockCursor else { return super.drawInsertionPoint(in: rect, color: color, turnedOn: flag) }
        guard flag else { return }
        var block = rect
        block.size.width = cursorCharacterWidth()
        color.withAlphaComponent(0.5).setFill()
        block.fill(using: .sourceOver)
    }

    /// Marks an area for redrawing that covers the whole cursor.
    override func setNeedsDisplay(_ rect: NSRect, avoidAdditionalLayout flag: Bool) {
        var dirty = rect
        if usesBlockCursor { dirty.size.width += 2 * (font?.pointSize ?? 0) }
        super.setNeedsDisplay(dirty, avoidAdditionalLayout: flag)
    }

    /// Converts the selection, or all the text if nothing is selected, to Markdown. Undo restores it.
    @objc func unwrapAsMarkdown() {
        let range = commandRange()
        let source = (string as NSString).substring(with: range)
        let result = markdown(fromCopied: source)
        if result != source { insertText(result, replacementRange: range) }
    }

    /// Translates the selection, or all the text if nothing is selected, to English. Undo restores it.
    /// Beeps if there is nothing to translate or the text changes before the translation is ready.
    @objc func translateToEnglish() {
        let range = commandRange()
        let source = (string as NSString).substring(with: range)
        guard let language = NLLanguageRecognizer.dominantLanguage(for: source), language != .english else {
            return NSSound.beep()
        }
        Task { @MainActor in
            do {
                let session = TranslationSession(
                    installedSource: Locale.Language(identifier: language.rawValue),
                    target: Locale.Language(identifier: "en")
                )
                let result = try await session.translate(source).targetText
                let text = string as NSString
                guard NSMaxRange(range) <= text.length, text.substring(with: range) == source else {
                    return NSSound.beep()
                }
                insertText(result, replacementRange: range)
            } catch {
                showTranslationError(error)
            }
        }
    }

    /// Returns the selection, or the range of all the text if nothing is selected.
    private func commandRange() -> NSRange {
        let selection = selectedRange()
        return selection.length > 0 ? selection : NSRange(location: 0, length: (string as NSString).length)
    }

    /// Shows why a translation failed, as a sheet on the view's window.
    private func showTranslationError(_ error: Error) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "The text could not be translated"
        alert.informativeText = TranslationError.notInstalled ~= error
            ? "Download the language in System Settings > General > Language & Region > Translation Languages."
            : error.localizedDescription
        alert.beginSheetModal(for: window)
    }

    /// Returns the width of the character after the insertion point, or of a space at a line end.
    private func cursorCharacterWidth() -> CGFloat {
        let text = string as NSString
        let location = selectedRange().location
        var character = " "
        if location < text.length {
            let next = text.substring(with: text.rangeOfComposedCharacterSequence(at: location))
            if next.rangeOfCharacter(from: .newlines) == nil && next != "\t" { character = next }
        }
        return (character as NSString).size(withAttributes: typingAttributes).width
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSFontChanging,
    NSTextStorageDelegate {
    private static let appName = "re"
    private static let fontKey = "font"
    private static let textColorKey = "textColor"
    private static let backgroundColorKey = "backgroundColor"
    private static let blockCursorKey = "blockCursor"
    private static let defaultFontSize: CGFloat = 13
    private static let fontSizes: ClosedRange<CGFloat> = 8...96
    private static let saveDelay: TimeInterval = 1

    private var font = AppDelegate.loadFont()
    private var textColor = AppDelegate.load(NSColor.self, forKey: textColorKey) ?? .textColor
    private var backgroundColor = AppDelegate.load(NSColor.self, forKey: backgroundColorKey) ?? .textBackgroundColor
    private var usesBlockCursor = UserDefaults.standard.bool(forKey: blockCursorKey)
    private var windows: [NSWindow] = []
    private var cascadePoint = NSPoint.zero
    private let session = SessionStore(folderName: Bundle.main.bundleIdentifier ?? AppDelegate.appName)
    private var canSaveSession = true
    private var hasReportedSaveFailure = false
    private var isQuitting = false
    private var saveTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        buildMenu()
        NSFontManager.shared.target = self
        NSFontManager.shared.setSelectedFont(font, isMultiple: false)
        NSApp.activate(ignoringOtherApps: true)
        restoreSession()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        isQuitting = saveSession() || confirmQuitWithoutSaving()
        return isQuitting ? .terminateNow : .terminateCancel
    }

    /// Asks whether to quit although the windows could not be saved.
    private func confirmQuitWithoutSaving() -> Bool {
        let alert = destructiveAlert(
            "Quit without saving?", "The open windows could not be saved. Their latest text will be lost.",
            confirm: "Quit Anyway"
        )
        return alert.runModal() == .alertFirstButtonReturn
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { newWindow() }
        return true
    }

    /// Opens an empty editor window.
    @objc func newWindow() {
        openWindow()
    }

    /// Asks for confirmation before closing a window that has text.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard textView(in: sender)?.string.isEmpty == false else { return true }
        let alert = destructiveAlert("Close this window?", "Its text will be deleted.", confirm: "Close Window")
        alert.beginSheetModal(for: sender) { response in
            if response == .alertFirstButtonReturn { sender.close() }
        }
        return false
    }

    /// Removes a window closed before quitting from the app and the saved session.
    func windowWillClose(_ notification: Notification) {
        guard !isQuitting else { return }
        windows.removeAll { $0 === notification.object as? NSWindow }
        saveSession()
    }

    /// Opens an editor window, empty or with saved contents.
    private func openWindow(restoring saved: SavedWindow? = nil) {
        let scroll = EditorTextView.scrollableTextView()
        let tv = scroll.documentView as! EditorTextView
        _ = tv.layoutManager
        tv.isRichText = false
        tv.allowsUndo = true
        tv.usesFindBar = true
        tv.usesFontPanel = false
        tv.textStorage?.delegate = self
        applyStyle(to: tv)
        tv.textContainerInset = NSSize(width: 6, height: 6)
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.isAutomaticLinkDetectionEnabled = false

        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 420),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        w.title = Self.appName
        w.contentView = scroll
        w.isReleasedWhenClosed = false
        w.isRestorable = false
        if let saved {
            tv.string = saved.text
            w.setFrame(saved.frame, display: false)
            if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(w.frame) }) { w.center() }
            cascadePoint = NSPoint(x: w.frame.minX, y: w.frame.maxY)
        } else {
            if windows.isEmpty { w.center() }
            cascadePoint = w.cascadeTopLeft(from: cascadePoint)
        }
        windows.append(w)
        w.delegate = self
        w.makeKeyAndOrderFront(nil)
        w.makeFirstResponder(tv)
    }

    /// Applies the font chosen in the font panel to every window.
    func changeFont(_ sender: NSFontManager?) {
        guard let sender else { return }
        setFont(sender.convert(font))
    }

    /// Changes the font size in every window by the sender's tag, in points.
    @objc func zoom(_ sender: NSMenuItem) {
        setFont(font.withSize(font.pointSize + CGFloat(sender.tag)))
    }

    /// Restores the default font size in every window, keeping the current font.
    @objc func resetZoom() {
        setFont(font.withSize(Self.defaultFontSize))
    }

    /// Opens the color panel for choosing the text color.
    @objc func showTextColorPanel() {
        showColorPanel(title: "Text Color", color: textColor, action: #selector(changeTextColor(_:)))
    }

    /// Opens the color panel for choosing the background color.
    @objc func showBackgroundColorPanel() {
        showColorPanel(title: "Background Color", color: backgroundColor, action: #selector(changeBackgroundColor(_:)))
    }

    /// Applies the panel's color to the text in every window.
    @objc func changeTextColor(_ sender: NSColorPanel) {
        setColors(text: sender.color, background: backgroundColor)
    }

    /// Applies the panel's color to the background of every window.
    @objc func changeBackgroundColor(_ sender: NSColorPanel) {
        setColors(text: textColor, background: sender.color)
    }

    /// Restores the system text and background colors in every window.
    @objc func resetColors() {
        setColors(text: .textColor, background: .textBackgroundColor)
    }

    /// Switches every window between the block and the standard cursor and saves the choice.
    @objc func toggleBlockCursor(_ sender: NSMenuItem) {
        usesBlockCursor.toggle()
        sender.state = usesBlockCursor ? .on : .off
        applyStyleToAllWindows()
        UserDefaults.standard.set(usesBlockCursor, forKey: Self.blockCursorKey)
    }

    /// Keeps edited text in the current font and color, and schedules a save when characters change.
    func textStorage(_ textStorage: NSTextStorage, willProcessEditing editedMask: NSTextStorageEditActions,
                     range editedRange: NSRange, changeInLength delta: Int) {
        textStorage.addAttributes([.font: font, .foregroundColor: textColor], range: editedRange)
        if editedMask.contains(.editedCharacters) { scheduleSave() }
    }

    /// Returns the saved font, or the default font if there is no valid saved one.
    private static func loadFont() -> NSFont {
        guard let descriptor = load(NSFontDescriptor.self, forKey: fontKey),
              let font = NSFont(descriptor: descriptor, size: 0)
        else { return .monospacedSystemFont(ofSize: defaultFontSize, weight: .regular) }
        return font
    }

    /// Applies a font to every window and saves it, with its size limited to `fontSizes`.
    private func setFont(_ newFont: NSFont) {
        let size = min(max(newFont.pointSize, Self.fontSizes.lowerBound), Self.fontSizes.upperBound)
        font = newFont.withSize(size)
        applyStyleToAllWindows()
        NSFontManager.shared.setSelectedFont(font, isMultiple: false)
        Self.save(font.fontDescriptor, forKey: Self.fontKey)
    }

    /// Applies the text and background colors to every window and saves them.
    private func setColors(text: NSColor, background: NSColor) {
        textColor = text
        backgroundColor = background
        applyStyleToAllWindows()
        Self.save(textColor, forKey: Self.textColorKey)
        Self.save(backgroundColor, forKey: Self.backgroundColorKey)
    }

    /// Opens the shared color panel with a title, an initial color, and an action for color changes.
    private func showColorPanel(title: String, color: NSColor, action: Selector) {
        let panel = NSColorPanel.shared
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.title = title
        panel.color = color
        panel.setTarget(self)
        panel.setAction(action)
        panel.orderFront(nil)
    }

    /// Applies the current font, colors, and cursor shape to every window.
    private func applyStyleToAllWindows() {
        windows.compactMap(textView(in:)).forEach(applyStyle(to:))
    }

    /// Returns the editor of a window, or nil if it has none.
    private func textView(in window: NSWindow) -> EditorTextView? {
        (window.contentView as? NSScrollView)?.documentView as? EditorTextView
    }

    /// Opens the saved windows, or an empty one if there are none.
    private func restoreSession() {
        do {
            try session.load().forEach { openWindow(restoring: $0) }
        } catch {
            NSLog("Could not read the saved windows: %@", error.localizedDescription)
            do {
                let copy = try session.setAside()
                showAlert("The saved windows could not be read", "The file was kept at \(copy.path).")
            } catch {
                canSaveSession = false
                showAlert("The saved windows could not be read",
                          "Nothing will be saved until this is fixed. \(error.localizedDescription)")
            }
        }
        if windows.isEmpty { openWindow() }
    }

    /// Saves the open windows within `saveDelay` seconds.
    private func scheduleSave() {
        guard saveTimer == nil else { return }
        saveTimer = Timer.scheduledTimer(withTimeInterval: Self.saveDelay, repeats: false) { [weak self] _ in
            guard let self, !saveSession(), !hasReportedSaveFailure else { return }
            hasReportedSaveFailure = true
            showAlert("Your text is not being saved", "Copy anything important somewhere else.")
        }
    }

    /// Saves the open windows now and returns whether it succeeded.
    @discardableResult
    private func saveSession() -> Bool {
        saveTimer?.invalidate()
        saveTimer = nil
        guard canSaveSession else { return false }
        let saved = windows.compactMap { window in
            textView(in: window).map { SavedWindow(text: $0.string, frame: window.frame) }
        }
        do {
            try session.save(saved)
            hasReportedSaveFailure = false
            return true
        } catch {
            NSLog("Could not save the windows: %@", error.localizedDescription)
            return false
        }
    }

    /// Shows a message and waits for the user to dismiss it.
    private func showAlert(_ message: String, _ details: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = details
        alert.runModal()
    }

    /// Returns a warning with a destructive first button, which Return does not press, and a Cancel button.
    private func destructiveAlert(_ message: String, _ details: String, confirm: String) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.informativeText = details
        let button = alert.addButton(withTitle: confirm)
        button.hasDestructiveAction = true
        button.keyEquivalent = ""
        alert.addButton(withTitle: "Cancel")
        return alert
    }

    /// Applies the current font, colors, and cursor shape to a text view.
    private func applyStyle(to tv: EditorTextView) {
        tv.usesBlockCursor = usesBlockCursor
        tv.font = font
        tv.textColor = textColor
        tv.insertionPointColor = textColor
        tv.backgroundColor = backgroundColor
        tv.enclosingScrollView?.backgroundColor = backgroundColor
    }

    /// Returns the object saved under a key, or nil if there is no valid one.
    private static func load<T: NSObject & NSSecureCoding>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: type, from: data)
    }

    /// Saves an object under a key, or logs an error if it cannot be archived.
    private static func save(_ object: NSSecureCoding, forKey key: String) {
        do {
            let data = try NSKeyedArchiver.archivedData(withRootObject: object, requiringSecureCoding: true)
            UserDefaults.standard.set(data, forKey: key)
        } catch {
            NSLog("Could not save %@: %@", key, error.localizedDescription)
        }
    }

    private func item(_ title: String, _ action: Selector?, _ key: String,
                      mods: NSEvent.ModifierFlags = .command, target: AnyObject? = nil,
                      tag: Int = 0) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = mods
        i.target = target
        i.tag = tag
        return i
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let m = NSMenu(title: title)
        items.forEach { m.addItem($0) }
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.submenu = m
        return parent
    }

    private func buildMenu() {
        let zoomInWithoutShift = item("Zoom In", #selector(zoom(_:)), "=", target: self, tag: 1)
        zoomInWithoutShift.isHidden = true
        zoomInWithoutShift.allowsKeyEquivalentWhenHidden = true

        let blockCursor = item("Block Cursor", #selector(toggleBlockCursor(_:)), "", target: self)
        blockCursor.state = usesBlockCursor ? .on : .off

        let main = NSMenu()
        main.addItem(submenu(Self.appName, [
            item("Quit \(Self.appName)", #selector(NSApplication.terminate(_:)), "q"),
        ]))
        main.addItem(submenu("File", [
            item("New Window", #selector(newWindow), "n", target: self),
            item("Close", #selector(NSWindow.performClose(_:)), "w"),
        ]))
        main.addItem(submenu("Edit", [
            item("Undo", Selector(("undo:")), "z"),
            item("Redo", Selector(("redo:")), "z", mods: [.command, .shift]),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            item("Unwrap as Markdown", #selector(EditorTextView.unwrapAsMarkdown), "m", mods: [.command, .shift]),
            item("Translate to English", #selector(EditorTextView.translateToEnglish), "t", mods: [.command, .shift]),
            .separator(),
            item("Find\u{2026}", #selector(NSResponder.performTextFinderAction(_:)), "f",
                 tag: NSTextFinder.Action.showFindInterface.rawValue),
        ]))
        main.addItem(submenu("Format", [
            item("Show Fonts", #selector(NSFontManager.orderFrontFontPanel(_:)), "t", target: NSFontManager.shared),
            .separator(),
            item("Actual Size", #selector(resetZoom), "0", target: self),
            item("Zoom In", #selector(zoom(_:)), "+", target: self, tag: 1),
            zoomInWithoutShift,
            item("Zoom Out", #selector(zoom(_:)), "-", target: self, tag: -1),
            .separator(),
            item("Text Color\u{2026}", #selector(showTextColorPanel), "", target: self),
            item("Background Color\u{2026}", #selector(showBackgroundColorPanel), "", target: self),
            item("Reset Colors", #selector(resetColors), "", target: self),
            .separator(),
            blockCursor,
        ]))
        main.addItem(submenu("Window", [
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
        ]))
        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()

