import AppKit
import CoreGraphics
import Foundation

func drawIcon(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { fatalError("No graphics context") }

    let s = CGFloat(size)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    let inset = s * 0.098
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Outer ambient shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.038, color: NSColor.black.withAlphaComponent(0.42).cgColor)
    ctx.setFillColor(NSColor(red: 0.051, green: 0.067, blue: 0.090, alpha: 1).cgColor)
    ctx.addPath(cardPath)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to macOS squircle
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()

    // 1. GitHub Primer Dark Canvas (#0D1117 -> #161B22)
    let bgColors = [
        NSColor(red: 0.043, green: 0.055, blue: 0.075, alpha: 1).cgColor,
        NSColor(red: 0.051, green: 0.067, blue: 0.090, alpha: 1).cgColor,
        NSColor(red: 0.086, green: 0.106, blue: 0.133, alpha: 1).cgColor
    ] as CFArray
    if let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        ctx.drawLinearGradient(bgGrad, start: CGPoint(x: cardRect.minX, y: cardRect.minY), end: CGPoint(x: cardRect.maxX, y: cardRect.maxY), options: [])
    }

    // 2. Subtle GitHub Accent Blue (#58A6FF) top-left glow + Contribution Green (#3FB950) bottom-right glow
    if let blueGlow = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            NSColor(red: 0.345, green: 0.651, blue: 1.0, alpha: 0.22).cgColor,
            NSColor(red: 0.345, green: 0.651, blue: 1.0, alpha: 0.0).cgColor
        ] as CFArray,
        locations: [0.0, 1.0]
    ) {
        let center = CGPoint(x: cardRect.minX + cardRect.width * 0.24, y: cardRect.maxY - cardRect.height * 0.20)
        ctx.drawRadialGradient(blueGlow, startCenter: center, startRadius: 0, endCenter: center, endRadius: cardRect.width * 0.62, options: [])
    }

    if let greenGlow = CGGradient(
        colorsSpace: colorSpace,
        colors: [
            NSColor(red: 0.247, green: 0.725, blue: 0.314, alpha: 0.20).cgColor,
            NSColor(red: 0.247, green: 0.725, blue: 0.314, alpha: 0.0).cgColor
        ] as CFArray,
        locations: [0.0, 1.0]
    ) {
        let center = CGPoint(x: cardRect.maxX - cardRect.width * 0.20, y: cardRect.minY + cardRect.height * 0.22)
        ctx.drawRadialGradient(greenGlow, startCenter: center, startRadius: 0, endCenter: center, endRadius: cardRect.width * 0.58, options: [])
    }

    // 3. GitHub Contribution Heatmap Tiles in lower band (7 cols x 3 rows)
    let contribPalette: [NSColor] = [
        NSColor(red: 0.086, green: 0.106, blue: 0.133, alpha: 0.90), // #161B22
        NSColor(red: 0.055, green: 0.267, blue: 0.161, alpha: 0.92), // #0E4429
        NSColor(red: 0.000, green: 0.427, blue: 0.196, alpha: 0.95), // #006D32
        NSColor(red: 0.149, green: 0.651, blue: 0.255, alpha: 0.98), // #26A641
        NSColor(red: 0.224, green: 0.827, blue: 0.325, alpha: 1.00)  // #39D353
    ]
    let levels: [[Int]] = [
        [0, 1, 2, 1, 3, 2, 4],
        [1, 2, 3, 2, 4, 3, 2],
        [0, 1, 1, 3, 2, 4, 3]
    ]
    let cols = 7
    let rows = 3
    let tileGap = cardRect.width * 0.024
    let gridMarginX = cardRect.width * 0.12
    let gridW = cardRect.width - gridMarginX * 2
    let tileSize = (gridW - tileGap * CGFloat(cols - 1)) / CGFloat(cols)
    let gridStartY = cardRect.minY + cardRect.height * 0.115

    for r in 0..<rows {
        for c in 0..<cols {
            let x = cardRect.minX + gridMarginX + CGFloat(c) * (tileSize + tileGap)
            let y = gridStartY + CGFloat(r) * (tileSize + tileGap)
            let tileRect = CGRect(x: x, y: y, width: tileSize, height: tileSize)
            let tilePath = CGPath(roundedRect: tileRect, cornerWidth: tileSize * 0.24, cornerHeight: tileSize * 0.24, transform: nil)
            let lvl = levels[r][c]
            ctx.setFillColor(contribPalette[lvl].cgColor)
            ctx.addPath(tilePath)
            ctx.fillPath()
        }
    }

    // 4. Bold Git Branch / Repo Node Emblem in upper-left
    let trunkX = cardRect.minX + cardRect.width * 0.27
    let branchX = cardRect.minX + cardRect.width * 0.47
    let botY = cardRect.minY + cardRect.height * 0.54
    let topY = cardRect.minY + cardRect.height * 0.80
    let midY = cardRect.minY + cardRect.height * 0.72
    let strokeW = max(2.2, s * 0.040)

    ctx.saveGState()
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(strokeW)

    // Vertical main trunk
    ctx.setStrokeColor(NSColor(red: 0.902, green: 0.929, blue: 0.953, alpha: 0.95).cgColor)
    ctx.move(to: CGPoint(x: trunkX, y: botY))
    ctx.addLine(to: CGPoint(x: trunkX, y: topY))
    ctx.strokePath()

    // Curved feature branch
    ctx.setStrokeColor(NSColor(red: 0.345, green: 0.651, blue: 1.0, alpha: 0.98).cgColor)
    ctx.move(to: CGPoint(x: trunkX, y: botY + cardRect.height * 0.05))
    ctx.addCurve(
        to: CGPoint(x: branchX, y: midY),
        control1: CGPoint(x: trunkX, y: midY - cardRect.height * 0.02),
        control2: CGPoint(x: branchX, y: botY + cardRect.height * 0.06)
    )
    ctx.strokePath()
    ctx.restoreGState()

    // Git nodes (hollow dark-center rings like GitHub Octicons)
    let nodeR = cardRect.width * 0.068
    let ringW = max(1.8, s * 0.028)
    let nodeSpecs: [(CGPoint, NSColor)] = [
        (CGPoint(x: trunkX, y: topY), NSColor(red: 0.902, green: 0.929, blue: 0.953, alpha: 1)),
        (CGPoint(x: trunkX, y: botY), NSColor(red: 0.902, green: 0.929, blue: 0.953, alpha: 1)),
        (CGPoint(x: branchX, y: midY), NSColor(red: 0.345, green: 0.651, blue: 1.0, alpha: 1))
    ]
    for (pt, color) in nodeSpecs {
        let rRect = CGRect(x: pt.x - nodeR, y: pt.y - nodeR, width: nodeR * 2, height: nodeR * 2)
        ctx.setFillColor(NSColor(red: 0.051, green: 0.067, blue: 0.090, alpha: 1).cgColor)
        ctx.fillEllipse(in: rRect)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(ringW)
        ctx.strokeEllipse(in: rRect)
    }

    // 5. GitHub Star Gold Pill Badge on upper-right
    let badgeW = cardRect.width * 0.29
    let badgeH = cardRect.height * 0.26
    let badgeRect = CGRect(
        x: cardRect.maxX - badgeW - cardRect.width * 0.12,
        y: cardRect.maxY - badgeH - cardRect.height * 0.14,
        width: badgeW,
        height: badgeH
    )
    let badgePath = CGPath(roundedRect: badgeRect, cornerWidth: badgeW * 0.28, cornerHeight: badgeW * 0.28, transform: nil)
    ctx.setFillColor(NSColor(red: 0.086, green: 0.106, blue: 0.133, alpha: 0.95).cgColor)
    ctx.addPath(badgePath)
    ctx.fillPath()
    ctx.setStrokeColor(NSColor(red: 0.890, green: 0.702, blue: 0.255, alpha: 0.55).cgColor)
    ctx.setLineWidth(max(1.2, s * 0.008))
    ctx.addPath(badgePath)
    ctx.strokePath()

    // Draw crisp 5-point Star inside badge (#E3B341)
    let starCenter = CGPoint(x: badgeRect.midX, y: badgeRect.midY)
    let outerR = min(badgeRect.width, badgeRect.height) * 0.34
    let innerR = outerR * 0.44
    let starPath = CGMutablePath()
    for i in 0..<10 {
        let angle = CGFloat(i) * (.pi / 5.0) + (.pi / 2.0)
        let radius = (i % 2 == 0) ? outerR : innerR
        let p = CGPoint(x: starCenter.x + cos(angle) * radius, y: starCenter.y + sin(angle) * radius)
        if i == 0 { starPath.move(to: p) } else { starPath.addLine(to: p) }
    }
    starPath.closeSubpath()
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: s * 0.018, color: NSColor(red: 0.890, green: 0.702, blue: 0.255, alpha: 0.5).cgColor)
    ctx.setFillColor(NSColor(red: 0.890, green: 0.702, blue: 0.255, alpha: 1.0).cgColor)
    ctx.addPath(starPath)
    ctx.fillPath()
    ctx.restoreGState()

    // 6. GitHub Border Default (#30363D) rim
    ctx.setStrokeColor(NSColor(red: 0.188, green: 0.212, blue: 0.239, alpha: 0.95).cgColor)
    ctx.setLineWidth(max(1.2, s * 0.010))
    ctx.addPath(cardPath)
    ctx.strokePath()

    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let iconsetPath = URL(fileURLWithPath: outDir).appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: iconsetPath, withIntermediateDirectories: true)

let specs: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (px, filename) in specs {
    let rep = drawIcon(size: px)
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("PNG encode failed") }
    try png.write(to: iconsetPath.appendingPathComponent(filename))
    if px == 1024 {
        try png.write(to: URL(fileURLWithPath: outDir).appendingPathComponent("app-icon.png"))
    }
}
print("Generated iconset at \(iconsetPath.path)")
