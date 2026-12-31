import Foundation
import HerdrKit
import Testing

private func channels(_ hex: String) -> [Double] {
    let bytes = Array(hex.dropFirst())
    return stride(from: 0, to: bytes.count, by: 2).map {
        Double(UInt8(String(bytes[$0...($0 + 1)]), radix: 16)!) / 255
    }
}

private func ratio(_ a: [Double], _ b: [Double]) -> Double {
    func luminance(_ rgb: [Double]) -> Double {
        zip(rgb, [0.2126, 0.7152, 0.0722]).reduce(0.0) { sum, pair in
            let (c, weight) = pair
            return sum + weight * (c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4))
        }
    }
    let x = luminance(a), y = luminance(b)
    return (max(x, y) + 0.05) / (min(x, y) + 0.05)
}

@Test(arguments: [true, false])
func normalTextContrast(dark: Bool) {
    let palette = HerdrTheme.tokens(dark: dark).mapValues(channels)
    let dim = palette["dim"]!, muted = palette["muted"]!, foreground = palette["foreground"]!
    #expect(ratio(dim, muted) >= 1.3)
    #expect(ratio(muted, foreground) >= 1.3)
    let base = palette["background"]!
    #expect(ratio(dim, base) < ratio(muted, base))
    #expect(ratio(muted, base) < ratio(foreground, base))

    func check(_ text: [String], on base: String, tint: String? = nil, opacity: Double? = nil) {
        var background = palette[base]!
        if let tint {
            let overlay = palette[tint]!
            let alpha = opacity ?? overlay[3]
            background = zip(background, overlay).map { (($0 * (1 - alpha) + $1 * alpha) * 255).rounded() / 255 }
        }
        for name in text {
            let contrast = ratio(palette[name]!, background)
            #expect(contrast >= 4.5, "\(name) on \(base) + \(tint ?? "none")")
        }
    }

    let body = ["foreground", "muted", "dim"]
    for base in ["canvas", "chrome", "background", "surface", "popover", "raised", "field", "field_button"] {
        check(body, on: base)
    }
    for base in ["canvas", "background", "popover"] {
        check(["accent", "blocked", "working", "connected"], on: base)
    }
    for tint in ["selected", "hover"] {
        check(body, on: "popover", tint: tint)
    }
    check(["done"], on: "popover")
    check(["blocked"], on: "popover", tint: "blocked", opacity: 0.15)
    for color in ["blocked", "connected"] {
        check([color], on: "canvas", tint: color, opacity: 0.12)
    }
    check(["foreground", "accent"], on: "canvas", tint: "accent", opacity: 0.16)
    check(["foreground"], on: "canvas", tint: "selected")
    for (tint, normal, selected) in [("working", 0.14, 0.28), ("blocked", 0.2, 0.35), ("done", 0.16, 0.3)] {
        check(["muted"], on: "canvas", tint: tint, opacity: normal)
        check(["foreground"], on: "canvas", tint: tint, opacity: selected)
    }
    check(["solid_foreground"], on: "solid")
    check(["accent_foreground"], on: "accent")
    check(["accent_foreground"], on: "blocked")
    check(["terminal_foreground"], on: "selection")
    check(["terminal_foreground"], on: "background")
}

@Test func terminalColors() {
    #expect(HerdrTheme.graphite["ansi0"] == "#45484f")
    #expect(HerdrTheme.paper["ansi2"] == "#1a7f37")
    #expect(HerdrTheme.paper["ansi8"] == "#7b7e87")
}
