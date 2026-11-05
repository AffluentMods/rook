package labs.affluent.rook.widget

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import labs.affluent.rook.MainActivity
import org.json.JSONArray
import org.json.JSONObject

/**
 * The Rook home-screen widget. Renders entirely from the snapshot the app writes
 * through home_widget (a plain SharedPreferences file), so it works with the app
 * force stopped and no network. Every string arrives formatted and localized by
 * the app; the widget only lays them out.
 *
 * It fills whatever size it is given, top down, adding a section only when all
 * of it fits: the two figures always; then how many balances are confirmed;
 * then this month's spending by category; then as many recent transactions as
 * there is room for.
 *
 * Glance renders at most ten children in a row or column and silently drops the
 * rest, so every section is its own container and gaps are padding where they
 * can be, keeping each container well under the limit.
 */
class RookGlanceWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val prefs = context.getSharedPreferences(
                "HomeWidgetPreferences", Context.MODE_PRIVATE)
            Content(context, Snapshot.read(prefs))
        }
    }

    @Composable
    private fun Content(context: Context, s: Snapshot) {
        val size = LocalSize.current
        val wide = size.width >= 300.dp
        // Text grows with the system font size, and so does the room each
        // section needs.
        val scale = context.resources.configuration.fontScale
        val contentWidth = size.width - PadH * 2

        var room = size.height - PadV * 2 -
            lineHeight(12, scale) - lineHeight(if (wide) 30 else 26, scale)
        val statusHeight = StatusGap + lineHeight(12, scale)
        val showStatus = s.status.isNotEmpty() && room >= statusHeight
        if (showStatus) room -= statusHeight
        val spendHeight = SpendGap + BarHeight + LegendGap + lineHeight(12, scale)
        val showSpend = s.categories.isNotEmpty() && room >= spendHeight
        if (showSpend) room -= spendHeight
        val rowHeight = lineHeight(13, scale) + RowPadding * 2
        val rows = if (room < RecentGap + rowHeight) 0 else minOf(
            s.recent.size, ((room - RecentGap) / rowHeight).toInt(), MaxRows)

        Box(
            modifier = GlanceModifier
                .fillMaxSize()
                .background(ColorProvider(RookWidgetTokens.background()))
                .padding(horizontal = PadH, vertical = PadV)
                .clickable(actionStartActivity(
                    Intent(context, MainActivity::class.java))),
        ) {
            Column(modifier = GlanceModifier.fillMaxSize()) {
                Figures(s, wide)
                if (showStatus) Status(s.status, s.statusLevel)
                if (showSpend) Spend(s.categories, contentWidth, scale)
                if (rows > 0) Recent(s.recent.take(rows), rowHeight)
            }
        }
    }

    @Composable
    private fun Figures(s: Snapshot, wide: Boolean) {
        Row(modifier = GlanceModifier.fillMaxWidth()) {
            Column(modifier = GlanceModifier.defaultWeight()) {
                Label(s.netWorthLabel)
                Text(
                    s.netWorth,
                    maxLines = 1,
                    style = TextStyle(
                        color = ColorProvider(RookWidgetTokens.bone),
                        fontSize = if (wide) 30.sp else 26.sp,
                        fontWeight = FontWeight.Medium,
                    ),
                )
            }
            val spent = s.monthSpend
            if (spent != null) {
                Spacer(GlanceModifier.width(12.dp))
                Column(horizontalAlignment = Alignment.End) {
                    Label(s.spentLabel)
                    Text(
                        spent,
                        maxLines = 1,
                        style = TextStyle(
                            color = ColorProvider(RookWidgetTokens.bone),
                            fontSize = if (wide) 20.sp else 17.sp,
                        ),
                    )
                }
            }
        }
    }

    @Composable
    private fun Label(text: String) {
        Text(
            text,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(RookWidgetTokens.secondary),
                fontSize = 12.sp,
            ),
        )
    }

    @Composable
    private fun Status(text: String, level: String) {
        Row(
            modifier = GlanceModifier.padding(top = StatusGap),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Dot(RookWidgetTokens.statusColor(level))
            Spacer(GlanceModifier.width(6.dp))
            Label(text)
        }
    }

    @Composable
    private fun Dot(color: Color) {
        Box(
            modifier = GlanceModifier
                .size(DotSize)
                .cornerRadius(DotSize / 2)
                .background(ColorProvider(color)),
        ) {}
    }

    @Composable
    private fun Spend(categories: List<Slice>, width: Dp, scale: Float) {
        Column(modifier = GlanceModifier.padding(top = SpendGap)) {
            Bar(categories, width)
            Row(
                modifier = GlanceModifier.padding(top = LegendGap),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                legendThatFits(categories, width, scale).forEachIndexed { i, c ->
                    LegendEntry(c, start = if (i > 0) LegendSpacing else 0.dp)
                }
            }
        }
    }

    @Composable
    private fun LegendEntry(c: Slice, start: Dp) {
        Row(
            modifier = GlanceModifier.padding(start = start),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Dot(Color(c.color))
            Spacer(GlanceModifier.width(5.dp))
            Label(c.label)
            Spacer(GlanceModifier.width(4.dp))
            Text(
                c.amount,
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(RookWidgetTokens.bone),
                    fontSize = 12.sp,
                ),
            )
        }
    }

    /**
     * Spending split by category, each segment as wide as its share. Glance
     * cannot weight a row's children, so widths come from the widget's measured
     * size. Every segment keeps a sliver, so a small category still shows; the
     * largest gives up the difference.
     */
    @Composable
    private fun Bar(categories: List<Slice>, width: Dp) {
        val usable = width.value - SegmentGap.value * (categories.size - 1)
        val widths = segmentWidths(categories.map { it.cents }, usable)
        Row {
            categories.forEachIndexed { i, c ->
                if (i > 0) Spacer(GlanceModifier.width(SegmentGap))
                Box(
                    modifier = GlanceModifier
                        .width(widths[i].dp)
                        .height(BarHeight)
                        .cornerRadius(BarHeight / 2)
                        .background(ColorProvider(Color(c.color))),
                ) {}
            }
        }
    }

    private fun segmentWidths(cents: List<Long>, usable: Float): List<Float> {
        val total = cents.sum().coerceAtLeast(1).toFloat()
        val widths = cents.map { maxOf(MinSegment.value, usable * it / total) }
            .toMutableList()
        val excess = widths.sum() - usable
        if (excess > 0) {
            val largest = widths.indices.maxByOrNull { widths[it] } ?: return widths
            widths[largest] = maxOf(MinSegment.value, widths[largest] - excess)
        }
        return widths
    }

    /**
     * The legend entries that fit on one line, largest first. RemoteViews clips
     * rather than wraps, so entries are measured roughly (an average glyph
     * width) and dropped from the end instead of being cut through.
     */
    private fun legendThatFits(categories: List<Slice>, width: Dp, scale: Float): List<Slice> {
        val glyph = 6.6f * scale
        var used = 0f
        val fits = mutableListOf<Slice>()
        for (c in categories) {
            val gap = if (fits.isEmpty()) 0f else LegendSpacing.value
            val entry = gap + DotSize.value + 9f + (c.label.length + c.amount.length) * glyph
            if (used + entry > width.value) break
            used += entry
            fits += c
        }
        return fits
    }

    @Composable
    private fun Recent(rows: List<RecentRow>, rowHeight: Dp) {
        Column(
            modifier = GlanceModifier.fillMaxWidth().padding(top = RecentGap - 1.dp),
        ) {
            Box(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .height(1.dp)
                    .background(ColorProvider(RookWidgetTokens.line)),
            ) {}
            rows.forEach { RecentLine(it, rowHeight) }
        }
    }

    @Composable
    private fun RecentLine(r: RecentRow, height: Dp) {
        Row(
            modifier = GlanceModifier.fillMaxWidth().height(height),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                r.merchant,
                modifier = GlanceModifier.defaultWeight(),
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(RookWidgetTokens.bone),
                    fontSize = 13.sp,
                ),
            )
            Spacer(GlanceModifier.width(12.dp))
            Text(
                r.amount,
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(
                        if (r.inflow) RookWidgetTokens.inflow else RookWidgetTokens.bone),
                    fontSize = 13.sp,
                ),
            )
        }
    }
}

