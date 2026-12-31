public enum HerdrTheme {
    public static func tokens(dark: Bool) -> [String: String] { dark ? graphite : paper }

    private static let graphiteAnsi = ["#7e8188", "#dc8c95", "#a6bd91", "#d8be87", "#96b2d7", "#b5a2ce", "#8cbdc3", "#d2d4d9",
                                       "#818793", "#f0a5ad", "#bad5a2", "#ead2a1", "#b0cbef", "#cbb7e6", "#a4d5db", "#f0f0f2"]
    private static let paperAnsi = ["#25272c", "#c62a2a", "#137830", "#8f5d00", "#1f62d0", "#7a45c8", "#0f6f74", "#5f6068",
                                    "#73767f", "#d1242f", "#1f883d", "#9a6700", "#0969da", "#8250df", "#1b7c83", "#111214"]

    public static let graphite: [String: String] = {
        var t: [String: String] = [
            "background": "#17191d", "surface": "#17191d", "canvas": "#131518", "chrome": "#101114",
            "popover": "#25272b", "raised": "#2c2e31", "hover": "#ffffff0e", "selected": "#ffffff17",
            "border": "#ffffff18", "input": "#ffffff24", "foreground": "#eeeeef", "muted": "#a3a4a6",
            "dim": "#a3a4a7", "ring": "#aeaeb0", "terminal_foreground": "#d2d4d9", "cursor": "#d2d4d9",
            "selection": "#394454", "accent": "#96b2d7", "accent_foreground": "#17191d",
            "working": "#e5c07b", "blocked": "#fa7a69", "done": "#76a8ff", "idle": "#696a6d", "unknown": "#696a6d",
            "field": "#0a0a0a", "field_button": "#1d1d1d", "solid": "#eeeeef", "solid_foreground": "#111215",
        ]
        for (i, c) in graphiteAnsi.enumerated() { t["ansi\(i)"] = c }
        return t
    }()

    public static let paper: [String: String] = {
        var t: [String: String] = [
            "background": "#ffffff", "surface": "#ffffff", "canvas": "#fafaf9", "chrome": "#f1f1ee",
            "popover": "#ffffff", "raised": "#f6f6f6", "hover": "#0000000c", "selected": "#00000012",
            "border": "#00000017", "input": "#00000026", "foreground": "#1b1b1e", "muted": "#5e5e5f",
            "dim": "#6b6b6d", "ring": "#5f5f62", "terminal_foreground": "#25272c", "cursor": "#25272c",
            "selection": "#cfdcf5", "accent": "#1b5ecc", "accent_foreground": "#ffffff",
            "working": "#9a6700", "blocked": "#bf3122", "done": "#2f6fe4", "idle": "#a8a8aa", "unknown": "#a8a8aa",
            "field": "#ffffff", "field_button": "#f1f1ee", "solid": "#1b1b1e", "solid_foreground": "#ffffff",
        ]
        for (i, c) in paperAnsi.enumerated() { t["ansi\(i)"] = c }
        return t
    }()

    public static let badgeForeground = "#111215"
    public static let badgeColors: [String: String] = [
        "ansi6": "#22a99a", "ansi3": "#e3814f", "ansi4": "#5b8def",
        "ansi5": "#8b7cf6", "ansi2": "#3fae6a", "ansi1": "#d9649a",
    ]
    public static let badgeOrder = ["ansi6", "ansi3", "ansi4", "ansi5", "ansi2", "ansi1"]
}
