//
//  NetSwitchApp.swift
//  NetSwitch —— macOS 主旁路由一键切换
//
//  Copyright © 2026 jjqper. MIT License.
//  作者：jjqper · 电子邮箱：jjqper@gmail.com
//
import SwiftUI
import AppKit

// 旁路由模式默认参数：网关与 DNS 可在界面修改，不强制指定
// 主路由模式：DHCP 自动获取地址、网关与 DNS
let NET_BASE = "192.168.2"
let NET_MASK = "255.255.255.0"
let NET_GATEWAY = "192.168.2.2"   // 网关默认值
let NET_DNS = "192.168.2.2"       // DNS 默认值

// MARK: - 数据模型

struct NetService: Identifiable, Equatable {
    let port: String
    let device: String
    let name: String
    var id: String { name }

    /// 是否无线网卡（下拉列表里据此显示 Wi‑Fi 或网线插头图标）
    var isWireless: Bool {
        let text = "\(port) \(name)".lowercased()
        return ["wi-fi", "wifi", "airport", "wlan", "wireless", "无线"].contains { text.contains($0) }
    }
}

/// 只保存必要状态：旁路由 IP 前缀/末位、网关、DNS、当前生效模式、上次选中的网卡
struct Saved: Codable, Equatable {
    var sideOctet: String = "48"
    var sideNetPrefix: String = NET_BASE     // IP 前三位，可编辑，默认 192.168.2
    var sideGateway: String = NET_GATEWAY
    var sideDNS: String = NET_DNS
    var sideMask: String = NET_MASK     // 旁路由子网掩码，默认 255.255.255.0
    var active: Int = -1          // 0 = 旁路由，1 = 主路由，-1 = 未知
    var preferredService: String = ""
    var nopasswdEnabled: Bool = false   // 免密开关（App 偏好，可随时关闭无需授权）
    var theme: String = "system"        // 外观：system 跟随系统 / light 白天 / dark 黑夜

    // 自定义解码：兼容旧配置（缺少前缀/网关/DNS/掩码字段时用默认值）
    enum CodingKeys: String, CodingKey {
        case sideOctet, sideNetPrefix, sideGateway, sideDNS, sideMask, active, preferredService, nopasswdEnabled, theme
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sideOctet = try c.decodeIfPresent(String.self, forKey: .sideOctet) ?? "48"
        sideNetPrefix = try c.decodeIfPresent(String.self, forKey: .sideNetPrefix) ?? NET_BASE
        sideGateway = try c.decodeIfPresent(String.self, forKey: .sideGateway) ?? NET_GATEWAY
        sideDNS = try c.decodeIfPresent(String.self, forKey: .sideDNS) ?? NET_DNS
        sideMask = try c.decodeIfPresent(String.self, forKey: .sideMask) ?? NET_MASK
        active = try c.decodeIfPresent(Int.self, forKey: .active) ?? -1
        preferredService = try c.decodeIfPresent(String.self, forKey: .preferredService) ?? ""
        nopasswdEnabled = try c.decodeIfPresent(Bool.self, forKey: .nopasswdEnabled) ?? false
        theme = try c.decodeIfPresent(String.self, forKey: .theme) ?? "system"
    }

    static func load() -> Saved {
        let url = stateURL()
        guard let data = try? Data(contentsOf: url),
              var obj = try? JSONDecoder().decode(Saved.self, from: data) else {
            return Saved()
        }
        let digits = obj.sideOctet.filter { $0.isNumber }
        obj.sideOctet = digits.isEmpty ? "48" : String(digits.prefix(3))
        if !isValidNetPrefix(obj.sideNetPrefix) { obj.sideNetPrefix = NET_BASE }
        if !isValidIPv4(obj.sideGateway) { obj.sideGateway = NET_GATEWAY }
        if !isValidIPv4(obj.sideDNS) { obj.sideDNS = NET_DNS }
        if !isValidIPv4(obj.sideMask) { obj.sideMask = NET_MASK }
        if !["system", "light", "dark"].contains(obj.theme) { obj.theme = "system" }
        return obj
    }

    func save() {
        let url = stateURL()
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(self) {
            try? data.write(to: url)
        }
    }
}

func stateURL() -> URL {
    let root = NSSearchPathForDirectoriesInDomains(
        .applicationSupportDirectory, .userDomainMask, true
    )[0]
    return URL(fileURLWithPath: root)
        .appendingPathComponent("NetSwitch", isDirectory: true)
        .appendingPathComponent("state.json")
}

// MARK: - 系统命令工具

func runCommand(_ path: String, _ args: [String]) -> String {
    let task = Process()
    task.launchPath = path
    task.arguments = args
    let pipe = Pipe()
    task.standardOutput = pipe
    task.standardError = pipe
    do { try task.run() } catch { return "" }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    return String(data: data, encoding: .utf8) ?? ""
}

func parseServiceLine(_ line: String) -> String? {
    let t = line.trimmingCharacters(in: .whitespaces)
    if t.hasPrefix("*") || !t.hasPrefix("(") { return nil }
    guard let close = t.firstIndex(of: ")") else { return nil }
    let after = t[t.index(after: close)...].trimmingCharacters(in: .whitespaces)
    return after.isEmpty ? nil : after
}

func parseHardwareLine(_ line: String) -> (String, String)? {
    let t = line.trimmingCharacters(in: .whitespaces)
    guard t.hasPrefix("(Hardware Port:") else { return nil }
    let body = t.trimmingCharacters(in: CharacterSet(charactersIn: "()"))
    var port = ""
    var device = ""
    for part in body.split(separator: ",") {
        let p = part.trimmingCharacters(in: .whitespaces)
        if p.hasPrefix("Hardware Port:") {
            port = String(p.dropFirst("Hardware Port:".count))
                .trimmingCharacters(in: .whitespaces)
        }
        if p.hasPrefix("Device:") {
            device = String(p.dropFirst("Device:".count))
                .trimmingCharacters(in: .whitespaces)
        }
    }
    return port.isEmpty ? nil : (port, device)
}

func isPhysicalNIC(port: String, device: String) -> Bool {
    let p = port.lowercased()
    // 排除虚拟接口；有线和无线物理网卡都保留
    let excluded = ["vpn", "wireguard", "bridge", "loopback", "virtual", "vlan"]
    if excluded.contains(where: { p.contains($0) }) { return false }
    let included = ["ethernet", "usb", "lan", "thunderbolt", "pci", "wi-fi", "airport"]
    if included.contains(where: { p.contains($0) }) { return true }
    return device.hasPrefix("en")
}

func detectServices() -> [NetService] {
    let output = runCommand("/usr/sbin/networksetup", ["-listnetworkserviceorder"])
    var result: [NetService] = []
    var pendingName: String? = nil
    for raw in output.split(separator: "\n") {
        let line = String(raw)
        if let name = parseServiceLine(line) {
            pendingName = name
            continue
        }
        if let (port, device) = parseHardwareLine(line), let name = pendingName {
            pendingName = nil
            if isPhysicalNIC(port: port, device: device) {
                result.append(NetService(port: port, device: device, name: name))
            }
        }
    }
    return result
}

struct CurrentConfig {
    var mode = ""
    var ip = ""
    var mask = ""
    var gateway = ""
    var dns = ""
}

