import SwiftUI
import UIKit

enum ReadingTheme {
    static let bookTitleFont = Font.system(size: 21, weight: .medium, design: .serif)
    static let passageSize: CGFloat = 19
    static let preference = "daytimeReading"

    private static func color(_ day: UInt32, _ night: UInt32) -> UIColor {
        UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? night : day
            return UIColor(red: CGFloat(hex >> 16) / 255,
                           green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
    }

    static let shadow = Color(uiColor: color(0xB6A88F, 0x000000))
    static let background = Color(uiColor: color(0xEFE9DD, 0x120F0D))
    static let paper = Color(uiColor: color(0xFCF9F1, 0x1C1815))
    static let reverse = Color(uiColor: color(0xF9F5EB, 0x1A1613))
    static let expanded = Color(uiColor: color(0xFFFCF5, 0x2A241F))
    static let inkColor = color(0x28231E, 0xEAE3D8)
    static let bronzeColor = color(0x795632, 0xC9A87D)
    static let engravingColor = color(0x192D40, 0xC9A87D)
    static let coverTitle = Color(uiColor: color(0x192D40, 0xEAE3D8))
    static let ink = Color(uiColor: inkColor)
    static let bronze = Color(uiColor: bronzeColor)
    private static let mosaicAccent = Color(uiColor: color(0x45617B, 0x327B92))

    static func mosaicColor(row: Int, column: Int, seed: UInt8) -> Color {
        // Mezcla estable por celda para evitar parpadeos durante el trazado.
        var n = UInt32(truncatingIfNeeded: row * 4096 + column + Int(seed) * 1048576)
        n = (n ^ (n >> 16)) &* 0x7feb352d
        n = (n ^ (n >> 15)) &* 0x846ca68b
        return (n ^ (n >> 16)) % 5 == 0 ? mosaicAccent : bronze
    }
    static let accent = Color(uiColor: color(0x936337, 0x7A6248))
    static let muted = Color(uiColor: color(0x786B59, 0xA69685))
    static let swipe = Color(uiColor: color(0xD4B58D, 0xB59468))
    static let exportInk = Color(uiColor: color(0x28231E, 0xF0E8DB))
}

struct SettingsView: View {
    @Binding var daytime: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Ajustes")
                    .font(.system(.largeTitle, design: .serif))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                ZigniIconButton(symbol: "xmark", label: "Cerrar ajustes") { dismiss() }
            }
            .padding(.horizontal, 26)
            .padding(.top, 24)

            List {
                Section("Apariencia") {
                    option("Día", icon: "sun.max", day: true)
                    option("Noche", icon: "moon", day: false)
                }
                .listRowBackground(ReadingTheme.paper)
                .listRowSeparatorTint(ReadingTheme.bronze.opacity(0.2))
            }
            .scrollContentBackground(.hidden)
        }
        .foregroundStyle(ReadingTheme.ink)
        .background(ReadingTheme.background.ignoresSafeArea())
        .preferredColorScheme(daytime ? .light : .dark)
    }

    private func option(_ title: String, icon: String, day: Bool) -> some View {
        Button {
            daytime = day
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).frame(width: 24)
                Text(title).foregroundStyle(ReadingTheme.ink)
                Spacer()
                if daytime == day {
                    Image(systemName: "checkmark").font(.body.weight(.medium))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(ReadingTheme.bronze)
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(daytime == day ? .isSelected : [])
    }
}
