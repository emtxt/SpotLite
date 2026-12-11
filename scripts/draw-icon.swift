import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

private func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 255) / 255,
        green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255,
        alpha: alpha
    )
}

private func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

private func fill(_ path: CGPath, with color: CGColor, in context: CGContext) {
    context.addPath(path)
    context.setFillColor(color)
    context.fillPath()
}

private func stroke(_ path: CGPath, with color: CGColor, width: CGFloat, in context: CGContext) {
    context.addPath(path)
    context.setStrokeColor(color)
    context.setLineWidth(width)
    context.strokePath()
}

private func gradient(
    _ colors: [CGColor], from start: CGPoint, to end: CGPoint, inside path: CGPath, in context: CGContext
) {
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: nil)!
    context.saveGState()
    context.addPath(path)
    context.clip()
    context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    context.restoreGState()
}

private func glow(
    _ tint: UInt32, opacity: CGFloat, at center: CGPoint, radius: CGFloat, in context: CGContext
) {
    let colors = [color(tint, alpha: opacity), color(tint, alpha: 0)]
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: nil)!
    context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: radius, options: [])
}

private func drawBackground(in context: CGContext) {
    let plate = roundedRect(CGRect(x: 86, y: 76, width: 852, height: 852), radius: 190)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -19), blur: 39, color: color(0x030916, alpha: 0.48))
    fill(plate, with: color(0x0B182D), in: context)
    context.restoreGState()

    gradient([color(0x233863), color(0x111F39), color(0x0A1528)],
             from: CGPoint(x: 200, y: 95), to: CGPoint(x: 765, y: 922), inside: plate, in: context)
    context.saveGState()
    context.addPath(plate)
    context.clip()
    glow(0x398BC6, opacity: 0.28, at: CGPoint(x: 320, y: 290), radius: 540, in: context)
    glow(0x20E6BC, opacity: 0.31, at: CGPoint(x: 648, y: 627), radius: 329, in: context)
    context.restoreGState()

    let rim = roundedRect(CGRect(x: 88, y: 78, width: 848, height: 848), radius: 188)
    stroke(rim, with: color(0xB9DBFF, alpha: 0.22), width: 4, in: context)
}

private func drawProjector(in context: CGContext, detailed: Bool) {
    context.saveGState()
    context.translateBy(x: 352, y: 337)
    context.rotate(by: .pi / 5)

    let beam = CGMutablePath()
    beam.move(to: CGPoint(x: 33, y: -56))
    beam.addLine(to: CGPoint(x: 357, y: -153))
    beam.addQuadCurve(to: CGPoint(x: 357, y: 153), control: CGPoint(x: 471, y: 0))
    beam.addLine(to: CGPoint(x: 33, y: 56))
    beam.closeSubpath()
    gradient([color(0xCCFFF0), color(0x55E9CA, alpha: 0.76), color(0x5EF7CE, alpha: 0.18)],
             from: CGPoint(x: 34, y: 0), to: CGPoint(x: 412, y: 0), inside: beam, in: context)

    if detailed {
        let edge = CGMutablePath()
        edge.move(to: CGPoint(x: 39, y: -53))
        edge.addLine(to: CGPoint(x: 357, y: -149))
        stroke(edge, with: color(0xC2FFED, alpha: 0.50), width: 4, in: context)
    }

    let body = roundedRect(CGRect(x: -97, y: -66, width: 143, height: 132), radius: 33)
    gradient([color(0x577F9B), color(0x28455F), color(0x1B334D)],
             from: CGPoint(x: -37, y: -65), to: CGPoint(x: -37, y: 67), inside: body, in: context)
    stroke(body, with: color(0xB2D7E1, alpha: 0.41), width: 5, in: context)

    let lens = roundedRect(CGRect(x: 16, y: -77, width: 52, height: 154), radius: 22)
    gradient([color(0xF5FFFA), color(0x9EFFDF), color(0x3CC6AE)],
             from: CGPoint(x: 33, y: -77), to: CGPoint(x: 41, y: 77), inside: lens, in: context)

    if detailed {
        let highlight = roundedRect(CGRect(x: -75, y: -45, width: 67, height: 10), radius: 5)
        fill(highlight, with: color(0xC6E9F0, alpha: 0.43), in: context)
    }

    context.restoreGState()
}

private func drawAppTile(in context: CGContext, detailed: Bool) {
    context.saveGState()
    context.translateBy(x: 647, y: 589)
    context.rotate(by: -.pi / 13)

    let depth = roundedRect(CGRect(x: -98, y: -84, width: 196, height: 196), radius: 49)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -14), blur: 23, color: color(0x07192D, alpha: 0.45))
    fill(depth, with: color(0x26A794), in: context)
    context.restoreGState()

    let face = roundedRect(CGRect(x: -98, y: -98, width: 196, height: 196), radius: 49)
    gradient([color(0xF0FFEF), color(0xB0FBD3), color(0x66E5BA)],
             from: CGPoint(x: -78, y: -95), to: CGPoint(x: 88, y: 96), inside: face, in: context)
    stroke(face, with: color(0xEDFFF1, alpha: 0.66), width: 5, in: context)

    if detailed {
        for x: CGFloat in [-52, 8] {
            for y: CGFloat in [-52, 8] {
                let square = roundedRect(CGRect(x: x, y: y, width: 44, height: 44), radius: 11)
                fill(square, with: color(0x1A5F63), in: context)
            }
        }
    }

    context.restoreGState()
}

private func writeIconPNG(pixels: Int, to url: URL) throws {
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: colorSpace, bitmapInfo: bitmapInfo) else {
        throw IconError.render
    }

    let scale = CGFloat(pixels) / 1024
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: scale, y: -scale)
    drawBackground(in: context)
    drawProjector(in: context, detailed: pixels >= 48)
    drawAppTile(in: context, detailed: pixels >= 32)

    guard let image = context.makeImage(),
          let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw IconError.render
    }
    CGImageDestinationAddImage(output, image, nil)
    guard CGImageDestinationFinalize(output) else { throw IconError.render }
}

private enum IconError: LocalizedError {
    case render
    case package

    var errorDescription: String? {
        switch self {
        case .render: "Couldn’t render the SpotLite icon."
        case .package: "Couldn’t package the SpotLite icon with iconutil."
        }
    }
}

private func makeIcon() throws {
    let files = FileManager.default
    let scratch = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let iconset = scratch.appendingPathComponent("SpotLite.iconset", isDirectory: true)
    try files.createDirectory(at: iconset, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: scratch) }

    for size in [16, 32, 128, 256, 512] {
        try writeIconPNG(pixels: size, to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
        try writeIconPNG(pixels: size * 2, to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
    }

    let resources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources", isDirectory: true)
    let output = resources.appendingPathComponent("SpotLite.icns")
    let iconutil = Process()
    iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    iconutil.arguments = ["--convert", "icns", "--output", output.path, iconset.path]
    try iconutil.run()
    iconutil.waitUntilExit()
    guard iconutil.terminationStatus == 0 else { throw IconError.package }
    print("Wrote \(output.path)")
}

do {
    try makeIcon()
} catch {
    FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
    exit(EXIT_FAILURE)
}
