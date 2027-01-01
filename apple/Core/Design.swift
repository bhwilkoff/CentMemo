// Design tokens, generated from design-tokens.json by tools/design_tokens.mjs. Do not edit by hand:
// change design-tokens.json at the repository root and run `node tools/design_tokens.mjs`.
// Every Apple platform reads this one file (it lives in Core/).

import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

extension Color {
    // Brand: UI chrome only, never content meaning.
    nonisolated static let brandPrimary = Color.looked(0)
    nonisolated static let brandOnPrimary = Color.looked(1)
    nonisolated static let brandBackground = Color.looked(2)
    nonisolated static let brandSurface = Color.looked(3)
    nonisolated static let brandSurfaceAlt = Color.looked(4)
    nonisolated static let brandText = Color.looked(5)
    nonisolated static let brandTextMuted = Color.looked(6)
    nonisolated static let brandBorder = Color.looked(7)

    // Semantic: content meaning only, never chrome.
    nonisolated static let semanticSuccess = Color.tokenPair(light: 0x1E7A4F, dark: 0x5CC593)
    nonisolated static let semanticWarning = Color.tokenPair(light: 0x8A5A00, dark: 0xE8B04B)
    nonisolated static let semanticError = Color.tokenPair(light: 0xB42318, dark: 0xFF8A80)
    nonisolated static let semanticErrorSurface = Color.tokenPair(light: 0xFDECEA, dark: 0x3A1D1B)
    nonisolated static let semanticCategoryFood = Color.tokenPair(light: 0xF85870, dark: 0xD80018)
    nonisolated static let semanticCategoryTravel = Color.tokenPair(light: 0x7088F8, dark: 0x2060F8)
    nonisolated static let semanticCategoryHome = Color.tokenPair(light: 0x38A800, dark: 0x309800)
    nonisolated static let semanticCategoryHealth = Color.tokenPair(light: 0xF000E8, dark: 0xF800F0)
    nonisolated static let semanticCategoryFun = Color.tokenPair(light: 0x8800F0, dark: 0xA018F8)
    nonisolated static let semanticCategoryShopping = Color.tokenPair(light: 0x009058, dark: 0x10B898)
    nonisolated static let semanticThemeClay = Color.tokenPair(light: 0xA33E25, dark: 0xFCA48D)
    nonisolated static let semanticThemePersimmon = Color.tokenPair(light: 0x964D09, dark: 0xFEA668)
    nonisolated static let semanticThemeOchre = Color.tokenPair(light: 0x815C0A, dark: 0xE9B452)
    nonisolated static let semanticThemeOlive = Color.tokenPair(light: 0x686800, dark: 0xC3C55A)
    nonisolated static let semanticThemeMoss = Color.tokenPair(light: 0x2F751D, dark: 0x90D281)
    nonisolated static let semanticThemeSage = Color.tokenPair(light: 0x1B735B, dark: 0x54D8B1)
    nonisolated static let semanticThemeTeal = Color.tokenPair(light: 0x157171, dark: 0x2AD7D7)
    nonisolated static let semanticThemeSky = Color.tokenPair(light: 0x006D91, dark: 0x60CCFC)
    nonisolated static let semanticThemeSlate = Color.tokenPair(light: 0x2F60B2, dark: 0x98BFFE)
    nonisolated static let semanticThemeIris = Color.tokenPair(light: 0x6451AC, dark: 0xBCB3FA)
    nonisolated static let semanticThemePlum = Color.tokenPair(light: 0x8A428E, dark: 0xE8A0EC)
    nonisolated static let semanticThemeRose = Color.tokenPair(light: 0x9D3A67, dark: 0xFF99C2)
    nonisolated static let semanticThemeStone = Color.tokenPair(light: 0x6F6964, dark: 0xB3ACA6)

