#!/usr/bin/env swift
// Renders RamBar.appicon (1024×1024 PNG) entirely in code:
// dark slate canvas, glowing green memory-gauge capsule, RAM stick below.
// Usage: swift Tools/make-icon.swift <output.png>
import AppKit

guard CommandLine.arguments.count > 1 else {
    FileHandle.standardError.write("usage: make-icon.swift <out.png>\n".data(using: .utf8)!)
    exit(1)
}
let outPath = CommandLine.arguments[1]
let S: CGFloat = 1024

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r/255, green: g/255, blue: b/255, alpha: a)
}

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// ---------- background: rounded-rect canvas with vertical gradient ----------
let inset: CGFloat = 64
let bgRect = NSRect(x: inset, y: inset, width: S - 2*inset, height: S - 2*inset)
let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: 224, yRadius: 224)
NSGradient(colors: [rgb(46, 56, 70), rgb(24, 30, 39)])!.draw(in: bgPath, angle: 90)
// soft top sheen
let sheen = NSBezierPath(roundedRect: NSRect(x: inset, y: S*0.55, width: S - 2*inset, height: S*0.45 - inset),
                         xRadius: 224, yRadius: 224)
NSGradient(colors: [rgb(255, 255, 255, 0.06), rgb(255, 255, 255, 0)])!.draw(in: sheen, angle: 90)
// hairline border
rgb(255, 255, 255, 0.10).setStroke(); bgPath.lineWidth = 3; bgPath.stroke()

// ---------- geometry helpers (AppKit coords: origin bottom-left) ----------
let capW: CGFloat = 680, capH: CGFloat = 210
let capX = (S - capW)/2, capY: CGFloat = 560   // capsule block

// ---------- glow behind the capsule (radial fade, clipped to canvas) ----------
let glowCenter = NSPoint(x: S/2, y: capY + capH/2)
NSGraphicsContext.current!.saveGraphicsState()
bgPath.addClip()
if let ctx = NSGraphicsContext.current?.cgContext,
   let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                         colors: [rgb(61, 220, 111, 0.28).cgColor,
                                  rgb(61, 220, 111, 0.0).cgColor] as CFArray,
                         locations: [0, 1]) {
    ctx.drawRadialGradient(grad, startCenter: glowCenter, startRadius: 0,
                           endCenter: glowCenter, endRadius: capW * 0.72,
                           options: [])
}
NSGraphicsContext.current!.restoreGraphicsState()

// ---------- capsule shell ----------
let capPath = NSBezierPath(roundedRect: NSRect(x: capX, y: capY, width: capW, height: capH),
                           xRadius: capH/2, yRadius: capH/2)
rgb(12, 16, 22).setFill(); capPath.fill()

// green fill — ~66% (echoes the menu-bar pill)
let pad: CGFloat = 20
let innerW = capW - 2*pad, fillFrac: CGFloat = 0.66
let greenRect = NSRect(x: capX + pad, y: capY + pad,
                       width: innerW * fillFrac, height: capH - 2*pad)
let greenPath = NSBezierPath(roundedRect: greenRect, xRadius: (capH - 2*pad)/2,
                             yRadius: (capH - 2*pad)/2)
NSGradient(colors: [rgb(38, 166, 91), rgb(61, 220, 111)])!.draw(in: greenPath, angle: 0)
// highlight sliver along the top of the green fill
let hiRect = NSRect(x: greenRect.minX + 30, y: greenRect.maxY - 46,
                    width: greenRect.width - 70, height: 22)
rgb(255, 255, 255, 0.28).setFill()
NSBezierPath(roundedRect: hiRect, xRadius: 11, yRadius: 11).fill()

// tick marks in the empty part of the capsule
rgb(255, 255, 255, 0.35).setStroke()
for i in 1...4 {
    let tx = greenRect.maxX + (capW - pad - greenRect.maxX) * CGFloat(i)/5
    let tick = NSBezierPath()
    tick.move(to: NSPoint(x: tx, y: capY + capH*0.32))
    tick.line(to: NSPoint(x: tx, y: capY + capH*0.68))
    tick.lineWidth = 8; tick.lineCapStyle = .round
    tick.stroke()
}

// capsule rim
rgb(255, 255, 255, 0.14).setStroke(); capPath.lineWidth = 4; capPath.stroke()

// ---------- RAM stick below ----------
let stickW: CGFloat = 680, stickH: CGFloat = 170
let stickX = (S - stickW)/2, stickY: CGFloat = 250
let stick = NSBezierPath(roundedRect: NSRect(x: stickX, y: stickY, width: stickW, height: stickH),
                         xRadius: 26, yRadius: 26)
rgb(50, 61, 77).setFill(); stick.fill()
rgb(255, 255, 255, 0.10).setStroke(); stick.lineWidth = 3; stick.stroke()

// chips on the stick
rgb(28, 34, 44).setFill()
for i in 0..<4 {
    let cw: CGFloat = 120, ch: CGFloat = 78
    let cx = stickX + 40 + CGFloat(i) * (cw + 27)
    NSBezierPath(roundedRect: NSRect(x: cx, y: stickY + stickH - ch - 30, width: cw, height: ch),
                 xRadius: 10, yRadius: 10).fill()
}

// gold contact pins with two notches
let pinY: CGFloat = stickY + 14, pinH: CGFloat = 34
rgb(212, 175, 55).setFill()
var px = stickX + 24
while px < stickX + stickW - 40 {
    let inNotch = (px > stickX + stickW*0.30 && px < stickX + stickW*0.36) ||
                  (px > stickX + stickW*0.64 && px < stickX + stickW*0.70)
    if !inNotch {
        NSBezierPath(roundedRect: NSRect(x: px, y: pinY, width: 22, height: pinH),
                     xRadius: 4, yRadius: 4).fill()
    }
    px += 32
}

NSGraphicsContext.restoreGraphicsState()
guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
try! png.write(to: URL(fileURLWithPath: outPath))
print("wrote \(outPath)")