func currentConfig(_ service: String) -> CurrentConfig {
    var result = CurrentConfig()
    guard !service.isEmpty else { return result }
    let raw = runCommand("/usr/sbin/networksetup", ["-getinfo", service])
    for rawLine in raw.split(separator: "\n") {
        let line = String(rawLine)
        if line.hasPrefix("IP address:") {
            result.ip = String(line.dropFirst("IP address:".count)).trimmingCharacters(in: .whitespaces)
        }
        if line.hasPrefix("Subnet mask:") {
            result.mask = String(line.dropFirst("Subnet mask:".count)).trimmingCharacters(in: .whitespaces)
        }
        if line.hasPrefix("Router:") {
            result.gateway = String(line.dropFirst("Router:".count)).trimmingCharacters(in: .whitespaces)
        }
        if line.contains("Configuration") {
            let rawMode = line.trimmingCharacters(in: .whitespaces).lowercased()
            if rawMode.contains("dhcp") {
                result.mode = "使用 DHCP"
            } else if rawMode.contains("manual") {
                result.mode = "手动"
            } else {
                result.mode = line.trimmingCharacters(in: .whitespaces)
            }
        }
    }
    let dns = runCommand("/usr/sbin/networksetup", ["-getdnsservers", service])
        .trimmingCharacters(in: .whitespacesAndNewlines)
    if dns.isEmpty || dns.lowercased().contains("aren't any") {
        result.dns = "未设置"
    } else {
        result.dns = dns
    }
    return result
}

func shellQuote(_ s: String) -> String {
    "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

func appleQuote(_ s: String) -> String {
    let escaped = s.replacingOccurrences(of: "\\", with: "\\\\")
                   .replacingOccurrences(of: "\"", with: "\\\"")
    return "\"" + escaped + "\""
}

func isValidIPv4(_ value: String) -> Bool {
    let parts = value.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 4 else { return false }
    for p in parts {
        guard !p.isEmpty, p.count <= 3,
              let n = Int(p), n >= 0, n <= 255,
              !(p.count > 1 && p.first == "0") else { return false }
    }
    return true
}

/// 校验 IP 前三位（三段，每段 0-255，无前导零）
func isValidNetPrefix(_ value: String) -> Bool {
    let parts = value.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 3 else { return false }
    for p in parts {
        guard !p.isEmpty, p.count <= 3,
              let n = Int(p), n >= 0, n <= 255,
              !(p.count > 1 && p.first == "0") else { return false }
    }
    return true
}

/// 从网关取前三段作为 IP 网段前缀；网关未填完时回退默认值
func ipPrefix(from gateway: String) -> String {
    let parts = gateway.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count >= 3, parts.prefix(3).allSatisfy({ !$0.isEmpty }) else { return NET_BASE }
    return parts.prefix(3).joined(separator: ".")
}

/// mode: 0 = 旁路由（固定 IP），1 = 主路由（DHCP）
func buildCommand(mode: Int, octet: String, prefix: String, gateway: String, dns: String, mask: String, service: String) -> String? {
    let modeCommand: String
    let dnsValue: String
    if mode == 0 {
        guard let o = Int(octet.trimmingCharacters(in: .whitespaces)), o >= 1, o <= 254,
              isValidNetPrefix(prefix), isValidIPv4(gateway), isValidIPv4(dns),
              isValidIPv4(mask) else {
            return nil
        }
        modeCommand = "/usr/sbin/networksetup -setmanual \(shellQuote(service)) \(prefix).\(o) \(mask) \(gateway)"
        dnsValue = dns
    } else {
        // DHCP 模式清空 DNS，交由 DHCP 服务器（主路由）自动下发
        modeCommand = "/usr/sbin/networksetup -setdhcp \(shellQuote(service))"
        return modeCommand + " && /usr/sbin/networksetup -setdnsservers \(shellQuote(service)) Empty"
    }
    return modeCommand + " && /usr/sbin/networksetup -setdnsservers \(shellQuote(service)) \(dnsValue)"
}

/// 每条 networksetup 命令的参数（不含可执行文件），供 sudo -n 免密调用
func buildSteps(mode: Int, octet: String, prefix: String, gateway: String, dns: String, mask: String, service: String) -> [[String]]? {
    if mode == 0 {
        guard let o = Int(octet.trimmingCharacters(in: .whitespaces)), o >= 1, o <= 254,
              isValidNetPrefix(prefix), isValidIPv4(gateway), isValidIPv4(dns),
              isValidIPv4(mask) else { return nil }
        return [
            ["-setmanual", service, "\(prefix).\(o)", mask, gateway],
            ["-setdnsservers", service, dns]
        ]
    }
    return [
        ["-setdhcp", service],
        ["-setdnsservers", service, "Empty"]
    ]
}

/// 非交互 sudo：已配置免密规则时静默成功，否则立即失败（不会弹密码）
func runSudo(_ args: [String]) -> (ok: Bool, detail: String) {
    runSudoTool("/usr/sbin/networksetup", args)
}

/// 通用非交互 sudo，用于执行免密规则允许的任意命令（如删除自身规则）
func runSudoTool(_ tool: String, _ args: [String]) -> (ok: Bool, detail: String) {
    let task = Process()
    task.launchPath = "/usr/bin/sudo"
    task.arguments = ["-n", tool] + args
    let out = Pipe(), err = Pipe()
    task.standardOutput = out
    task.standardError = err
    do {
        try task.run()
        task.waitUntilExit()
    } catch {
        return (false, error.localizedDescription)
    }
    let text = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    return (task.terminationStatus == 0, text.trimmingCharacters(in: .whitespacesAndNewlines))
}

// MARK: - 界面

/// 末位输入框：真实全选（输入即替换），但选中态绘制为白底蓝字，避免光标闪烁的错觉
final class OctetTextEditor: NSTextView {
    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        // 双击时全选，让“反白”状态可见且直接输入即可整体替换
        if event.clickCount >= 2 {
            setSelectedRange(NSRange(location: 0, length: (string as NSString).length))
        }
    }
}

final class OctetFocusState {
    var editor: NSTextView?
}