    /// Rows: primary, onPrimary, background, surface, surfaceAlt, text, textMuted, border; each a (light, dark) pair.
    nonisolated private static let looks: [String: [(UInt32, UInt32)]] = [
        "aqua": [(0x044B55, 0x88DDED), (0xF3FCFE, 0x02242A), (0xD4F8FE, 0x05191D), (0xF6FDFF, 0x0B2529), (0xBDEDF5, 0x0F3136), (0x04272C, 0xE0F0F3), (0x365C63, 0x9EBEC4), (0xA5D4DD, 0x1D444A)],
        "sky": [(0x18417B, 0xB1D0FE), (0xF8FAFE, 0x0B1F3B), (0xE8F1FE, 0x0E1623), (0xFAFCFE, 0x172130), (0xD3E4FE, 0x1F2C3F), (0x152235, 0xE6EDF9), (0x46566E, 0xAAB9CE), (0xB7CCEC, 0x2E3E55)],
        "salmon": [(0x722424, 0xFFBAB4), (0xFEF9F8, 0x371211), (0xFFEBE9, 0x211110), (0xFEFBFA, 0x2E1A19), (0xFED9D6, 0x3D2322), (0x321A18, 0xF9E8E7), (0x6C4C49, 0xCDAFAD), (0xEABFBB, 0x523432)],
        "apricot": [(0x673201, 0xFABF99), (0xFFF9F5, 0x341600), (0xFFECE0, 0x201209), (0xFEFBF9, 0x2C1C11), (0xFEDBC4, 0x3B2618), (0x301C0E, 0xF7EAE2), (0x694F3D, 0xCAB2A3), (0xE5C3AC, 0x503726)],
        "citron": [(0x474500, 0xD3D391), (0xFAFBF3, 0x222100), (0xF2F3D4, 0x171707), (0xFCFDF3, 0x22220F), (0xE5E6C0, 0x2D2D14), (0x23230A, 0xEEEEE0), (0x57573A, 0xB9B9A0), (0xCDCEA8, 0x3F3F22)],
        "pistachio": [(0x3D4900, 0xC6D798), (0xF9FBF4, 0x1C2301), (0xECF5D7, 0x141809), (0xFAFDF4, 0x1E2311), (0xDEE8C4, 0x292E17), (0x1F240D, 0xEBEFE2), (0x52593D, 0xB4BBA2), (0xC6D0AC, 0x3A4125)],
    ]

    nonisolated private static func looked(_ i: Int) -> Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            let p = (looks[ChosenLook.current] ?? looks["aqua"]!)[i]
            return platformColor(traits.userInterfaceStyle == .dark ? p.1 : p.0)
        })
        #else
        Color(nsColor: NSColor(name: nil) { appearance in
            let p = (looks[ChosenLook.current] ?? looks["aqua"]!)[i]
            return platformColor(appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? p.1 : p.0)
        })
        #endif
    }

    nonisolated private static func tokenPair(light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { traits in
            platformColor(traits.userInterfaceStyle == .dark ? dark : light)
        })
        #else
        Color(nsColor: NSColor(name: nil) { appearance in
            platformColor(appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light)
        })
        #endif
    }

    #if canImport(UIKit)
    nonisolated private static func platformColor(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
    #else
    nonisolated private static func platformColor(_ v: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
    #endif
}

/// The six-level type ramp. Apple platforms use the system text styles, so
/// Dynamic Type keeps working; tvOS maps to its own larger ten-foot styles.
enum TypeRamp {
    #if os(tvOS)
    nonisolated static let pageTitle = Font.title.weight(.bold)  // L1
    #else
    nonisolated static let pageTitle = Font.largeTitle.weight(.bold)  // L1
    #endif
    #if os(tvOS)
    nonisolated static let sectionHeader = Font.title3.weight(.bold)  // L2
    #else
    nonisolated static let sectionHeader = Font.title2.weight(.bold)  // L2
    #endif
    #if os(tvOS)
    nonisolated static let bodyStrong = Font.headline.weight(.semibold)  // L3
    #else
    nonisolated static let bodyStrong = Font.headline.weight(.semibold)  // L3
    #endif
    #if os(tvOS)
    nonisolated static let body = Font.body.weight(.regular)  // L4
    #else
    nonisolated static let body = Font.body.weight(.regular)  // L4
    #endif
    #if os(tvOS)
    nonisolated static let caption = Font.caption.weight(.regular)  // L5
    #else
    nonisolated static let caption = Font.caption.weight(.regular)  // L5
    #endif
    #if os(tvOS)
    nonisolated static let tabular = Font.body.monospacedDigit().weight(.regular)  // L6
    #else
    nonisolated static let tabular = Font.body.monospacedDigit().weight(.regular)  // L6
    #endif
}

enum Spacing {
    nonisolated static let s1: CGFloat = 4
    nonisolated static let s2: CGFloat = 8
    nonisolated static let s3: CGFloat = 12
    nonisolated static let s4: CGFloat = 16
    nonisolated static let s6: CGFloat = 24
    nonisolated static let s8: CGFloat = 32
}

enum Radius {
    nonisolated static let control: CGFloat = 8
    nonisolated static let card: CGFloat = 12
}
