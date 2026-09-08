package labs.affluent.rook.widget

import androidx.compose.ui.graphics.Color

/**
 * The Rook palette, duplicated in Kotlin because a Glance widget cannot read the
 * Flutter theme. These must stay in step with RookColors in lib/theme/app_theme.dart.
 * The status-mark colors are the reason this widget exists: one tick per account
 * in the app's certainty encoding.
 */
object RookWidgetTokens {
    val ink0 = Color(0xFF0A0B0D)
    val ink1 = Color(0xFF131519)
    val bone = Color(0xFFE9E7E2)
    val text2 = Color(0xFF8A9099)
    val text3 = Color(0xFF5A6068)
    val uncertain = Color(0xFFD9A441)
    val broken = Color(0xFFC4534E)
    val inflow = Color(0xFF4FA88B)
    val line = Color(0x14FFFFFF) // subtle divider over a translucent ground

    // Category ramp, warm to dark.
    val ramp = listOf(
        Color(0xFFC96A4E),
        Color(0xFFB05F47),
        Color(0xFF96533F),
        Color(0xFF7C4737),
        Color(0xFF613A2E),
    )

    /** Background at 55% alpha over the wallpaper, matching the mockups. */
    fun background(alpha: Int = 140): Color =
        Color((alpha.coerceIn(77, 255) shl 24) or (0x131519))

    /** Maps a per-account mark state to its status color. */
    fun markColor(state: String): Color = when (state) {
        "confirmed" -> bone
        "stale" -> uncertain
        "broken" -> broken
        else -> text3 // "none" / unconfigured
    }
}