/// 通栏网卡选择下拉：直接使用 NSPopUpButton，保证各系统都是“全宽长条”，不随 macOS 26 的 Picker 新样式缩成胶囊
struct ServicePicker: NSViewRepresentable {
    let services: [NetService]
    @Binding var selection: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        popup.target = context.coordinator
        popup.action = #selector(Coordinator.changed(_:))
        popup.autoenablesItems = false
        popup.controlSize = .regular
        popup.font = NSFont.systemFont(ofSize: 14)
        popup.setContentHuggingPriority(.defaultLow, for: .horizontal)
        popup.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return popup
    }

    func updateNSView(_ popup: NSPopUpButton, context: Context) {
        context.coordinator.parent = self
        let titles = services.map { "\($0.name)  ·  \($0.device)" }
        if popup.itemTitles != titles {
            popup.removeAllItems()
            let font = NSFont.systemFont(ofSize: 14)
            popup.font = font
            for svc in services {
                popup.addItem(withTitle: "\(svc.name)  ·  \(svc.device)")
                popup.lastItem?.image = Self.icon(for: svc)
            }
        }
        if let idx = services.firstIndex(where: { $0.name == selection }),
           popup.indexOfSelectedItem != idx {
            popup.selectItem(at: idx)
        }
    }

    /// 网卡图标：macOS 26（Tahoe）系统「网络」设置风格的有色圆角方块
    /// 无线 → 蓝色方块 + 白色 Wi‑Fi 波纹；有线 → 灰色方块 + 白色 “<•••>” 以太网符号
    static func icon(for svc: NetService) -> NSImage? {
        tileIcon(wireless: svc.isWireless)
    }

    /// 自绘圆角方块网卡图标（20×20 画布，方块 18×18、圆角 4.6，上浅下深渐变 + 顶部柔光）
    /// 彩色图（非模板图），深色菜单里同样是蓝/灰底白符号，与系统设置里一致
    static func tileIcon(wireless: Bool) -> NSImage {
        drawTile(colors: wireless
                 ? [0x66AAFA, 0x3C86F6, 0x3A84F5]
                 : [0xB1B2B6, 0x8E8E93, 0x8C8C91]) {
            if wireless { drawWiFiGlyph() } else { drawEthernetGlyph() }
        }
    }

    /// 标题「当前网卡」用的 macOS 26（Tahoe）「网络」图标：同款蓝色圆角方块 + 白色地球（经纬网），
    /// 与下拉里的无线图标同底色，观感与系统设置的「网络」图标一致
    static func networkTileIcon() -> NSImage {
        drawTile(colors: [0x66AAFA, 0x3C86F6, 0x3A84F5]) {
            drawGlobeGlyph()
        }
    }

    /// 画 Tahoe 风格圆角方块底（蓝色 / 灰色三段渐变 + 左上柔光），再叠加白色符号
    private static func drawTile(colors hexes: [UInt32], glyph: () -> Void) -> NSImage {
        func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
            CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                    green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: a)
        }
        let img = NSImage(size: NSSize(width: 20, height: 20))
        img.lockFocus()
        defer { img.unlockFocus() }
        guard let ctx = NSGraphicsContext.current?.cgContext else { return img }
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let tile = CGRect(x: 1, y: 1, width: 18, height: 18)
        let path = CGPath(roundedRect: tile, cornerWidth: 4.6, cornerHeight: 4.6, transform: nil)

        // 底色：自顶部亮色向底部深色过渡（比例取自系统设置图标）
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let colors = hexes.map { color($0) }
        let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: [0.0, 0.66, 1.0])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: 10, y: 19), end: CGPoint(x: 10, y: 1), options: [])
        let glow = CGGradient(colorsSpace: cs,
                              colors: [color(0xFFFFFF, 0.16), color(0xFFFFFF, 0)] as CFArray,
                              locations: [0, 1])!
        ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 7, y: 18), startRadius: 0,
                               endCenter: CGPoint(x: 7, y: 18), endRadius: 14, options: [])
        ctx.restoreGState()

        glyph()
        return img
    }

    /// 白色 Wi‑Fi 波纹：优先用系统符号（观感与系统一致），不可用时手绘近似
    private static func drawWiFiGlyph() {
        let base = NSImage.SymbolConfiguration(pointSize: 13, weight: .bold)
        let white = NSImage.SymbolConfiguration(paletteColors: [NSColor.white])
        if let sym = NSImage(systemSymbolName: "wifi", accessibilityDescription: nil)?
            .withSymbolConfiguration(base.applying(white)), sym.size.width > 0 {
            let targetW: CGFloat = 11.6
            let targetH = targetW * sym.size.height / sym.size.width
            let rect = CGRect(x: 10 - targetW / 2, y: 10.6 - targetH / 2,
                              width: targetW, height: targetH)
            sym.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        } else {
            NSColor.white.set()
            for (r, w) in [(CGFloat(6.3), CGFloat(1.7)), (CGFloat(4.0), CGFloat(1.7))] {
                let arc = NSBezierPath()
                arc.appendArc(withCenter: CGPoint(x: 10, y: 9.2), radius: r,
                              startAngle: 52, endAngle: 128, clockwise: false)
                arc.lineWidth = w
                arc.stroke()
            }
            let dot = NSBezierPath()
            dot.appendArc(withCenter: CGPoint(x: 10, y: 9.2), radius: 1.55,
                          startAngle: 55, endAngle: 125, clockwise: false)
            dot.lineWidth = 1.9
            dot.stroke()
        }
    }

    /// 白色 “< ••• >” 符号：左右尖括号 + 中间三个圆点
    private static func drawEthernetGlyph() {
        NSColor.white.setStroke()
        NSColor.white.setFill()
        let p = NSBezierPath()
        p.lineWidth = 1.05
        p.lineCapStyle = .round
        p.lineJoinStyle = .round
        p.move(to: NSPoint(x: 6.45, y: 13.65))
        p.line(to: NSPoint(x: 3.65, y: 10.0))
        p.line(to: NSPoint(x: 6.45, y: 6.35))
        p.move(to: NSPoint(x: 13.55, y: 13.65))
        p.line(to: NSPoint(x: 16.35, y: 10.0))
        p.line(to: NSPoint(x: 13.55, y: 6.35))
        p.stroke()
        for dx in [CGFloat(-2.75), 0.0, 2.75] {
            let r: CGFloat = 0.72
            NSBezierPath(ovalIn: NSRect(x: 10 + dx - r, y: 10 - r, width: r * 2, height: r * 2)).fill()
        }
    }

    /// 白色地球（经纬网）：优先用系统 network 符号（与 Tahoe「网络」图标同款），不可用时手绘近似
    private static func drawGlobeGlyph() {
        let base = NSImage.SymbolConfiguration(pointSize: 13, weight: .bold)
        let white = NSImage.SymbolConfiguration(paletteColors: [NSColor.white])
        if let sym = NSImage(systemSymbolName: "network", accessibilityDescription: nil)?
            .withSymbolConfiguration(base.applying(white)), sym.size.width > 0 {
            let targetW: CGFloat = 12.8
            let targetH = targetW * sym.size.height / sym.size.width
            let rect = CGRect(x: 10 - targetW / 2, y: 10 - targetH / 2,
                              width: targetW, height: targetH)
            sym.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        } else {
            // 手绘兜底：外圆 + 竖向经线椭圆 + 两条纬线弧 + 赤道
            NSColor.white.setStroke()
            let line: CGFloat = 1.15
            let outer = NSBezierPath(ovalIn: NSRect(x: 4.2, y: 4.2, width: 11.6, height: 11.6))
            outer.lineWidth = line
            outer.stroke()
            let meridian = NSBezierPath(ovalIn: NSRect(x: 7.25, y: 4.2, width: 5.5, height: 11.6))
            meridian.lineWidth = line
            meridian.stroke()
            for (cy, ry) in [(CGFloat(10), CGFloat(0.0)), (CGFloat(12.9), CGFloat(1.6)), (CGFloat(7.1), CGFloat(1.6))] {
                let p = NSBezierPath()
                if ry == 0 {
                    p.move(to: NSPoint(x: 4.3, y: cy))
                    p.line(to: NSPoint(x: 15.7, y: cy))
                } else {
                    p.appendArc(withCenter: CGPoint(x: 10, y: cy + (cy > 10 ? -2.4 : 2.4)), radius: 6.5,
                                startAngle: cy > 10 ? 200 : 20, endAngle: cy > 10 ? 340 : 160, clockwise: false)
                }
                p.lineWidth = line
                p.stroke()
            }
        }
    }

    final class Coordinator: NSObject {
        var parent: ServicePicker
        init(_ p: ServicePicker) { parent = p }

        @objc func changed(_ sender: NSPopUpButton) {
            let idx = sender.indexOfSelectedItem
            guard idx >= 0, idx < parent.services.count else { return }
            parent.selection = parent.services[idx].name
        }
    }
}

