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

/// The saved state of one editor window.
struct SavedWindow: Codable {
    let text: String
    let frame: NSRect
}

/// The file that keeps the open windows between launches.
struct SessionStore {
    private let folder: URL
    private let file: URL

    /// Creates a store in the named folder under Application Support.
    init(folderName: String) {
        folder = URL.applicationSupportDirectory.appending(path: folderName, directoryHint: .isDirectory)
        file = folder.appending(path: "session.json")
    }

    /// Returns the saved windows, or none if nothing was saved. Throws if the saved file cannot be read.
    func load() throws -> [SavedWindow] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try JSONDecoder().decode([SavedWindow].self, from: Data(contentsOf: file))
    }

    /// Replaces the saved windows, leaving the previous ones intact if it throws.
    func save(_ windows: [SavedWindow]) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(windows).write(to: file, options: .atomic)
    }

    /// Renames the saved file so that later saves do not overwrite it, and returns its new location.
    func setAside() throws -> URL {
        let copy = folder.appending(path: "session-unreadable-\(UUID().uuidString).json")
        try FileManager.default.moveItem(at: file, to: copy)
        return copy
    }
}
