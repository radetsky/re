// SPDX-License-Identifier: AGPL-3.0-or-later
//
// redit - a small plain-text scratchpad for macOS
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

/// Draws the app icon on a 1024 x 1024 canvas in the current graphics context.
func drawIcon() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(srgbRed: 0.09, green: 0.10, blue: 0.13, alpha: 1),
               ending: NSColor(srgbRed: 0.22, green: 0.24, blue: 0.30, alpha: 1))!.draw(in: tile, angle: 90)

    let letter = NSAttributedString(string: "r", attributes: [
        .font: NSFont.monospacedSystemFont(ofSize: 600, weight: .bold),
        .foregroundColor: NSColor(srgbRed: 0.95, green: 0.95, blue: 0.93, alpha: 1),
    ])
    letter.draw(at: NSPoint(x: 205, y: 205))

    NSColor(srgbRed: 1.0, green: 0.66, blue: 0.20, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 600, y: 330, width: 170, height: 360), xRadius: 20, yRadius: 20).fill()
}

/// Returns the icon rendered as PNG data with the given width and height in pixels.
func iconPNG(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let scale = NSAffineTransform()
    scale.scale(by: CGFloat(pixels) / 1024)
    scale.concat()
    drawIcon()
    return bitmap.representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count == 2 else {
    fputs("usage: make_icon.swift <output.iconset>\n", stderr)
    exit(2)
}
let iconset = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 1 ? "" : "@\(scale)x"
        let file = iconset.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
        try iconPNG(pixels: points * scale).write(to: file)
    }
}
