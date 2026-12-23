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

import Foundation

private let messageMarker = "\u{23FA}"
private let quoteBar = "\u{258E}"
private let terminalMargin = 2
// ponytail: a text with only short lines counts as this wide; lower it for very narrow terminals.
private let minimumWrapWidth = 60
private let listMarker = #/(?:[-*+\u{2022}]|\d{1,3}[.)])\s/#
private let boxDrawing: ClosedRange<Character> = "\u{2500}"..."\u{257F}"

/// One line of copied text, split into its quote depth and its content.
private struct Line {
    let width: Int
    let depth: Int
    let text: String

    var body: Substring { text.drop(while: \.isWhitespace) }
    var quotePrefix: String { String(repeating: "> ", count: depth) }
}

/// Converts text copied from a terminal session into Markdown with one line for each paragraph.
/// Removes message markers and the common margin, joins wrapped lines, and converts quote bars
/// and box tables. Keeps fenced code and the final newline.
func markdown(fromCopied source: String) -> String {
    let lines = parse(source)
    let wrapWidth = max(minimumWrapWidth, lines.map(\.width).max() ?? 0)
    var result: [String] = []
    var open: Line?
    var inFence = false
    var index = 0
    while index < lines.count {
        let line = lines[index]
        if !inFence, let table = table(in: lines, at: index) {
            result += table.rows
            index = table.end
            open = nil
            continue
        }
        index += 1
        let isFence = line.body.hasPrefix("```")
        if !inFence, !isFence, let previous = open, continues(line, previous, wrapWidth: wrapWidth) {
            result[result.count - 1] += " " + line.body
        } else {
            result.append(trimmingTrailingSpaces(line.quotePrefix + line.text))
        }
        if isFence { inFence.toggle() }
        open = inFence || isFence || standsAlone(line) ? nil : line
    }
    return result.joined(separator: "\n")
}

/// Splits the text into lines without message markers, the common margin, and quote bars.
private func parse(_ source: String) -> [Line] {
    let raw = source.split(separator: "\n", omittingEmptySubsequences: false).map { line in
        var line = trimmingTrailingSpaces(String(line))
        if line.hasPrefix(messageMarker) {
            line = "  " + line.dropFirst().drop(while: \.isWhitespace)
        }
        return line
    }
    let margin = commonIndent(of: raw.filter { !$0.isEmpty })
    return raw.map { line in
        var text = line.dropFirst(min(margin, indent(of: line)))
        var depth = 0
        while text.drop(while: \.isWhitespace).hasPrefix(quoteBar) {
            text = text.drop(while: \.isWhitespace).dropFirst()
            if text.first == " " { text = text.dropFirst() }
            depth += 1
        }
        return Line(width: line.count, depth: depth, text: String(text))
    }
}

/// Returns the number of spaces to remove from the start of each line.
private func commonIndent(of lines: [String]) -> Int {
    if lines.dropFirst().map(indent(of:)).min() == terminalMargin { return terminalMargin }
    return lines.map(indent(of:)).min() ?? 0
}

/// Returns the number of leading spaces.
private func indent(of line: String) -> Int {
    line.prefix { $0 == " " }.count
}

/// Returns the line without the spaces at its end.
private func trimmingTrailingSpaces(_ line: String) -> String {
    var line = line
    while line.last?.isWhitespace == true { line.removeLast() }
    return line
}

/// Returns whether the line is the wrapped rest of the previous one.
private func continues(_ line: Line, _ previous: Line, wrapWidth: Int) -> Bool {
    let body = line.body
    guard !body.isEmpty, !previous.body.isEmpty, line.depth == previous.depth,
          body.prefixMatch(of: listMarker) == nil, !standsAlone(line), !body.hasPrefix("\u{23BF}")
    else { return false }
    let firstWord = body.prefix { !$0.isWhitespace }
    return previous.width + 1 + firstWord.count > wrapWidth
}

/// Returns whether the line is a heading, a table row, or a drawing that is never joined.
private func standsAlone(_ line: Line) -> Bool {
    guard let first = line.body.first else { return false }
    return "#|\u{2605}".contains(first) || boxDrawing.contains(first)
}

/// Returns the Markdown rows of the box table that starts at an index, and the index after it.
private func table(in lines: [Line], at start: Int) -> (rows: [String], end: Int)? {
    let depth = lines[start].depth
    let box = lines[start...].prefix { line in
        guard line.depth == depth, let first = line.body.first, let last = line.body.last else { return false }
        return "\u{250C}\u{2502}\u{251C}\u{2514}".contains(first) && "\u{2510}\u{2502}\u{2524}\u{2518}".contains(last)
    }
    guard box.contains(where: { $0.body.contains("\u{252C}") || $0.body.contains("\u{253C}") }) else { return nil }

    let hasSeparators = box.contains { $0.body.first == "\u{251C}" }
    var rows: [[String]] = []
    var startsRow = true
    for line in box {
        guard line.body.first == "\u{2502}" else {
            startsRow = true
            continue
        }
        let cells = line.body.dropFirst().dropLast()
            .split(separator: "\u{2502}", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "|", with: "\\|") }
        if startsRow || !hasSeparators {
            rows.append(cells)
        } else {
            rows[rows.count - 1] = zip(rows[rows.count - 1], cells).map { head, rest in
                [head, rest].filter { !$0.isEmpty }.joined(separator: " ")
            }
        }
        startsRow = false
    }
    guard let header = rows.first else { return nil }
    rows.insert(header.map { _ in "---" }, at: 1)
    let prefix = lines[start].quotePrefix
    return (rows.map { prefix + "| " + $0.joined(separator: " | ") + " |" }, box.endIndex)
}
