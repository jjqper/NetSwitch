// NetSwitch 图标生成器（CoreGraphics 矢量绘制 → iconset）
// 图形：Lucide "arrow-left-right"（ISC License）白色双向箭头
//      + 左右两个白色网络节点圆点（上方箭头指向左侧节点，下方箭头指向右侧节点）
// 含义：两个网络节点（主路由 / 旁路由）之间双向切换
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count >= 2 else { fputs("usage: render_icon <out.iconset>\n", stderr); exit(1) }
let outDir = URL(fileURLWithPath: args[1])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func render(size: Int) -> CGImage {
    let S = CGFloat(size)
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                        bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high
    let k = S / 1024.0

    // macOS 标准网格：1024 画布内 824×824 圆角方，四边留 100
    let rect = CGRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k)
    let radius = 185 * k
    let body = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // 1) 投影
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12 * k), blur: 26 * k,
                  color: CGColor(srgbRed: 0, green: 0.08, blue: 0.3, alpha: 0.32))
    ctx.addPath(body)
    ctx.setFillColor(color(0x1E5BE0))
    ctx.fillPath()
    ctx.restoreGState()

    // 2) 底色渐变（左上亮蓝 → 右下深蓝）+ 柔光 + 底部压暗
    ctx.saveGState()
    ctx.addPath(body)
    ctx.clip()
    let grad = CGGradient(colorsSpace: cs, colors: [color(0x4FA8FF), color(0x2563EB), color(0x1A46C9)] as CFArray,
                          locations: [0.0, 0.55, 1.0])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: rect.minX, y: rect.maxY),
                           end: CGPoint(x: rect.maxX, y: rect.minY), options: [])

    let glow = CGGradient(colorsSpace: cs, colors: [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0.0)] as CFArray,
                          locations: [0, 1])!
    let gc = CGPoint(x: rect.midX, y: rect.maxY - 40 * k)
    ctx.drawRadialGradient(glow, startCenter: gc, startRadius: 0, endCenter: gc,
                           endRadius: 520 * k, options: [])

    let shade = CGGradient(colorsSpace: cs, colors: [color(0x0B2A8A, 0.0), color(0x0B2A8A, 0.35)] as CFArray,
                           locations: [0, 1])!
    ctx.drawLinearGradient(shade, start: CGPoint(x: rect.midX, y: rect.midY),
                           end: CGPoint(x: rect.midX, y: rect.minY), options: [])
    ctx.restoreGState()

    // 3) 内描边高光
    ctx.saveGState()
    let inset = 2.5 * k
    let inner = CGPath(roundedRect: rect.insetBy(dx: inset, dy: inset),
                       cornerWidth: radius - inset, cornerHeight: radius - inset, transform: nil)
    ctx.addPath(inner)
    ctx.setStrokeColor(color(0xFFFFFF, 0.22))
    ctx.setLineWidth(3 * k)
    ctx.strokePath()
    ctx.restoreGState()

    // 4) 图形：以 24 网格坐标绘制（y 向下），统一按画布中心 (512, 512) 缩放平移
    let side: CGFloat = 0.46                       // 图形边长占底块比例
    let u = side * 824.0 / 24.0                    // 每网格单位对应 1024 画布像素
    let cx: CGFloat = 512.0, cy: CGFloat = 512.0   // 画布中心（左上原点坐标）
    let cxCG = cx * k, cyCG = (1024 - cy) * k

    /// 左上原点的画布坐标 → CG 坐标
    func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * k, y: (1024 - y) * k) }

    // 4a) 两个网络节点：位于箭头指向的端点外侧
    let nodeR: CGFloat = 62.0
    let nodeGap: CGFloat = 96.0                    // 节点圆心到箭头尖端的水平距离
    let topRowY = cy - (12 - 7) * u                // 上方箭头所在行（图标坐标 y=7 在中心上方）
    let botRowY = cy + (17 - 12) * u               // 下方箭头所在行
    let tipLeftX = cx + (4 - 12) * u               // 左向箭头尖端
    let tipRightX = cx + (20 - 12) * u             // 右向箭头尖端
    for (nx, ny) in [(tipLeftX - nodeGap, topRowY), (tipRightX + nodeGap, botRowY)] {
        let c = pt(nx, ny)
        let r = nodeR * k
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8 * k), blur: 14 * k,
                      color: CGColor(srgbRed: 0, green: 0.05, blue: 0.25, alpha: 0.25))
        ctx.setFillColor(color(0xFFFFFF))
        ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.fillPath()
        ctx.restoreGState()
    }

    // 4b) 双向箭头：Lucide arrow-left-right，白线圆头，略粗于线性图标适配 Dock
    let strokeUnits: CGFloat = 2.45
    ctx.saveGState()
    ctx.translateBy(x: cxCG, y: cyCG)
    ctx.scaleBy(x: u * k, y: -u * k)
    ctx.translateBy(x: -12, y: -12)
    ctx.setShadow(offset: CGSize(width: 0, height: -0.42), blur: 0.55,
                  color: CGColor(srgbRed: 0, green: 0.05, blue: 0.25, alpha: 0.30))
    ctx.setStrokeColor(color(0xFFFFFF))
    ctx.setLineWidth(strokeUnits)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    let p = CGMutablePath()
    // 上方：左向箭头（指向左侧节点）
    p.move(to: CGPoint(x: 8, y: 3)); p.addLine(to: CGPoint(x: 4, y: 7)); p.addLine(to: CGPoint(x: 8, y: 11))
    p.move(to: CGPoint(x: 4, y: 7)); p.addLine(to: CGPoint(x: 20, y: 7))
    // 下方：右向箭头（指向右侧节点）
    p.move(to: CGPoint(x: 16, y: 21)); p.addLine(to: CGPoint(x: 20, y: 17)); p.addLine(to: CGPoint(x: 16, y: 13))
    p.move(to: CGPoint(x: 20, y: 17)); p.addLine(to: CGPoint(x: 4, y: 17))
    ctx.addPath(p)
    ctx.strokePath()
    ctx.restoreGState()

    return ctx.makeImage()!
}

let variants: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]

for (name, px) in variants {
    let img = render(size: px)
    let url = outDir.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}
print("iconset written to \(outDir.path)")
