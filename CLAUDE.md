# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

A small plain-text scratchpad for macOS, written in Swift with AppKit. The window title and app menu take their name from `AppDelegate.appName`. Open windows are saved and restored between launches. There is no way to open or save files of the user's choice.

## Build and run

There is no Xcode project or Swift package. Run these from the repository root:

```sh
make
./re
```

`make` and `make compile` both build the binary. `make app` puts it in an ad-hoc signed `.app` bundle under `build.noindex/`, with an icon that `icon/make_icon.swift` draws during the build. Spotlight skips directories with that suffix, so only the installed copy shows up in search. `make install` copies the bundle to `/Applications`, or to `INSTALL_DIR` if set, and moves any existing copy to the Trash first. `make test` compiles the Markdown conversion together with its test script, then runs it. `make clean` moves the binary and `build.noindex/` to the Trash. `make clean`, and `make install` when it replaces a copy, require the `trash` command.

Only the Markdown conversion has tests. There is no lint configuration.

## Architecture

The app code is in the root Swift files: the UI and app logic, the session storage, and the Markdown conversion. The Makefile compiles every root `*.swift` file, so scripts go in subdirectories. Top-level code creates the `NSApplication`, assigns an `AppDelegate`, and starts the event loop. The UI is built in code, without nibs or storyboards.

- **App lifecycle:** the app can run as a bare binary or from its `.app` bundle. `AppDelegate` sets the `.regular` activation policy at launch, which the bare binary needs. The app keeps running after its last window closes, and a reopen event with no visible windows creates a new one.
- **Ownership:** `NSApplication.delegate` is a weak reference, so the top-level `delegate` constant keeps the delegate alive. Windows have `isReleasedWhenClosed = false` and are held in `AppDelegate.windows`. `AppDelegate` is each window's delegate: it confirms before closing a window with text and removes it when it closes.
- **Session:** `SessionStore` keeps the text and frame of every open window in `session.json`, under an Application Support folder named after the bundle ID (the executable name for the bare binary). Saves are scheduled from the text storage delegate and also run when a window closes and before quitting. An unreadable file is renamed, never overwritten. If saving fails, quitting asks for confirmation. AppKit closes every window after the quit is approved, so `windowWillClose` does nothing once `isQuitting` is set.
- **Editor:** each window has its own `NSTextView` inside a scroll view. There is no document model. Rich text, spell checking, link detection, and automatic text substitutions are turned off in `openWindow(restoring:)`.
- **Font and colors:** all windows share the font, text color, and background color held by `AppDelegate`. Change them only through `setFont(_:)` (which also limits the size) and `setColors(text:background:)`. Both update every window through `applyStyle(to:)` and archive the values in `UserDefaults`. Archiving keeps the default system colors dynamic, so they still follow light and dark appearance after a restart. `NSFontManager.target` is the delegate, so `changeFont(_:)` is not sent to the active text view. The shared `NSColorPanel` edits one color at a time, and `showColorPanel` sets its action. Undo can restore text in an old font or color, so the `NSTextStorageDelegate` method applies the current ones to every edit. The bundled app stores preferences under its bundle ID, `local.re`. The bare binary uses its executable name, so the two have separate settings.
- **Markdown conversion:** `markdown(fromCopied:)` is a pure function that uses only Foundation. `EditorTextView.unwrapAsMarkdown` replaces the text through `insertText`, so undo works.
- **Translation:** `EditorTextView.translateToEnglish` detects the source language with NaturalLanguage and uses `TranslationSession(installedSource:target:)`, which needs macOS 26 and cannot download languages. It replaces the text through `insertText` only if the text did not change while it waited.
- **Cursor:** `EditorTextView` draws the optional block cursor. `openWindow(restoring:)` reads `layoutManager` to switch the view to TextKit 1, because `drawInsertionPoint` is not called under TextKit 2.
- **Menus:** `buildMenu()` uses the `item` and `submenu` helpers. An item with no target sends its action through the responder chain to the active text view, window, or app. "New Window" targets `AppDelegate` directly. Find uses the text view's built-in find bar, with the `NSTextFinder.Action` value passed as the menu item's tag.
