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

/// Stops with both texts if the conversion of the source lines differs from the expected lines.
func check(_ source: [String], _ expected: [String], line: UInt = #line) {
    let actual = markdown(fromCopied: source.joined(separator: "\n"))
    let wanted = expected.joined(separator: "\n")
    assert(actual == wanted, "\nexpected:\n\(wanted)\nactual:\n\(actual)", line: line)
}

check([
    "\u{23FA} This paragraph is long enough to reach the right edge of the",
    "  terminal, so it continues here.",
    "",
    "  Title",
    "  - A list item that is also long enough to reach the right edge",
    "    of the terminal.",
    "  - Short item",
    "  1. Numbered item",
], [
    "This paragraph is long enough to reach the right edge of the terminal, so it continues here.",
    "",
    "Title",
    "- A list item that is also long enough to reach the right edge of the terminal.",
    "- Short item",
    "1. Numbered item",
])

check([
    "A selection that starts in the middle of the first line and goes",
    "  on to the second line.",
], [
    "A selection that starts in the middle of the first line and goes on to the second line.",
])

check([
    "  \u{258E} A quoted paragraph that is long enough to reach the right",
    "  \u{258E} edge of the terminal.",
    "  \u{258E}",
    "  \u{258E} - quoted item",
    "  Not quoted.",
], [
    "> A quoted paragraph that is long enough to reach the right edge of the terminal.",
    ">",
    "> - quoted item",
    "Not quoted.",
])

check([
    "  \u{250C}\u{2500}\u{2500}\u{252C}\u{2500}\u{2500}\u{2510}",
    "  \u{2502} Name \u{2502} Use \u{2502}",
    "  \u{251C}\u{2500}\u{2500}\u{253C}\u{2500}\u{2500}\u{2524}",
    "  \u{2502} a|b  \u{2502} first part \u{2502}",
    "  \u{2502}      \u{2502} second part \u{2502}",
    "  \u{2514}\u{2500}\u{2500}\u{2534}\u{2500}\u{2500}\u{2518}",
], [
    "| Name | Use |",
    "| --- | --- |",
    "| a\\|b | first part second part |",
])

let tree = [".", "\u{251C}\u{2500}\u{2500} docs", "\u{2502}   \u{2514}\u{2500}\u{2500} a.png", "\u{2514}\u{2500}\u{2500} b"]
check(tree, tree)

let code = ["```", "    let aVeryLongNameThatReachesTheRightEdge = anotherVeryLongName", "    next()", "```", ""]
check(code, code)

print("All tests passed.")