struct OctetField: NSViewRepresentable {
    @Binding var text: String
    let register: (NSTextView) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> OctetTextEditor {
        let tv = OctetTextEditor(frame: NSRect(x: 0, y: 0, width: 30, height: 20))
        tv.isEditable = true
        tv.isSelectable = true
        tv.drawsBackground = false
        tv.isRichText = false
        tv.font = NSFont.systemFont(ofSize: 13)
        tv.textColor = NSColor.controlAccentColor
        tv.alignment = .center
        tv.textContainerInset = NSSize(width: 0, height: 2)
        tv.textContainer?.lineFragmentPadding = 0
        tv.isVerticallyResizable = false
        tv.isHorizontallyResizable = false
        tv.textContainer?.widthTracksTextView = true
        // 蓝底白字：双击全选时呈现经典反白，观感更清爽
        tv.selectedTextAttributes = [
            .backgroundColor: NSColor.controlAccentColor,
            .foregroundColor: NSColor.white
        ]
        tv.string = text
        tv.delegate = context.coordinator
        register(tv)
        return tv
    }

    func updateNSView(_ tv: OctetTextEditor, context: Context) {
        let clean = String(text.filter { $0.isNumber }.prefix(3))
        if clean != text { text = clean }
        if tv.string != text { tv.string = text }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: OctetField
        init(_ p: OctetField) { parent = p }

        func textView(_ textView: NSTextView,
                      shouldChangeTextIn affectedCharRange: NSRange,
                      replacementString: String?) -> Bool {
            let base = textView.string as NSString
            let next = base.replacingCharacters(in: affectedCharRange,
                                                with: replacementString ?? "")
            let clean = String(next.filter { $0.isNumber }.prefix(3))
            parent.text = clean
            textView.string = clean
            textView.setSelectedRange(NSRange(location: clean.count, length: 0))
            return false
        }
    }
}

struct ContentView: View {
    @State private var saved = Saved.load()
    @State private var services: [NetService] = []
    @State private var service = ""
    @State private var current = CurrentConfig()
    @State private var message = ""
    @State private var messageDismissItem: DispatchWorkItem? = nil
    @State private var busy = false
    @State private var refreshTimer: Timer? = nil
    @FocusState private var editField: EditField?
    @State private var keyObserver: NSObjectProtocol?
    @State private var octetState = OctetFocusState()
    @State private var sudoRuleInstalled = false

    private enum EditField: Hashable { case prefix, octet, gateway, dns, mask }

    /// 手动模式下，当前网卡 4 项配置与旁路由卡片逐项比对；非手动模式返回 nil
    private func sideMatchDetails(_ config: CurrentConfig) -> (ip: Bool, mask: Bool, gateway: Bool, dns: Bool)? {
        guard config.mode == "手动" else { return nil }
        return (config.ip == "\(saved.sideNetPrefix).\(saved.sideOctet)",
                config.mask == saved.sideMask,
                config.gateway == saved.sideGateway,
                config.dns == saved.sideDNS)
    }

    /// 当前网卡的 4 项配置是否与旁路由自定义配置完全一致
    private func matchesSideConfig(_ config: CurrentConfig) -> Bool {
        guard let m = sideMatchDetails(config) else { return false }
        return m.ip && m.mask && m.gateway && m.dns
    }

    private var currentMatchesSide: Bool { matchesSideConfig(current) }

    /// 「使用中」以当前网卡实测配置为准：
    /// DHCP → 主路由；手动且与旁路由卡片四项完全一致 → 旁路由；手动但不一致 → 两卡都不算使用中
    private var shownActive: Int {
        if current.mode == "使用 DHCP" { return 1 }
        if current.mode == "手动" { return currentMatchesSide ? 0 : -1 }
        return saved.active
    }

    /// 信息项颜色：DHCP 时 4 项均绿；手动时逐项比对，一致为绿、不一致为红（红色专用于“不一致”，避免与 DHCP 的橙色混淆）；其余保持默认色
    private func infoColor(matched: Bool?, mode: String) -> Color {
        if mode == "使用 DHCP" { return .green }
        if let matched { return matched ? .green : .red }
        return .primary
    }

    /// 两种模式用不同颜色区分：DHCP 橙、手动 蓝
    private var modeColor: Color {
        if current.mode == "使用 DHCP" { return .orange }
        if current.mode == "手动" { return .accentColor }
        return .primary
    }

