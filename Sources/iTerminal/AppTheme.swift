import AppKit

struct AppThemePalette {
    var chrome: NSColor
    var sidebar: NSColor
    var workspace: NSColor
    var divider: NSColor
    var navSelected: NSColor
    var rowSelected: NSColor
    var accent: NSColor
}

enum AppTheme: String, CaseIterable {
    case slate = "slate"
    case emerald = "emerald"
    case ocean = "ocean"
    case midnight = "midnight"
    case graphite = "graphite"
    case warm = "warm"
    case nord = "nord"
    case dracula = "dracula"
    case tokyoNight = "tokyoNight"
    case rose = "rose"
    case sakura = "sakura"
    case sandstone = "sandstone"

    private static let preferenceKey = "windowTheme"

    static var selected: Self {
        get { UserDefaults.standard.string(forKey: preferenceKey).flatMap(Self.init(rawValue:)) ?? .slate }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: preferenceKey) }
    }

    var title: String {
        switch self {
        case .slate: return L10n.text("Slate")
        case .emerald: return L10n.text("Emerald")
        case .ocean: return L10n.text("Ocean")
        case .midnight: return L10n.text("Midnight")
        case .graphite: return L10n.text("Graphite")
        case .warm: return L10n.text("Warm")
        case .nord: return L10n.text("Nord")
        case .dracula: return L10n.text("Dracula")
        case .tokyoNight: return L10n.text("Tokyo Night")
        case .rose: return L10n.text("Rose")
        case .sakura: return L10n.text("Sakura")
        case .sandstone: return L10n.text("Sandstone")
        }
    }

    func palette(dark: Bool) -> AppThemePalette {
        switch (self, dark) {
        case (.slate, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.105, green: 0.12, blue: 0.17, alpha: 1),
                sidebar: NSColor(srgbRed: 0.16, green: 0.18, blue: 0.24, alpha: 1),
                workspace: NSColor(srgbRed: 0.125, green: 0.145, blue: 0.20, alpha: 1),
                divider: NSColor(srgbRed: 0.20, green: 0.23, blue: 0.30, alpha: 1),
                navSelected: NSColor(srgbRed: 0.22, green: 0.255, blue: 0.32, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.175, green: 0.21, blue: 0.285, alpha: 1),
                accent: NSColor(srgbRed: 0.47, green: 0.85, blue: 0.71, alpha: 1)
            )
        case (.slate, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.89, green: 0.91, blue: 0.95, alpha: 1),
                sidebar: NSColor(srgbRed: 0.925, green: 0.94, blue: 0.97, alpha: 1),
                workspace: NSColor(srgbRed: 0.97, green: 0.975, blue: 0.99, alpha: 1),
                divider: NSColor(srgbRed: 0.81, green: 0.85, blue: 0.91, alpha: 1),
                navSelected: NSColor(srgbRed: 0.84, green: 0.88, blue: 0.94, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.86, green: 0.905, blue: 0.96, alpha: 1),
                accent: NSColor(srgbRed: 0.06, green: 0.44, blue: 0.32, alpha: 1)
            )
        case (.emerald, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.08, green: 0.125, blue: 0.11, alpha: 1),
                sidebar: NSColor(srgbRed: 0.11, green: 0.165, blue: 0.145, alpha: 1),
                workspace: NSColor(srgbRed: 0.095, green: 0.145, blue: 0.125, alpha: 1),
                divider: NSColor(srgbRed: 0.17, green: 0.24, blue: 0.21, alpha: 1),
                navSelected: NSColor(srgbRed: 0.16, green: 0.25, blue: 0.21, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.14, green: 0.215, blue: 0.185, alpha: 1),
                accent: NSColor(srgbRed: 0.38, green: 0.84, blue: 0.62, alpha: 1)
            )
        case (.emerald, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.88, green: 0.93, blue: 0.90, alpha: 1),
                sidebar: NSColor(srgbRed: 0.915, green: 0.955, blue: 0.93, alpha: 1),
                workspace: NSColor(srgbRed: 0.96, green: 0.985, blue: 0.97, alpha: 1),
                divider: NSColor(srgbRed: 0.79, green: 0.86, blue: 0.82, alpha: 1),
                navSelected: NSColor(srgbRed: 0.82, green: 0.90, blue: 0.85, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.845, green: 0.92, blue: 0.88, alpha: 1),
                accent: NSColor(srgbRed: 0.07, green: 0.46, blue: 0.31, alpha: 1)
            )
        case (.ocean, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.065, green: 0.11, blue: 0.175, alpha: 1),
                sidebar: NSColor(srgbRed: 0.09, green: 0.145, blue: 0.225, alpha: 1),
                workspace: NSColor(srgbRed: 0.075, green: 0.125, blue: 0.20, alpha: 1),
                divider: NSColor(srgbRed: 0.15, green: 0.225, blue: 0.32, alpha: 1),
                navSelected: NSColor(srgbRed: 0.14, green: 0.23, blue: 0.345, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.12, green: 0.195, blue: 0.295, alpha: 1),
                accent: NSColor(srgbRed: 0.40, green: 0.76, blue: 0.98, alpha: 1)
            )
        case (.ocean, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.87, green: 0.915, blue: 0.96, alpha: 1),
                sidebar: NSColor(srgbRed: 0.91, green: 0.945, blue: 0.98, alpha: 1),
                workspace: NSColor(srgbRed: 0.96, green: 0.978, blue: 0.995, alpha: 1),
                divider: NSColor(srgbRed: 0.78, green: 0.85, blue: 0.92, alpha: 1),
                navSelected: NSColor(srgbRed: 0.81, green: 0.885, blue: 0.96, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.84, green: 0.905, blue: 0.97, alpha: 1),
                accent: NSColor(srgbRed: 0.08, green: 0.40, blue: 0.72, alpha: 1)
            )
        case (.midnight, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.105, green: 0.095, blue: 0.165, alpha: 1),
                sidebar: NSColor(srgbRed: 0.14, green: 0.13, blue: 0.21, alpha: 1),
                workspace: NSColor(srgbRed: 0.12, green: 0.11, blue: 0.185, alpha: 1),
                divider: NSColor(srgbRed: 0.22, green: 0.20, blue: 0.31, alpha: 1),
                navSelected: NSColor(srgbRed: 0.22, green: 0.195, blue: 0.33, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.185, green: 0.165, blue: 0.28, alpha: 1),
                accent: NSColor(srgbRed: 0.70, green: 0.59, blue: 0.98, alpha: 1)
            )
        case (.midnight, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.91, green: 0.90, blue: 0.955, alpha: 1),
                sidebar: NSColor(srgbRed: 0.94, green: 0.935, blue: 0.975, alpha: 1),
                workspace: NSColor(srgbRed: 0.975, green: 0.97, blue: 0.992, alpha: 1),
                divider: NSColor(srgbRed: 0.835, green: 0.815, blue: 0.91, alpha: 1),
                navSelected: NSColor(srgbRed: 0.865, green: 0.845, blue: 0.945, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.885, green: 0.87, blue: 0.955, alpha: 1),
                accent: NSColor(srgbRed: 0.42, green: 0.27, blue: 0.76, alpha: 1)
            )
        case (.graphite, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.115, green: 0.118, blue: 0.122, alpha: 1),
                sidebar: NSColor(srgbRed: 0.15, green: 0.153, blue: 0.158, alpha: 1),
                workspace: NSColor(srgbRed: 0.13, green: 0.133, blue: 0.138, alpha: 1),
                divider: NSColor(srgbRed: 0.225, green: 0.228, blue: 0.235, alpha: 1),
                navSelected: NSColor(srgbRed: 0.22, green: 0.225, blue: 0.235, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.19, green: 0.195, blue: 0.205, alpha: 1),
                accent: NSColor(srgbRed: 0.36, green: 0.79, blue: 0.82, alpha: 1)
            )
        case (.graphite, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.905, green: 0.908, blue: 0.912, alpha: 1),
                sidebar: NSColor(srgbRed: 0.94, green: 0.942, blue: 0.945, alpha: 1),
                workspace: NSColor(srgbRed: 0.975, green: 0.976, blue: 0.978, alpha: 1),
                divider: NSColor(srgbRed: 0.835, green: 0.838, blue: 0.845, alpha: 1),
                navSelected: NSColor(srgbRed: 0.86, green: 0.865, blue: 0.872, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.885, green: 0.888, blue: 0.895, alpha: 1),
                accent: NSColor(srgbRed: 0.08, green: 0.45, blue: 0.49, alpha: 1)
            )
        case (.warm, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.135, green: 0.115, blue: 0.10, alpha: 1),
                sidebar: NSColor(srgbRed: 0.18, green: 0.15, blue: 0.13, alpha: 1),
                workspace: NSColor(srgbRed: 0.155, green: 0.13, blue: 0.115, alpha: 1),
                divider: NSColor(srgbRed: 0.26, green: 0.22, blue: 0.19, alpha: 1),
                navSelected: NSColor(srgbRed: 0.26, green: 0.215, blue: 0.18, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.22, green: 0.185, blue: 0.16, alpha: 1),
                accent: NSColor(srgbRed: 0.94, green: 0.68, blue: 0.36, alpha: 1)
            )
        case (.warm, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.935, green: 0.91, blue: 0.88, alpha: 1),
                sidebar: NSColor(srgbRed: 0.96, green: 0.94, blue: 0.91, alpha: 1),
                workspace: NSColor(srgbRed: 0.988, green: 0.978, blue: 0.96, alpha: 1),
                divider: NSColor(srgbRed: 0.86, green: 0.82, blue: 0.77, alpha: 1),
                navSelected: NSColor(srgbRed: 0.895, green: 0.86, blue: 0.815, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.915, green: 0.885, blue: 0.845, alpha: 1),
                accent: NSColor(srgbRed: 0.68, green: 0.38, blue: 0.10, alpha: 1)
            )
        case (.nord, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.155, green: 0.175, blue: 0.215, alpha: 1),
                sidebar: NSColor(srgbRed: 0.205, green: 0.23, blue: 0.285, alpha: 1),
                workspace: NSColor(srgbRed: 0.18, green: 0.204, blue: 0.251, alpha: 1),
                divider: NSColor(srgbRed: 0.265, green: 0.295, blue: 0.36, alpha: 1),
                navSelected: NSColor(srgbRed: 0.26, green: 0.30, blue: 0.37, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.23, green: 0.265, blue: 0.33, alpha: 1),
                accent: NSColor(srgbRed: 0.533, green: 0.753, blue: 0.816, alpha: 1)
            )
        case (.nord, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.885, green: 0.905, blue: 0.935, alpha: 1),
                sidebar: NSColor(srgbRed: 0.92, green: 0.935, blue: 0.958, alpha: 1),
                workspace: NSColor(srgbRed: 0.965, green: 0.973, blue: 0.985, alpha: 1),
                divider: NSColor(srgbRed: 0.805, green: 0.835, blue: 0.88, alpha: 1),
                navSelected: NSColor(srgbRed: 0.835, green: 0.865, blue: 0.91, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.86, green: 0.89, blue: 0.93, alpha: 1),
                accent: NSColor(srgbRed: 0.26, green: 0.44, blue: 0.62, alpha: 1)
            )
        case (.dracula, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.13, green: 0.135, blue: 0.175, alpha: 1),
                sidebar: NSColor(srgbRed: 0.175, green: 0.185, blue: 0.24, alpha: 1),
                workspace: NSColor(srgbRed: 0.157, green: 0.165, blue: 0.212, alpha: 1),
                divider: NSColor(srgbRed: 0.245, green: 0.255, blue: 0.33, alpha: 1),
                navSelected: NSColor(srgbRed: 0.265, green: 0.278, blue: 0.36, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.23, green: 0.242, blue: 0.315, alpha: 1),
                accent: NSColor(srgbRed: 0.741, green: 0.576, blue: 0.976, alpha: 1)
            )
        case (.dracula, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.91, green: 0.90, blue: 0.95, alpha: 1),
                sidebar: NSColor(srgbRed: 0.94, green: 0.935, blue: 0.97, alpha: 1),
                workspace: NSColor(srgbRed: 0.976, green: 0.973, blue: 0.992, alpha: 1),
                divider: NSColor(srgbRed: 0.83, green: 0.815, blue: 0.89, alpha: 1),
                navSelected: NSColor(srgbRed: 0.86, green: 0.845, blue: 0.93, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.885, green: 0.87, blue: 0.945, alpha: 1),
                accent: NSColor(srgbRed: 0.49, green: 0.29, blue: 0.78, alpha: 1)
            )
        case (.tokyoNight, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.082, green: 0.086, blue: 0.125, alpha: 1),
                sidebar: NSColor(srgbRed: 0.122, green: 0.128, blue: 0.185, alpha: 1),
                workspace: NSColor(srgbRed: 0.102, green: 0.106, blue: 0.149, alpha: 1),
                divider: NSColor(srgbRed: 0.185, green: 0.195, blue: 0.275, alpha: 1),
                navSelected: NSColor(srgbRed: 0.175, green: 0.19, blue: 0.285, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.15, green: 0.165, blue: 0.245, alpha: 1),
                accent: NSColor(srgbRed: 0.478, green: 0.635, blue: 0.969, alpha: 1)
            )
        case (.tokyoNight, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.83, green: 0.84, blue: 0.88, alpha: 1),
                sidebar: NSColor(srgbRed: 0.875, green: 0.882, blue: 0.915, alpha: 1),
                workspace: NSColor(srgbRed: 0.92, green: 0.925, blue: 0.948, alpha: 1),
                divider: NSColor(srgbRed: 0.76, green: 0.775, blue: 0.83, alpha: 1),
                navSelected: NSColor(srgbRed: 0.79, green: 0.805, blue: 0.865, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.815, green: 0.83, blue: 0.885, alpha: 1),
                accent: NSColor(srgbRed: 0.204, green: 0.329, blue: 0.541, alpha: 1)
            )
        case (.rose, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.145, green: 0.105, blue: 0.125, alpha: 1),
                sidebar: NSColor(srgbRed: 0.195, green: 0.14, blue: 0.168, alpha: 1),
                workspace: NSColor(srgbRed: 0.165, green: 0.12, blue: 0.145, alpha: 1),
                divider: NSColor(srgbRed: 0.285, green: 0.21, blue: 0.245, alpha: 1),
                navSelected: NSColor(srgbRed: 0.29, green: 0.205, blue: 0.245, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.245, green: 0.175, blue: 0.21, alpha: 1),
                accent: NSColor(srgbRed: 0.94, green: 0.58, blue: 0.68, alpha: 1)
            )
        case (.rose, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.95, green: 0.91, blue: 0.925, alpha: 1),
                sidebar: NSColor(srgbRed: 0.97, green: 0.94, blue: 0.952, alpha: 1),
                workspace: NSColor(srgbRed: 0.992, green: 0.978, blue: 0.984, alpha: 1),
                divider: NSColor(srgbRed: 0.885, green: 0.82, blue: 0.845, alpha: 1),
                navSelected: NSColor(srgbRed: 0.92, green: 0.86, blue: 0.885, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.938, green: 0.888, blue: 0.908, alpha: 1),
                accent: NSColor(srgbRed: 0.72, green: 0.23, blue: 0.38, alpha: 1)
            )
        case (.sakura, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.14, green: 0.115, blue: 0.14, alpha: 1),
                sidebar: NSColor(srgbRed: 0.185, green: 0.155, blue: 0.19, alpha: 1),
                workspace: NSColor(srgbRed: 0.16, green: 0.135, blue: 0.162, alpha: 1),
                divider: NSColor(srgbRed: 0.27, green: 0.225, blue: 0.275, alpha: 1),
                navSelected: NSColor(srgbRed: 0.27, green: 0.22, blue: 0.275, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.23, green: 0.19, blue: 0.235, alpha: 1),
                accent: NSColor(srgbRed: 0.97, green: 0.67, blue: 0.74, alpha: 1)
            )
        case (.sakura, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.96, green: 0.925, blue: 0.935, alpha: 1),
                sidebar: NSColor(srgbRed: 0.98, green: 0.955, blue: 0.962, alpha: 1),
                workspace: NSColor(srgbRed: 0.996, green: 0.986, blue: 0.989, alpha: 1),
                divider: NSColor(srgbRed: 0.895, green: 0.84, blue: 0.858, alpha: 1),
                navSelected: NSColor(srgbRed: 0.93, green: 0.875, blue: 0.895, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.95, green: 0.905, blue: 0.92, alpha: 1),
                accent: NSColor(srgbRed: 0.82, green: 0.34, blue: 0.46, alpha: 1)
            )
        case (.sandstone, true):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.13, green: 0.12, blue: 0.11, alpha: 1),
                sidebar: NSColor(srgbRed: 0.175, green: 0.16, blue: 0.148, alpha: 1),
                workspace: NSColor(srgbRed: 0.15, green: 0.138, blue: 0.128, alpha: 1),
                divider: NSColor(srgbRed: 0.255, green: 0.235, blue: 0.215, alpha: 1),
                navSelected: NSColor(srgbRed: 0.25, green: 0.228, blue: 0.205, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.215, green: 0.195, blue: 0.178, alpha: 1),
                accent: NSColor(srgbRed: 0.88, green: 0.60, blue: 0.46, alpha: 1)
            )
        case (.sandstone, false):
            return AppThemePalette(
                chrome: NSColor(srgbRed: 0.925, green: 0.905, blue: 0.875, alpha: 1),
                sidebar: NSColor(srgbRed: 0.952, green: 0.938, blue: 0.915, alpha: 1),
                workspace: NSColor(srgbRed: 0.984, green: 0.976, blue: 0.962, alpha: 1),
                divider: NSColor(srgbRed: 0.845, green: 0.818, blue: 0.778, alpha: 1),
                navSelected: NSColor(srgbRed: 0.88, green: 0.855, blue: 0.818, alpha: 1),
                rowSelected: NSColor(srgbRed: 0.905, green: 0.882, blue: 0.85, alpha: 1),
                accent: NSColor(srgbRed: 0.64, green: 0.34, blue: 0.22, alpha: 1)
            )
        }
    }
}
