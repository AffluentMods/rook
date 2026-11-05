package labs.affluent.rook.widget

import androidx.compose.ui.graphics.Color

/**
 * The Rook palette, duplicated in Kotlin because a Glance widget cannot read the
 * Flutter theme. These must stay in step with RookColors in
 * lib/theme/app_theme.dart. Category colors are not here: the app sends each
 * category's color with the snapshot, from lib/util/category_colors.dart. The
 * one exception is [otherCategory].
 */
object RookWidgetTokens {
    val bone = Color(0xFFE9E7E2)
    // Labels sit on a translucent ground over any wallpaper, where the app's
    // grey text2 washes out against a bright image. Bone at 72% keeps them a
    // step below the figures and readable on light and dark alike.
    val secondary = Color(0xB8E9E7E2)
    val uncertain = Color(0xFFD9A441)
    val broken = Color(0xFFC4534E)
    val inflow = Color(0xFF4FA88B)
    val line = Color(0x1FFFFFFF) // divider over a translucent ground
    // The categories a narrow legend cannot name share one segment of the bar,
    // in the color of "Other": otherCategoryColor in category_colors.dart.
    val otherCategory = Color(0xFF6B7280)

    /** Background at 55% alpha over the wallpaper, matching the mockups. */
    fun background(alpha: Int = 140): Color =
        Color((alpha.coerceIn(77, 255) shl 24) or (0x131519))

    /**
     * The status dot, in the account cards' vocabulary: bone when every balance
     * is confirmed, amber when some are not, red when a balance feed has gone
     * silent.
     */
    fun statusColor(level: String): Color = when (level) {
        "ok" -> bone
        "broken" -> broken
        else -> uncertain
    }
}
