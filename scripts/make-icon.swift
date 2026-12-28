#!/usr/bin/env swift
// 生成 App 图标：暖米白渐变底 + 炭黑分叉调音叉 + 暖橙圆点（几何按 1024 画布量取，与用户提供的原图一致）。
// 线上 AppIcon-1024.png 直接用的原图（Design 稿像素），本脚本是同几何的纯矢量重绘，需要改尺寸 / 配色时用。
// 用法：swift scripts/make-icon.swift Tuno/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let out = CommandLine.arguments.dropFirst().first { $0.hasSuffix(".png") } ?? "AppIcon-1024.png"
let size = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError("no context") }

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(colorSpace: cs, components: [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, 1])!
}

// 底：左上 #FAF9F5 → 右下 #E6E2D7（CG 坐标 y 向上）
let gradient = CGGradient(colorsSpace: cs, colors: [rgb(0xFAF9F5), rgb(0xEFEDE7), rgb(0xE6E2D7)] as CFArray, locations: [0, 0.5, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: CGFloat(size)), end: CGPoint(x: CGFloat(size), y: 0), options: [])

// 图像坐标（y 向下）→ CG 坐标
func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: Double(size) - y) }
let w: CGFloat = 85
ctx.setStrokeColor(rgb(0x24272C))
ctx.setLineWidth(w)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 26, color: rgb(0x24272C).copy(alpha: 0.18)!)

// 叉身：两臂 + 底部半圆，一笔画完
ctx.move(to: p(341, 299.5))
ctx.addLine(to: p(341, 432))
for i in 1...96 {
    let deg = 180.0 - 180.0 * Double(i) / 96
    let rad = deg * .pi / 180
    ctx.addLine(to: p(511.5 + 170.5 * cos(rad), 432 + 170.5 * sin(rad)))
}
ctx.addLine(to: p(682, 299.5))
ctx.strokePath()

// 底部短茎
ctx.move(to: p(511.5, 602.5))
ctx.addLine(to: p(511.5, 776.5))
ctx.strokePath()

// 圆点（暖橙）
ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: rgb(0x24272C).copy(alpha: 0.16)!)
ctx.setFillColor(rgb(0xC78853))
let r: Double = 42
ctx.fillEllipse(in: CGRect(x: 511.5 - r, y: Double(size) - 429 - r, width: 2 * r, height: 2 * r))

let image = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("write failed") }
print("wrote \(out)")