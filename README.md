# re

A small plain-text scratchpad for macOS, written in Swift with AppKit.

<img src="docs/screenshot.png" width="303" alt="A re window with a greeting, an ASCII-art tree, and a block cursor in green on a black background">

re keeps your open windows between launches. It saves them about a second after you type and again when you quit. Closing a window that has text asks for confirmation, and after that the text is gone for good. re cannot open or save files of your choice.

The saved text is not encrypted. The installed app keeps it in `~/Library/Application Support/local.re/session.json`, and `./re` keeps its own in `~/Library/Application Support/re/`. Do not leave passwords or other secrets in a window.

You can open several windows, undo and redo changes, and search with the find bar. You can also change the font, its size, and the text and background colors from the Format menu. These settings apply to every window and are remembered the next time you start the app. The default colors follow the system's light or dark appearance, but colors you choose stay the same in both. To go back to the defaults, choose Format > Reset Colors. Format > Block Cursor switches to a block cursor, and that choice is remembered too. The default is the system monospaced font at 13 points, and sizes can range from 8 to 96 points. Spell checking, smart quotes, smart dashes, and autocorrect are off by default.

## Text copied from a terminal

Edit > Unwrap as Markdown cleans up text that you copied from a Claude Code session. It works on the selection, or on the whole window if nothing is selected, and you can undo it. It removes the message marker and the left margin, joins lines that the terminal wrapped, turns quote bars into `>`, and turns box tables into Markdown tables.

The terminal does not show all Markdown syntax, so the command cannot restore bold text, backticks, or missing code fences. It guesses which lines were wrapped from the longest line, so check the result.

## Translation to English

Edit > Translate to English replaces the selection, or the whole window if nothing is selected, with an English translation. You can undo it. The translation runs on your Mac with the Apple Translation framework. re detects the source language, which can fail for very short text. If the language is not downloaded, add it in System Settings > General > Language & Region > Translation Languages.

The text is translated in one piece, so check the line breaks and the Markdown syntax in the result.

## Build and run

You need macOS 26 or later and the Swift compiler, which comes with Xcode and the Xcode Command Line Tools.

```sh
make
./re
```

`make test` runs the tests of the Markdown conversion.

`make clean` moves the binary and the build directory to the Trash. It needs the `trash` command.

## Install

```sh
make install
```

This builds `re.app` and copies it to `/Applications`, so you can open it from Spotlight or Finder. Run the same command to update it. If there is already a `re.app` in `/Applications`, it goes to the Trash first, which needs the `trash` command. Quit re before updating.

The installed app and `./re` keep separate settings and saved windows.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| Cmd+N | New window |
| Cmd+W | Close window |
| Cmd+M | Minimize window |
| Cmd+F | Find |
| Cmd+Shift+M | Unwrap as Markdown |
| Cmd+Shift+T | Translate to English |
| Cmd+T | Show fonts |
| Cmd++ or Cmd+= | Zoom in |
| Cmd+- | Zoom out |
| Cmd+0 | Reset to the default size |
| Cmd+Z | Undo |
| Cmd+Shift+Z | Redo |
| Cmd+Q | Quit |

The usual shortcuts for cut, copy, paste, and select all work too.

The app keeps running after you close its last window. Press Cmd+N or click its Dock icon to open a new one.

## License

Copyright (C) 2026 Oleksii Radetskyi

re is licensed under the GNU Affero General Public License, version 3 or later (`AGPL-3.0-or-later`). It comes with no warranty. See [LICENSE](LICENSE) for the full text.
