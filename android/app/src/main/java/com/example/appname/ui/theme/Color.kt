// Design tokens, generated from design-tokens.json by tools/design_tokens.mjs. Do not edit by hand:
// change design-tokens.json at the repository root and run `node tools/design_tokens.mjs`.
package com.example.appname.ui.theme

import androidx.compose.ui.graphics.Color

// --- BRAND tokens (UI chrome only, never content meaning) ---
val BrandPrimaryLight = Color(0xFF044B55)
val BrandPrimaryDark = Color(0xFF88DDED)
val BrandOnPrimaryLight = Color(0xFFF3FCFE)
val BrandOnPrimaryDark = Color(0xFF02242A)
val BrandBackgroundLight = Color(0xFFD4F8FE)
val BrandBackgroundDark = Color(0xFF05191D)
val BrandSurfaceLight = Color(0xFFF6FDFF)
val BrandSurfaceDark = Color(0xFF0B2529)
val BrandSurfaceAltLight = Color(0xFFBDEDF5)
val BrandSurfaceAltDark = Color(0xFF0F3136)
val BrandTextLight = Color(0xFF04272C)
val BrandTextDark = Color(0xFFE0F0F3)
val BrandTextMutedLight = Color(0xFF365C63)
val BrandTextMutedDark = Color(0xFF9EBEC4)
val BrandBorderLight = Color(0xFFA5D4DD)
val BrandBorderDark = Color(0xFF1D444A)

// --- SEMANTIC tokens (content only, never chrome) ---
// Read them through AppSemantics (Theme.kt), never through colorScheme, so
// Material You dynamic color can never change what they mean.
data class SemanticColors(
    val success: Color,
    val warning: Color,
    val error: Color,
    val errorSurface: Color,
    val categoryFood: Color,
    val categoryTravel: Color,
    val categoryHome: Color,
    val categoryHealth: Color,
    val categoryFun: Color,
    val categoryShopping: Color,
    val themeClay: Color,
    val themePersimmon: Color,
    val themeOchre: Color,
    val themeOlive: Color,
    val themeMoss: Color,
    val themeSage: Color,
    val themeTeal: Color,
    val themeSky: Color,
    val themeSlate: Color,
    val themeIris: Color,
    val themePlum: Color,
    val themeRose: Color,
    val themeStone: Color,
)

val LightSemanticColors = SemanticColors(
    success = Color(0xFF1E7A4F),
    warning = Color(0xFF8A5A00),
    error = Color(0xFFB42318),
    errorSurface = Color(0xFFFDECEA),
    categoryFood = Color(0xFFF85870),
    categoryTravel = Color(0xFF7088F8),
    categoryHome = Color(0xFF38A800),
    categoryHealth = Color(0xFFF000E8),
    categoryFun = Color(0xFF8800F0),
    categoryShopping = Color(0xFF009058),
    themeClay = Color(0xFFA33E25),
    themePersimmon = Color(0xFF964D09),
    themeOchre = Color(0xFF815C0A),
    themeOlive = Color(0xFF686800),
    themeMoss = Color(0xFF2F751D),
    themeSage = Color(0xFF1B735B),
    themeTeal = Color(0xFF157171),
    themeSky = Color(0xFF006D91),
    themeSlate = Color(0xFF2F60B2),
    themeIris = Color(0xFF6451AC),
    themePlum = Color(0xFF8A428E),
    themeRose = Color(0xFF9D3A67),
    themeStone = Color(0xFF6F6964),
)

val DarkSemanticColors = SemanticColors(
    success = Color(0xFF5CC593),
    warning = Color(0xFFE8B04B),
    error = Color(0xFFFF8A80),
    errorSurface = Color(0xFF3A1D1B),
    categoryFood = Color(0xFFD80018),
    categoryTravel = Color(0xFF2060F8),
    categoryHome = Color(0xFF309800),
    categoryHealth = Color(0xFFF800F0),
    categoryFun = Color(0xFFA018F8),
    categoryShopping = Color(0xFF10B898),
    themeClay = Color(0xFFFCA48D),
    themePersimmon = Color(0xFFFEA668),
    themeOchre = Color(0xFFE9B452),
    themeOlive = Color(0xFFC3C55A),
    themeMoss = Color(0xFF90D281),
    themeSage = Color(0xFF54D8B1),
    themeTeal = Color(0xFF2AD7D7),
    themeSky = Color(0xFF60CCFC),
    themeSlate = Color(0xFF98BFFE),
    themeIris = Color(0xFFBCB3FA),
    themePlum = Color(0xFFE8A0EC),
    themeRose = Color(0xFFFF99C2),
    themeStone = Color(0xFFB3ACA6),
)

object Spacing {
    const val S1 = 4 // dp
    const val S2 = 8 // dp
    const val S3 = 12 // dp
    const val S4 = 16 // dp
    const val S6 = 24 // dp
    const val S8 = 32 // dp
}

object Radius {
    const val Control = 8 // dp
    const val Card = 12 // dp
}
