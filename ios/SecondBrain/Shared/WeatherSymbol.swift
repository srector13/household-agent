import SwiftUI

/// SF Symbol for a WMO weather code (Open-Meteo).
enum WeatherSymbol {
    static func name(_ code: Int?, rain: Int = 0) -> String {
        switch code ?? -1 {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return rain >= 50 ? "cloud.rain.fill" : "cloud.fill"
        }
    }

    /// The colours for a symbol's two layers, for `.symbolRenderingMode(.palette)`: the cloud or
    /// thermometer first, then what falls from it or sits beside it. Never `.multicolor`, whose cloud
    /// is white and disappears on a white card or widget.
    static func palette(_ name: String) -> (Color, Color) {
        switch name {
        case "sun.max.fill": return (.yellow, .yellow)
        case "cloud.sun.fill": return (.secondary, .yellow)
        case "thermometer.sun.fill": return (.secondary, .orange)
        case "cloud.fill", "cloud.fog.fill": return (.secondary, .secondary)
        default: return (.secondary, .cyan)   // rain, drizzle, snow, storms, thermometer.snowflake
        }
    }
}
