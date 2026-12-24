import SwiftUI

/// GitHub Primer Dark visual tokens shared across the floating HUD and WidgetKit extension.
enum GHTheme {
    // Canvas surfaces
    static let canvasDefault = Color(red: 0.051, green: 0.067, blue: 0.090)   // #0D1117
    static let canvasSubtle = Color(red: 0.086, green: 0.106, blue: 0.133)    // #161B22
    static let canvasInset = Color(red: 0.039, green: 0.051, blue: 0.071)     // #0A0D12
    static let surfaceElevated = Color(red: 0.129, green: 0.149, blue: 0.176) // #21262D

    // Borders
    static let borderDefault = Color(red: 0.188, green: 0.212, blue: 0.239)   // #30363D
    static let borderMuted = Color(red: 0.129, green: 0.149, blue: 0.176)     // #21262D

    // Foreground typography
    static let fgDefault = Color(red: 0.902, green: 0.929, blue: 0.953)       // #E6EDF3
    static let fgMuted = Color(red: 0.545, green: 0.580, blue: 0.620)         // #8B949E
    static let fgSubtle = Color(red: 0.431, green: 0.463, blue: 0.506)        // #6E7681

    // Semantic accents (Primer Dark)
    static let accentBlue = Color(red: 0.345, green: 0.651, blue: 1.000)      // #58A6FF (links / pinned)
    static let starGold = Color(red: 0.890, green: 0.702, blue: 0.255)        // #E3B341 (stars)
    static let issueGreen = Color(red: 0.247, green: 0.725, blue: 0.314)      // #3FB950 (open issues)
    static let releasePurple = Color(red: 0.639, green: 0.443, blue: 0.969)   // #A371F7 (releases / downloads)
    static let warningAmber = Color(red: 0.824, green: 0.600, blue: 0.133)    // #D29922
    static let dangerRed = Color(red: 0.973, green: 0.318, blue: 0.286)       // #F85149
    static let btnPrimaryBg = Color(red: 0.137, green: 0.525, blue: 0.212)    // #238636

    // GitHub contribution green ramp (subtle decorative / chart accents)
    static let contribL1 = Color(red: 0.055, green: 0.267, blue: 0.161)       // #0E4429
    static let contribL2 = Color(red: 0.000, green: 0.427, blue: 0.196)       // #006D32
    static let contribL3 = Color(red: 0.149, green: 0.651, blue: 0.255)       // #26A641
    static let contribL4 = Color(red: 0.224, green: 0.827, blue: 0.325)       // #39D353

    /// Official GitHub Linguist dot colors for common languages.
    static func languageColor(_ language: String?) -> Color {
        guard let lang = language?.lowercased() else { return fgSubtle }
        switch lang {
        case "swift": return Color(red: 0.941, green: 0.318, blue: 0.220)      // #F05138
        case "typescript": return Color(red: 0.192, green: 0.471, blue: 0.776) // #3178C6
        case "javascript": return Color(red: 0.945, green: 0.878, blue: 0.353) // #F1E05A
        case "python": return Color(red: 0.208, green: 0.447, blue: 0.647)     // #3572A5
        case "go": return Color(red: 0.000, green: 0.678, blue: 0.847)         // #00ADD8
        case "rust": return Color(red: 0.871, green: 0.647, blue: 0.518)       // #DEA584
        case "shell": return Color(red: 0.537, green: 0.878, blue: 0.318)      // #89E051
        case "html": return Color(red: 0.890, green: 0.298, blue: 0.149)       // #E34C26
        case "css": return Color(red: 0.337, green: 0.239, blue: 0.486)        // #563D7C
        case "vue": return Color(red: 0.255, green: 0.722, blue: 0.514)        // #41B883
        case "java": return Color(red: 0.690, green: 0.447, blue: 0.098)       // #B07219
        case "kotlin": return Color(red: 0.663, green: 0.482, blue: 1.000)     // #A97BFF
        case "c++", "cpp": return Color(red: 0.953, green: 0.294, blue: 0.490) // #F34B7D
        case "c": return Color(red: 0.333, green: 0.333, blue: 0.333)          // #555555
        case "c#": return Color(red: 0.090, green: 0.525, blue: 0.000)         // #178600
        case "ruby": return Color(red: 0.439, green: 0.082, blue: 0.086)       // #701516
        case "dart": return Color(red: 0.000, green: 0.706, blue: 0.671)       // #00B4AB
        case "objective-c": return Color(red: 0.263, green: 0.557, blue: 1.0)  // #438EFF
        default: return fgMuted
        }
    }
}