    var body: some View {
        // 主体三块仍占 418pt 高（窗口 450 = 418 + 32 标题栏 → 固定 600×450，4:3）；
        // 页脚（操作提示，高 18pt）用 offset 画在窗口底部原本空着的 32pt 留白带（y 418..450）里，
        // 垂直居中：y = 418 + (32 - 18) / 2 = 425 → 425..443，上下各留 7pt，不贴底。
        // 页脚不参与主体布局，因此提示出现/消失只做原位淡入淡出，窗口尺寸全程不变，界面不会“跳一下”。
        ZStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 10) {
                header
                interfaceCard
                modeCards
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 1)
            // 顶部内边距 27：抵消「当前网卡」标题行（15pt 文字 + 20pt Tahoe 网络图标）比原 Label 多出的约 1.5pt，
            // 使主体仍收在 418pt 内、底部 32pt 留白带与页脚提示位置不变
            .padding(.top, 27)
            .frame(width: 600, height: 418, alignment: .top)
            footer
                .padding(.horizontal, 20)
                .frame(width: 600, alignment: .leading)
                .offset(y: FOOTER_TOP_OFFSET)
        }
        .frame(width: 600, height: 418, alignment: .top)
        .ignoresSafeArea(.container, edges: .top)
        .onAppear {
            // 先按保存的主题设置外观（不依赖 SwiftUI 的 preferredColorScheme，原因见 applyAppTheme）
            applyAppTheme(saved.theme)
            // 内容延伸到标题栏，标题用左缩进避开红绿灯
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                for window in NSApp.windows where window.styleMask.contains(.titled) {
                    window.titlebarAppearsTransparent = true
                    window.styleMask.insert(.fullSizeContentView)
                    window.isMovableByWindowBackground = true
                }
                // 标题栏样式生效后再校准窗口：macOS 26 默认窗口是 900×450，不校准会导致上下留白失衡；
                // 放在样式设置之后，测到的标题栏高度才稳定（32pt），窗口才能精确落在 600×450（4:3）。
                // 再补一次延迟校准，避免启动早期窗口尚未就绪时被 SwiftUI 还原成内容固有高度
                fitWindowToContent(animated: false)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    fitWindowToContent(animated: false)
                }
                // 初始把焦点定位到 IP 末位，光标在末尾（白底蓝字，不反白）
                focusOctet()
            }
            // 窗口每次激活时重新定位焦点到末位
            keyObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
            ) { _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    focusOctet()
                }
            }
            refresh()
            checkNopasswd()
            refreshTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
                DispatchQueue.main.async { refreshInfo() }
            }
        }
        .onDisappear {
            refreshTimer?.invalidate()
            refreshTimer = nil
            messageDismissItem?.cancel()
            messageDismissItem = nil
            if let keyObserver { NotificationCenter.default.removeObserver(keyObserver) }
        }
        .onChange(of: saved) { _ in saved.save() }
        .onChange(of: saved.theme) { newTheme in
            applyAppTheme(newTheme)
        }
        .onChange(of: service) { newValue in
            saved.preferredService = newValue
            refreshInfo()
        }
    }

    private var header: some View {
        ZStack {
            HStack(spacing: 8) {
                // 与 Dock / App 图标一致（AppIcon.icns）
                Image(nsImage: NSImage(named: NSImage.applicationIconName) ?? NSImage())
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("NetSwitch")
                        .font(.system(size: 19, weight: .semibold))
                    Text("主旁路由调试 · 一键切换")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
            HStack {
                Spacer()
                themePicker
                    // 主题控件的左边缘对齐下一行「免密」钥匙图标左边缘，
                    // 右边缘对齐下一行刷新按钮（arrow.clockwise）图标右边缘
                    .padding(.trailing, THEME_PICKER_TRAILING_PAD)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 主题切换：跟随系统 / 白天 / 黑夜（三枚图标按钮，选中项蓝色高亮）
    private var themePicker: some View {
        HStack(spacing: 2) {
            themeButton("system", icon: "circle.lefthalf.filled", label: "跟随系统")
            themeButton("light", icon: "sun.max", label: "白天")
            themeButton("dark", icon: "moon", label: "黑夜")
        }
        .padding(2)
        // 三枚按钮 + 间距 + 内边距共 95pt；再补 0.5pt 让描边右沿正好落在 579pt（刷新图标右沿），
        // 按钮组仍靠左排布保持整数坐标，图标渲染不糊
        .frame(width: THEME_PICKER_WIDTH, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color(NSColor.separatorColor).opacity(0.7), lineWidth: 1)
        )
    }

    private func themeButton(_ value: String, icon: String, label: String) -> some View {
        let selected = saved.theme == value
        return Button {
            saved.theme = value
        } label: {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(selected ? .white : .secondary)
                .frame(width: THEME_BUTTON_WIDTH, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(selected ? Color.accentColor : Color.clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("外观：\(label)")
        .accessibilityLabel(label)
    }

    private var interfaceCard: some View {
        GroupBox(label:
            HStack {
                // 图标换成 Tahoe「网络」风格蓝底白地球；文字与下方「主路由 / 旁路由」卡片标题同字号同字重（15pt semibold）
                HStack(spacing: 5) {
                    Image(nsImage: ServicePicker.networkTileIcon())
                        .interpolation(.high)
                    Text("当前网卡")
                        .font(.system(size: 15, weight: .semibold))
                }
                Spacer()
                Toggle(isOn: Binding(
                    get: { saved.nopasswdEnabled },
                    set: { newValue in setNopasswd(newValue) }
                )) {
                    HStack(spacing: 3) {
                        Image(systemName: "key")
                        Text("免密").font(.system(size: 11))
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .disabled(busy)
                .help(saved.nopasswdEnabled
                      ? "已启用免密切换，关闭后切换将需要密码"
                      : "开启免密切换（首次需输入一次管理员密码）")
                Button { refresh() } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(busy)
                .help("重新扫描网卡并立即读取当前配置（配置本身每 5 秒自动刷新一次）")
            }
        ) {
            VStack(alignment: .leading, spacing: 8) {
                if services.isEmpty {
                    Text("未检测到网卡，请点击刷新")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                } else {
                    // 原生长条下拉（NSPopUpButton）：macOS 26 的 SwiftUI Picker 会缩成小胶囊，这里恢复通栏样式
                    ServicePicker(services: services, selection: $service)
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                }
                Divider()
                let m = sideMatchDetails(current)
                let mode = current.mode
                let sideIP = "\(saved.sideNetPrefix).\(saved.sideOctet)"
                HStack(alignment: .top, spacing: 10) {
                    infoItem("模式", mode, valueColor: modeColor)
                    infoItem("IP 地址", current.ip,
                             valueColor: infoColor(matched: m?.ip, mode: mode),
                             help: mismatchHelp(m?.ip, mode: mode, actual: current.ip, expected: sideIP))
                    infoItem("子网掩码", current.mask,
                             valueColor: infoColor(matched: m?.mask, mode: mode),
                             help: mismatchHelp(m?.mask, mode: mode, actual: current.mask, expected: saved.sideMask))
                    infoItem("路由器", current.gateway,
                             valueColor: infoColor(matched: m?.gateway, mode: mode),
                             help: mismatchHelp(m?.gateway, mode: mode, actual: current.gateway, expected: saved.sideGateway))
                    infoItem("DNS 服务器", current.dns,
                             valueColor: infoColor(matched: m?.dns, mode: mode),
                             help: mismatchHelp(m?.dns, mode: mode, actual: current.dns, expected: saved.sideDNS))
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var modeCards: some View {
        HStack(alignment: .top, spacing: 12) {
            modeCard(mode: 1,
                     title: "主路由",
                     subtitle: "使用 DHCP 自动获取 IP、网关与 DNS 地址")
            modeCard(mode: 0,
                     title: "旁路由",
                     subtitle: "手动设置 IP、网关与 DNS 地址")
        }
        .frame(maxWidth: .infinity)
    }

    private func modeCard(mode: Int, title: String, subtitle: String) -> some View {
        let octetBinding = Binding<String>(
            get: { saved.sideOctet },
            set: { value in
                let digits = value.filter { $0.isNumber }
                saved.sideOctet = String(digits.prefix(3))
            }
        )
        // 改 IP 前三位 → 网关前三位同步一致、末位固定为 2
        let prefixBinding = Binding<String>(
            get: { saved.sideNetPrefix },
            set: { value in
                let allowed = value.filter { $0.isNumber || $0 == "." }
                let p = String(allowed.prefix(15))
                saved.sideNetPrefix = p
                if isValidNetPrefix(p) { saved.sideGateway = p + ".2" }
            }
        )
        let gatewayBinding = Binding<String>(
            get: { saved.sideGateway },
            set: { value in
                let allowed = value.filter { $0.isNumber || $0 == "." }
                let g = String(allowed.prefix(15))
                saved.sideGateway = g
                // 网关填完整后，IP 前三位自动跟随网关前三段（末位仍由用户填入）
                if isValidIPv4(g) { saved.sideNetPrefix = ipPrefix(from: g) }
            }
        )
        let dnsBinding = Binding<String>(
            get: { saved.sideDNS },
            set: { value in
                let allowed = value.filter { $0.isNumber || $0 == "." }
                saved.sideDNS = String(allowed.prefix(15))
            }
        )
        let maskBinding = Binding<String>(
            get: { saved.sideMask },
            set: { value in
                let allowed = value.filter { $0.isNumber || $0 == "." }
                saved.sideMask = String(allowed.prefix(15))
            }
        )

        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                if shownActive == mode {
                    // 「使用中」与信息区「模式」值同色：主路由（使用 DHCP）橙、旁路由（手动）蓝，
                    // 让「模式」里的取值和卡片上的「使用中」一眼对上号；绿/红仍专用于配置是否一致
                    let activeColor: Color = mode == 1 ? .orange : .accentColor
                    Text("使用中")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(activeColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(activeColor.opacity(0.14))
                        .cornerRadius(4)
                }
            }
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            if mode == 0 {
                // 演员表式对齐：标签右对齐成一列，值左对齐成一列，整组居中
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("IP 地址：")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .frame(width: 84, alignment: .trailing)
                        HStack(spacing: 2) {
                            TextField("192.168.2", text: prefixBinding)
                                .textFieldStyle(.plain)
                                .focused($editField, equals: .prefix)
                                .font(.system(size: 13))
                                .frame(width: 78, height: 20)
                                .overlay(
                                    Rectangle()
                                        .frame(height: 1)
                                        .foregroundColor(Color(NSColor.separatorColor)),
                                    alignment: .bottom
                                )
                            Text(".")
                                .font(.system(size: 13))
                            OctetField(text: octetBinding) { editor in
                                octetState.editor = editor
                            }
                            .frame(width: 30, height: 20)
                            .overlay(
                                Rectangle()
                                    .frame(height: 1)
                                    .foregroundColor(Color(NSColor.separatorColor)),
                                alignment: .bottom
                            )
                            VStack(spacing: 0) {
                                Button { stepOctet(1) } label: {
                                    Image(systemName: "chevron.up")
                                        .font(.system(size: 9, weight: .semibold))
                                }
                                .buttonStyle(.plain)
                                .frame(width: 16, height: 11)
                                Button { stepOctet(-1) } label: {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 9, weight: .semibold))
                                }
                                .buttonStyle(.plain)
                                .frame(width: 16, height: 11)
                            }
                        }
                    }
                    HStack(spacing: 8) {
                        Text("子网掩码：")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .frame(width: 84, alignment: .trailing)
                        TextField("255.255.255.0", text: maskBinding)
                            .textFieldStyle(.plain)
                            .focused($editField, equals: .mask)
                            .font(.system(size: 13))
                            .frame(width: 112)
                            .overlay(
                                Rectangle()
                                    .frame(height: 1)
                                    .foregroundColor(Color(NSColor.separatorColor)),
                                alignment: .bottom
                            )
                    }
                    HStack(spacing: 8) {
                        Text("路由器：")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .frame(width: 84, alignment: .trailing)
                        TextField("192.168.2.2", text: gatewayBinding)
                            .textFieldStyle(.plain)
                            .focused($editField, equals: .gateway)
                            .font(.system(size: 13))
                            .frame(width: 112)
                            .overlay(
                                Rectangle()
                                    .frame(height: 1)
                                    .foregroundColor(Color(NSColor.separatorColor)),
                                alignment: .bottom
                            )
                    }
                    HStack(spacing: 8) {
                        Text("DNS 服务器：")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .frame(width: 84, alignment: .trailing)
                        TextField("192.168.2.2", text: dnsBinding)
                            .textFieldStyle(.plain)
                            .focused($editField, equals: .dns)
                            .font(.system(size: 13))
                            .frame(width: 112)
                            .overlay(
                                Rectangle()
                                    .frame(height: 1)
                                    .foregroundColor(Color(NSColor.separatorColor)),
                                alignment: .bottom
                            )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }

            Spacer(minLength: 0)

            Button { apply(mode) } label: {
                HStack {
                    Spacer()
                    Text(busy ? "处理中…" : "切换")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(busy || service.isEmpty)
        }
        .padding(12)
        .frame(width: 270, height: 214, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 10)
            .fill(Color(NSColor.controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(Color(NSColor.separatorColor), lineWidth: 1))
    }

    /// 手动模式下与旁路由卡片不一致时的悬停提示
    private func mismatchHelp(_ matched: Bool?, mode: String, actual: String, expected: String) -> String {
        guard mode == "手动", matched == false else { return "" }
        return "与旁路由卡片不一致：当前 \(actual)，卡片设定 \(expected)"
    }

    @ViewBuilder
    private func infoItem(_ title: String, _ value: String,
                          valueColor: Color = .primary,
                          help: String = "") -> some View {
        let item = VStack(alignment: .leading, spacing: 2) {
            Text(title + "：")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
            Text(value.isEmpty ? "-" : value)
                .font(.system(size: 12))
                .foregroundColor(valueColor)
                .lineLimit(1)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if help.isEmpty {
            item
        } else {
            item.help(help)
        }
    }

    /// 设置底部操作提示，并安排自动收起：
    /// - 任意非空提示（成功 / 普通 / 失败）：显示 `MESSAGE_AUTO_DISMISS_SECONDS` 秒后在页脚淡出（窗口尺寸不变）；
    /// - 空字符串：立即清空并取消待执行的收起任务。
    /// 新提示会取消上一条提示的收起任务，避免旧定时器把新提示提前清掉。
    private func showMessage(_ text: String) {
        messageDismissItem?.cancel()
        messageDismissItem = nil
        message = text
        guard !text.isEmpty else { return }
        let item = DispatchWorkItem {
            if message == text { message = "" }
        }
        messageDismissItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + MESSAGE_AUTO_DISMISS_SECONDS, execute: item)
    }

    /// 底部操作提示区（高 18pt，浮在窗口最下方原本的 32pt 留白带里）：出现/消失只做原位淡入淡出，不改变窗口高度，界面不会跳动
    private var footer: some View {
        HStack(alignment: .center, spacing: 10) {
            messageView
            Spacer(minLength: 0)
        }
        .frame(height: 18)
        .animation(.easeInOut(duration: 0.25), value: message)
    }

    /// 底部操作提示：单行显示（过长截断，悬停看全文），所有提示 5 秒后淡出
    @ViewBuilder
    private var messageView: some View {
        if !message.isEmpty {
            let isSuccess = message.hasPrefix("成功")
            let isFailure = message.hasPrefix("失败")
            HStack(spacing: 5) {
                Image(systemName: isSuccess
                    ? "checkmark.circle.fill"
                    : (isFailure ? "exclamationmark.triangle.fill" : "info.circle.fill"))
                    .font(.system(size: 12))
                Text(message)
                    .font(.system(size: 11.5))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .textSelection(.enabled)
            }
            .foregroundColor(isSuccess ? .green : (isFailure ? .orange : .accentColor))
            .help(message)
            .transition(.opacity)
        }
    }

    // MARK: 动作

    private func refresh() {
        let found = detectServices()
        services = found
        let preferred = saved.preferredService
        // 启动时优先选中与旁路由自定义配置完全一致的网卡（如刚手动改过 IP 的 Wi-Fi）
        if service.isEmpty,
           let matched = found.first(where: { matchesSideConfig(currentConfig($0.name)) }) {
            service = matched.name
        } else if let match = found.first(where: { $0.name == preferred }) {
            service = match.name
        } else if service.isEmpty || !found.contains(where: { $0.name == service }) {
            service = found.first?.name ?? ""
        }
        refreshInfo()
    }

    private func refreshInfo() {
        current = service.isEmpty ? CurrentConfig() : currentConfig(service)
    }

    /// 焦点定位到 IP 末位：全选（输入即替换），选中态由 OctetTextEditor 绘制为白底蓝字
    private func focusOctet() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            guard let editor = octetState.editor else { return }
            NSApp.keyWindow?.makeFirstResponder(editor)
            editor.setSelectedRange(NSRange(location: 0, length: (editor.string as NSString).length))
        }
    }

    /// 点击上下箭头按 1 步进末位，限制在 1-254
    private func stepOctet(_ delta: Int) {
        let current = Int(saved.sideOctet) ?? 48
        saved.sideOctet = String(max(1, min(254, current + delta)))
    }

    /// 探测 sudoers 规则当前是否可用（仅作内部记录，不覆盖用户保存的开关状态）
    private func checkNopasswd() {
        DispatchQueue.global(qos: .utility).async {
            let ok = canSudoNetworksetup()
            DispatchQueue.main.async {
                sudoRuleInstalled = ok
            }
        }
    }

    /// 非交互探测 sudo 规则是否可用
    private func canSudoNetworksetup() -> Bool {
        let task = Process()
        task.launchPath = "/usr/bin/sudo"
        task.arguments = ["-n", "/usr/sbin/networksetup", "-listnetworkserviceorder"]
        let out = Pipe()
        task.standardOutput = out
        task.standardError = out
        do {
            try task.run()
            task.waitUntilExit()
            return task.terminationStatus == 0
        } catch { return false }
    }

    /// 免密开关：开=写入 sudoers 规则；关=真正删除规则。
    /// 开关状态以保存的偏好为准（退出前是开，重新打开仍是开），探测只作内部参考。
    private func setNopasswd(_ enable: Bool) {
        if enable == saved.nopasswdEnabled { return }

        busy = true
        showMessage("")
        DispatchQueue.global(qos: .userInitiated).async {
            let dest = "/etc/sudoers.d/netswitch"
            var script: String
            var tmp: String? = nil
            if enable {
                let user = NSUserName()
                let t = NSTemporaryDirectory() + "netswitch-sudoers-\(UUID().uuidString)"
                tmp = t
                let rule = "\(user) ALL=(root) NOPASSWD: /usr/sbin/networksetup, /bin/rm -f /etc/sudoers.d/netswitch\n"
                try? rule.write(toFile: t, atomically: true, encoding: .utf8)
                script = "install -m 0440 -o root -g wheel "
                    + shellQuote(t) + " " + shellQuote(dest)
                    + " && /usr/sbin/visudo -cf " + shellQuote(dest)
            } else {
                // 单独把删除包成最短脚本，减少 broker 策略检查算子；失败时逐项回退重试
                script = "/bin/rm -f " + shellQuote(dest)
            }

            // 主授权方式：独立 osascript 进程执行 do shell script with administrator privileges
            func runElevated(_ body: String) -> (ok: Bool, detail: String) {
                let src = "do shell script " + appleQuote("/bin/sh -c " + shellQuote(body))
                    + " with administrator privileges"
                let task = Process()
                task.launchPath = "/usr/bin/osascript"
                task.arguments = ["-e", src]
                let ep = Pipe()
                task.standardError = ep
                do {
                    try task.run()
                    task.waitUntilExit()
                    let text = String(data: ep.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    return (task.terminationStatus == 0,
                            text.trimmingCharacters(in: .whitespacesAndNewlines))
                } catch {
                    return (false, error.localizedDescription)
                }
            }

            var succeeded = false
            var detail = ""
            if enable {
                // 授权命令自带 install + visudo -cf 校验，命令成功即规则已写入；
                // 不再用 sudo -n 探测结果决定成败，避免探测抖动把开关误判回关闭
                let r = runElevated(script)
                succeeded = r.ok
                detail = r.detail
            } else {
                // 1) 规则允许 sudo rm 时静默删除（无授权、无密码）
                let r = runSudoTool("/bin/rm", ["-f", dest])
                if r.ok {
                    succeeded = true
                } else if !canSudoNetworksetup() {
                    // 规则本就不在（探测确认已不免密），视为已关闭，无需弹密码
                    succeeded = true
                } else {
                    // 2) 回退到一次管理员授权删除；broker 抖动时重试一次
                    var rr = runElevated(script)
                    if !rr.ok && rr.detail.localizedCaseInsensitiveContains("Brokered") {
                        rr = runElevated(script)
                    }
                    succeeded = rr.ok
                    detail = rr.detail
                }
            }
            if let tmp { try? FileManager.default.removeItem(atPath: tmp) }
            let installed = canSudoNetworksetup()

            DispatchQueue.main.async {
                busy = false
                sudoRuleInstalled = installed
                if succeeded {
                    saved.nopasswdEnabled = enable
                    showMessage(enable
                        ? "成功：已开启免密，以后切换网络不用再输密码"
                        : "成功：已关闭免密，以后切换网络需要输入密码")
                } else {
                    // 失败时保持点击前的开关状态，不因探测结果改写用户偏好
                    showMessage("失败：" + friendlyFailure(detail, fallback: "免密设置没有生效，请再试一次"))
                }
            }
        }
    }

    private func apply(_ mode: Int) {
        guard !service.isEmpty else { return }

        // 先读取最新配置：若当前已处于目标状态，直接跳过切换。
        // 这样不会出现“弹了授权框→用户点取消→却报失败”的误报（配置本就没变）。
        refreshInfo()
        let alreadyAtTarget: Bool
        if mode == 0 {
            // 旁路由：IP、掩码、路由器、DNS 四项与自定义配置完全一致才算已生效
            alreadyAtTarget = matchesSideConfig(current)
        } else {
            // 主路由：当前已是 DHCP 获取地址即为目标状态
            alreadyAtTarget = current.mode == "使用 DHCP"
        }
        if alreadyAtTarget {
            showMessage(mode == 0
                ? "当前已是旁路由（\(saved.sideNetPrefix).\(saved.sideOctet)），无需切换"
                : "当前已是主路由（自动获取 IP），无需切换")
            return
        }

        guard let command = buildCommand(mode: mode, octet: saved.sideOctet,
                                         prefix: saved.sideNetPrefix,
                                         gateway: saved.sideGateway, dns: saved.sideDNS,
                                         mask: saved.sideMask, service: service) else {
            showMessage("失败：填写的 IP 地址、子网掩码、路由器或 DNS 有误，请检查后再试")
            return
        }

        busy = true
        showMessage("")

        DispatchQueue.global(qos: .userInitiated).async {
            var succeeded = false
            var detail = ""

            // 免密开关开启且规则可用时，用非交互 sudo（静默不弹密码）
            if saved.nopasswdEnabled,
               let steps = buildSteps(mode: mode, octet: saved.sideOctet,
                                      prefix: saved.sideNetPrefix,
                                      gateway: saved.sideGateway, dns: saved.sideDNS,
                                      mask: saved.sideMask, service: service) {
                var allOK = true
                for step in steps {
                    let r = runSudo(step)
                    if !r.ok { allOK = false; detail = r.detail; break }
                }
                succeeded = allOK
            }

            // 免密不可用时回退到系统授权（弹一次密码）
            if !succeeded {
                let scriptPath = NSTemporaryDirectory() + "netswitch-\(UUID().uuidString).sh"
                let script = "#!/bin/sh\nset -e\n" + command + "\n"
                try? script.write(toFile: scriptPath, atomically: true, encoding: .utf8)
                let inner = "/bin/sh " + shellQuote(scriptPath)
                let source = "do shell script " + appleQuote(inner)
                    + " with administrator privileges"

                let task = Process()
                task.launchPath = "/usr/bin/osascript"
                task.arguments = ["-e", source]
                let errPipe = Pipe()
                task.standardError = errPipe
                do {
                    try task.run()
                    task.waitUntilExit()
                    succeeded = task.terminationStatus == 0
                    let text = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(),
                                      encoding: .utf8) ?? ""
                    detail = text.trimmingCharacters(in: .whitespacesAndNewlines)
                } catch {
                    detail = error.localizedDescription
                }
                try? FileManager.default.removeItem(atPath: scriptPath)
            }

            DispatchQueue.main.async {
                busy = false
                if succeeded {
                    saved.active = mode
                    refreshInfo()
                    let target = mode == 0
                        ? "旁路由（\(saved.sideNetPrefix).\(saved.sideOctet)）"
                        : "主路由（自动获取 IP）"
                    showMessage("成功：\(service) 已切换到\(target)")
                    checkNopasswd()
                } else {
                    showMessage("失败：" + friendlyFailure(detail, fallback: "切换没有完成，请再试一次"))
                }
            }
        }
    }
}

/// macOS 13+ 的初始窗口校准：
/// macOS 26 上 WindowGroup 不再按内容固定 frame 定初始窗口，而是给默认的 900×450，
/// 600 宽内容被居中 → 上下各多留 ~37.5pt，再叠加内容自身的 padding，看起来上重下轻。
/// 这里按固定的“内容高 418 + 标题栏高度”显式校准窗口（600×450，4:3）并禁止缩放；macOS 12 不走这里，保持原样。
/// 提示消息改为页脚原位淡入淡出后，窗口高度不再随消息出现/消失变化，因此这里也不再需要 animated 伸缩。
extension ContentView {
    func fitWindowToContent(animated: Bool) {
        guard #available(macOS 13.0, *) else { return }
        guard let window = NSApp.windows.first(where: { $0.styleMask.contains(.titled) }) else { return }
        window.styleMask.remove(.resizable)
        let layoutHeight: CGFloat = 418
        let chrome = max(0, window.frame.height - window.contentLayoutRect.height)
        let newHeight = layoutHeight + (chrome > 0 ? chrome : 32)
        var frame = window.frame
        let top = frame.maxY
        frame.size = NSSize(width: 600, height: newHeight)
        frame.origin.y = top - newHeight   // 顶部位置不动，只伸缩高度
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                window.animator().setFrame(frame, display: true)
            }
        } else {
            window.setFrame(frame, display: true)
        }
    }
}

/// 把外观主题应用到整个 App：system 跟随系统 / light 白天 / dark 黑夜
/// 说明：不用 SwiftUI 的 .preferredColorScheme —— macOS 26 上从「黑夜」切回「跟随系统」时，
/// 窗口背景会变浅，但分组框、卡片底色与文字仍停留在深色解析结果（白字消失、深色卡片配白底）。
/// 直接设置 NSApp.appearance 并让窗口跟随，AppKit 会统一通知所有窗口/视图重绘，菜单、下拉、
/// 输入框等原生控件也同步换色。
func applyAppTheme(_ theme: String) {
    let appearance: NSAppearance?
    switch theme {
    case "light": appearance = NSAppearance(named: .aqua)
    case "dark": appearance = NSAppearance(named: .darkAqua)
    default: appearance = nil   // 跟随系统
    }
    let app = NSApplication.shared
    if app.appearance?.name != appearance?.name {
        app.appearance = appearance
    }
    for window in app.windows where window.styleMask.contains(.titled) {
        if window.appearance?.name != appearance?.name {
            window.appearance = appearance
        }
    }
}

/// 底部操作提示自动收起的延时（秒）：成功 / 普通 / 失败提示统一到点淡出
let MESSAGE_AUTO_DISMISS_SECONDS: Double = 5

/// 把系统 / 命令行返回的原始错误（osascript、sudo、networksetup 等）翻译成通俗提示，
/// 避免把 “0:156: execution error: 用户已取消。 (-128)” 这类技术细节直接显示给用户；
/// 认不出的原始错误不原样展示，改用调用方给的保底文案。
func friendlyFailure(_ raw: String, fallback: String) -> String {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return fallback }
    let lower = text.lowercased()
    // 管理员授权弹窗被取消 / 被系统关闭（AppleScript 错误 -128、-60005 等）
    if lower.contains("-128") || lower.contains("-60005")
        || text.contains("用户已取消") || lower.contains("user canceled")
        || lower.contains("user cancelled") || lower.contains("cancelled by user") {
        return "已取消管理员授权，未做任何更改"
    }
    // 授权服务短暂无响应（Brokered 之类）
    if lower.contains("broker") || lower.contains("timed out")
        || lower.contains("connection is invalid") {
        return "系统授权服务没有响应，请再试一次"
    }
    // 免密规则失效或密码不对
    if lower.contains("a password is required") || lower.contains("no tty present")
        || lower.contains("incorrect password") || lower.contains("sorry, try again") {
        return "免密授权已失效，请重新开启免密，或再试一次并输入管理员密码"
    }
    // 权限不足
    if lower.contains("not in sudoers") || lower.contains("permission denied")
        || lower.contains("operation not permitted") || lower.contains("must be root")
        || lower.contains("not authorized") {
        return "没有修改网络设置的权限，请再试一次并允许管理员授权"
    }
    // 系统拒绝新的网络参数
    if lower.contains("is not a valid") || lower.contains("invalid")
        || lower.contains("nothing changed") || lower.contains("netsetup") {
        return "系统没有接受新的网络参数，请检查 IP、子网掩码、路由器和 DNS 后再试"
    }
    return fallback
}

/// 页脚（高 18pt）在窗口底部 32pt 留白带（主体 418pt 以下，y 418..450）中的垂直位置：
/// 居中放置 → 418 + (32 - 18) / 2 = 425pt（占 425..443pt，上下各留 7pt）
let FOOTER_TOP_OFFSET: CGFloat = 425

/// 主题切换控件几何（以 600pt 宽窗口、内容区 x=20..580 为基准）：
/// 内部按钮组宽 = 3×29（按钮）+ 2×2（间距）+ 2×2（内边距）= 95pt；
/// 控件框取 95.5pt，靠在 header 右侧（右侧留白 2 - 0.5 = 1.5pt）→ 控件框 x=483..578.5pt，
/// 1pt 描边外沿 482.5..579pt：左边缘与下一行「免密」钥匙图标左沿（482.5pt）对齐，
/// 右边缘与下一行刷新按钮（arrow.clockwise）图标右沿（579pt）对齐，上下两行左右齐平。
/// 实测（2x 截图）：主题控件描边 x=965..1157px，钥匙图标最左像素 965px，刷新图标最右像素 1157px。
let THEME_BUTTON_WIDTH: CGFloat = 29
let THEME_PICKER_WIDTH: CGFloat = 95.5
let THEME_PICKER_TRAILING_PAD: CGFloat = 1.5

@main
struct NetSwitchApp: App {
    init() {
        // 启动时先按保存的主题设定外观，避免首帧闪烁
        applyAppTheme(Saved.load().theme)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            // 菜单「NetSwitch → 关于 NetSwitch」：用系统标准关于面板（图标 / 名称 / Version x (build) / 作者邮箱 / 版权）
            CommandGroup(replacing: .appInfo) {
                Button("关于 NetSwitch") { showAboutPanel() }
            }
        }
    }
}

/// 弹出系统标准「关于」面板：
/// 版式同常见 macOS 开源 App——App 图标、名称（粗体）、`Version 1.0 (1)`、`email: jjqper@gmail.com`、底部版权；
/// 其中版本号取 Info.plist 的 CFBundleShortVersionString，括号内 build 取 CFBundleVersion，
/// 底部版权行由 Info.plist 的 NSHumanReadableCopyright 自动带出。
func showAboutPanel() {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    let credits = NSAttributedString(
        string: "email: jjqper@gmail.com",
        attributes: [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.secondaryLabelColor
        ]
    )
    let icon = (NSImage(named: NSImage.applicationIconName) ?? NSApp.applicationIconImage) ?? NSImage()
    NSApp.orderFrontStandardAboutPanel(options: [
        .applicationName: "NetSwitch",
        .applicationVersion: version,
        .version: build,
        .credits: credits,
        .applicationIcon: icon
    ])
    NSApp.activate(ignoringOtherApps: true)
}
