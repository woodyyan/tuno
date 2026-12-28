#!/usr/bin/env swift
// 生成 App 图标：共振紫渐变底 + 白色「同心」标识（几何同 brand/v2/build.py）。
// 用法：swift scripts/make-icon.swift Tuno/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// 脚本模式下 arguments 里会混入编译器参数，取第一个 .png 路径
let out = CommandLine.arguments.dropFirst().first { $0.hasSuffix(".png") } ?? "AppIcon-1024.png"
let size = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError("no context") }

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(colorSpace: cs, components: [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, 1])!
}

// 背景：左上 #6D5CEA → 右下 #4F46E5（CG 坐标 y 向上）
let gradient = CGGradient(colorsSpace: cs, colors: [rgb(0x6D5CEA), rgb(0x4F46E5)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: CGFloat(size)), end: CGPoint(x: CGFloat(size), y: 0), options: [])

// 标识占画布 58%
let markSize = CGFloat(size) * 0.58
let k = markSize / 960
let c = CGPoint(x: CGFloat(size) / 2, y: CGFloat(size) / 2)
ctx.setStrokeColor(rgb(0xFFFFFF))
ctx.setFillColor(rgb(0xFFFFFF))
ctx.setLineWidth(72 * k)
ctx.setLineCap(.butt)
func arc(_ from: Double, _ to: Double) {
    let steps = 140
    for i in 0...steps {
        let deg = from + (to - from) * Double(i) / Double(steps)
        let rad = deg * .pi / 180
        // 屏幕坐标 y 向下 → CG 坐标翻转
        let p = CGPoint(x: c.x + 396 * k * cos(rad), y: c.y - 396 * k * sin(rad))
        if i == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
    }
    ctx.strokePath()
}
arc(290, 430)
arc(110, 250)
let d = 120 * k
ctx.fillEllipse(in: CGRect(x: c.x - d, y: c.y - d, width: 2 * d, height: 2 * d))

let image = ctx.makeImage()!
let url = URL(fileURLWithPath: out)
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("write failed") }
print("wrote \(out)")