/** The widget's reading of the app's snapshot, every field already formatted. */
private data class Snapshot(
    val netWorthLabel: String,
    val netWorth: String,
    val spentLabel: String,
    val monthSpend: String?,
    val status: String,
    val statusLevel: String,
    val categories: List<Slice>,
    val recent: List<RecentRow>,
) {
    companion object {
        fun read(prefs: SharedPreferences) = Snapshot(
            // The English fallbacks show only until the app first writes a
            // snapshot.
            netWorthLabel = prefs.getString("label_net_worth", null) ?: "Net worth",
            netWorth = prefs.getString("net_worth", null) ?: "—",
            spentLabel = prefs.getString("label_spent", null) ?: "This month",
            monthSpend = prefs.getString("month_spend", null),
            status = prefs.getString("status", null) ?: "",
            statusLevel = prefs.getString("status_level", null) ?: "ok",
            categories = parseList(prefs.getString("categories", null)) {
                Slice(
                    it.getString("label"),
                    it.getString("amount"),
                    it.getLong("cents"),
                    it.getLong("color").toInt(),
                )
            },
            recent = parseList(prefs.getString("recent", null)) {
                RecentRow(
                    it.getString("merchant"),
                    it.getString("amount"),
                    it.optBoolean("inflow"),
                )
            },
        )

        private fun <T> parseList(json: String?, item: (JSONObject) -> T): List<T> {
            if (json == null) return emptyList()
            return try {
                val arr = JSONArray(json)
                (0 until arr.length()).map { item(arr.getJSONObject(it)) }
            } catch (_: Exception) {
                emptyList()
            }
        }
    }
}

private data class Slice(val label: String, val amount: String, val cents: Long, val color: Int)

private data class RecentRow(val merchant: String, val amount: String, val inflow: Boolean)

private val PadH = 16.dp
private val PadV = 14.dp
private val StatusGap = 6.dp
private val SpendGap = 12.dp
private val BarHeight = 6.dp
private val LegendGap = 8.dp
private val LegendSpacing = 12.dp
private val SegmentGap = 2.dp
private val MinSegment = 4.dp
private val DotSize = 6.dp
private val RecentGap = 11.dp // the space above the divider, and the divider
private val RowPadding = 4.dp
private const val MaxRows = 4

/** A line of text at [sp], with the platform's font padding, in dp. */
private fun lineHeight(sp: Int, scale: Float): Dp = (sp * 1.35f * scale).dp
