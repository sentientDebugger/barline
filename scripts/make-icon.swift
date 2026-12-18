#!/usr/bin/env swift
// Draws the 1024 px app icon: a cream meter face with a tick arc and a red
// needle on the green-grey panel, with four beat lamps underneath.
//
// Usage: swift scripts/make-icon.swift Barline/Assets.xcassets/AppIcon.appiconset/AppIcon.png

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <output.png>\n".utf8))
    exit(2)
}
let output = URL(fileURLWithPath: CommandLine.arguments[1])

func color(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
// No alpha channel: App Store icons must be opaque.
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: 1, y: -1)   // top-left origin, y down

// Panel.
ctx.setFillColor(color(0x3B4A42))
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

// Bezel and meter face.
let bezel = CGRect(x: 120, y: 210, width: 784, height: 524)
ctx.addPath(CGPath(roundedRect: bezel, cornerWidth: 64, cornerHeight: 64, transform: nil))
ctx.setFillColor(color(0x1E2622))
ctx.fillPath()
let face = bezel.insetBy(dx: 26, dy: 26)
let facePath = CGPath(roundedRect: face, cornerWidth: 42, cornerHeight: 42, transform: nil)
ctx.addPath(facePath)
ctx.setFillColor(color(0xF1E9D2))
ctx.fillPath()

ctx.saveGState()
ctx.addPath(facePath)
ctx.clip()
let pivot = CGPoint(x: 512, y: face.maxY - 40)
func point(_ degrees: Double, _ radius: Double) -> CGPoint {
    let a = degrees * .pi / 180
    return CGPoint(x: pivot.x + radius * sin(a), y: pivot.y - radius * cos(a))
}

// Tick arc: -45...45 degrees from vertical, major ticks every third.
ctx.setStrokeColor(color(0x2A2723))
ctx.setLineCap(.round)
for i in 0...12 {
    let degrees = -45 + Double(i) * 7.5
    let major = i % 3 == 0
    ctx.setLineWidth(major ? 14 : 8)
    ctx.move(to: point(degrees, major ? 326 : 348))
    ctx.addLine(to: point(degrees, 380))
    ctx.strokePath()
}

// Needle mid-swing.
ctx.setStrokeColor(color(0xC8372D))
ctx.setLineWidth(18)
ctx.move(to: pivot)
ctx.addLine(to: point(-20, 420))
ctx.strokePath()
ctx.setFillColor(color(0x2A2723))
ctx.fillEllipse(in: CGRect(x: pivot.x - 34, y: pivot.y - 34, width: 68, height: 68))
ctx.setFillColor(color(0xC8372D))
ctx.fillEllipse(in: CGRect(x: pivot.x - 12, y: pivot.y - 12, width: 24, height: 24))
ctx.restoreGState()

// Beat lamps: downbeat (red, off), beat 2 lit, beats 3-4 off.
let lampY: CGFloat = 832
let lamps: [(x: CGFloat, hex: UInt32, lit: Bool)] = [
    (395, 0x6B2A22, false), (473, 0xFFF3D1, true), (551, 0x4A4A3F, false), (629, 0x4A4A3F, false),
]
for lamp in lamps {
    ctx.saveGState()
    if lamp.lit {
        ctx.setShadow(offset: .zero, blur: 36, color: CGColor(srgbRed: 1, green: 0.93, blue: 0.75, alpha: 0.9))
    }
    ctx.setFillColor(color(lamp.hex))
    ctx.fillEllipse(in: CGRect(x: lamp.x - 24, y: lampY - 24, width: 48, height: 48))
    ctx.restoreGState()
}

guard let image = ctx.makeImage(),
      let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    FileHandle.standardError.write(Data("could not create the image\n".utf8))
    exit(1)
}
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else {
    FileHandle.standardError.write(Data("could not write \(output.path)\n".utf8))
    exit(1)
}
print("wrote \(output.path)")
