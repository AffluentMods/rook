package labs.affluent.rook.widget

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.Resources
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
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
import kotlin.math.ceil
import labs.affluent.rook.MainActivity
import org.json.JSONArray
import org.json.JSONObject

/**
 * The Rook home-screen widget. Renders entirely from the snapshot the app writes
 * through home_widget (a plain SharedPreferences file), so it works with the app
 * force stopped and no network. Every string arrives formatted and localized by
 * the app; the widget only lays them out.
 *
 * It fills whatever size it is shown at, adding a section only when all of it
 * fits: the two figures always; then this month's spending by category and how
 * many balances are confirmed, whichever fit, spending first; then as many
 * recent transactions as there is room for. Too short for the figures, it shows
 * net worth on one line.
 *
 * Sizes are responsive: a breakpoint wherever a section joins, and the host
 * shows the closest one that fits the widget's real size. Exact sizing laid out
 * for the sizes the launcher reports instead, and some launchers report sizes a
 * little larger than the widget is shown at. Then nothing fits, the host falls
 * back to the smallest layout, and a tall widget drew the layout meant for a
 * short landscape strip.
 *
 * Glance renders at most ten children in a row or column and silently drops the
 * rest, so every section is its own container and gaps are padding where they
 * can be, keeping each container well under the limit.
 */
class RookGlanceWidget : GlanceAppWidget() {
    override val sizeMode: SizeMode
        get() = responsiveSizes(Resources.getSystem().configuration.fontScale)

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val prefs = context.getSharedPreferences(
                "HomeWidgetPreferences", Context.MODE_PRIVATE)
            Content(context, Snapshot.read(prefs))
        }
    }

    @Composable
    private fun Content(context: Context, s: Snapshot) {
        // One of the breakpoints: the closest to the widget's real size that
        // fits in it.
        val size = LocalSize.current
        // Text grows with the system font size, and so does the room each
        // section needs.
        val scale = context.resources.configuration.fontScale
        val full = size.height + Epsilon >= fullHeight(size.width, scale)
        Box(
            modifier = GlanceModifier
                .fillMaxSize()
                .background(ColorProvider(RookWidgetTokens.background()))
                .padding(horizontal = PadH, vertical = if (full) PadV else PadVOneLine)
                .clickable(actionStartActivity(
                    Intent(context, MainActivity::class.java))),
            contentAlignment = Alignment.CenterStart,
        ) {
            if (full) Full(s, size, scale) else OneLine(s)
        }
    }

    @Composable
    private fun Full(s: Snapshot, size: DpSize, scale: Float) {
        val contentWidth = size.width - PadH * 2
        val type = typeThatFits(s, size.width, contentWidth, scale)
        var room = size.height + Epsilon - PadV * 2 - figuresHeight(type, scale)
        val legend = legendThatFits(s.categories, contentWidth, scale)
        val showSpend = legend.isNotEmpty() && room >= spendHeight(scale)
        if (showSpend) room -= spendHeight(scale)
        val showStatus = s.status.isNotEmpty() && room >= statusHeight(scale)
        if (showStatus) room -= statusHeight(scale)
        val rowHeight = recentRowHeight(scale)
        val rows = if (room < RecentGap + rowHeight) 0 else minOf(
            s.recent.size, ((room - RecentGap) / rowHeight).toInt(), MaxRows)

        Column(modifier = GlanceModifier.fillMaxSize()) {
            // The widget is a little larger than its breakpoint. The difference
            // goes between the figures and the details, keeping the details on
            // the bottom edge instead of leaving a gap under them; with no
            // details, the figures sit in the middle.
            if (!showSpend && !showStatus && rows == 0) {
                Spacer(GlanceModifier.defaultWeight())
            }
            Figures(s, type)
            Spacer(GlanceModifier.defaultWeight())
            if (showStatus) Status(s.status, s.statusLevel)
            if (showSpend) Spend(s.categories, legend, contentWidth)
            if (rows > 0) Recent(s.recent.take(rows), rowHeight)
        }
    }

    @Composable
    private fun Figures(s: Snapshot, type: Type) {
        Row(modifier = GlanceModifier.fillMaxWidth()) {
            Column(modifier = GlanceModifier.defaultWeight()) {
                Label(s.netWorthLabel, type.label)
                Text(
                    s.netWorth,
                    maxLines = 1,
                    style = TextStyle(
                        color = ColorProvider(RookWidgetTokens.bone),
                        fontSize = type.figure.sp,
                        fontWeight = FontWeight.Medium,
                    ),
                )
            }
            val spent = s.monthSpend
            if (spent != null) {
                Spacer(GlanceModifier.width(FiguresGap))
                Column(horizontalAlignment = Alignment.End) {
                    Label(s.spentLabel, type.label)
                    Text(
                        spent,
                        maxLines = 1,
                        style = TextStyle(
                            color = ColorProvider(RookWidgetTokens.bone),
                            fontSize = type.spent.sp,
                        ),
                    )
                }
            }
        }
    }

    /** The shortest widget: net worth and its label on one line. */
    @Composable
    private fun OneLine(s: Snapshot) {
        Row(
            modifier = GlanceModifier.fillMaxSize(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Label(s.netWorthLabel)
            Spacer(GlanceModifier.width(8.dp))
            Text(
                s.netWorth,
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(RookWidgetTokens.bone),
                    fontSize = OneLineSp.sp,
                    fontWeight = FontWeight.Medium,
                ),
            )
        }
    }

    @Composable
    private fun Label(text: String, textSize: Int = LabelSp) {
        Text(
            text,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(RookWidgetTokens.secondary),
                fontSize = textSize.sp,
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
    private fun Spend(categories: List<Slice>, legend: List<Slice>, width: Dp) {
        Column(modifier = GlanceModifier.fillMaxWidth().padding(top = SpendGap)) {
            Bar(barSlices(categories, legend.size), width)
            Row(
                modifier = GlanceModifier.padding(top = LegendGap),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                legend.forEachIndexed { i, c ->
                    LegendEntry(c, start = if (i > 0) LegendSpacing else 0.dp)
                }
            }
        }
    }

    /**
     * A segment for each category the legend names, and one grey segment for
     * the rest when it cannot name them all, so no color on the bar goes
     * unexplained.
     */
    private fun barSlices(categories: List<Slice>, named: Int): List<Slice> {
        if (named >= categories.size) return categories
        val rest = categories.drop(named).sumOf { it.cents }
        return categories.take(named) +
            Slice("", "", rest, RookWidgetTokens.otherCategory.toArgb())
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
                    fontSize = LabelSp.sp,
                ),
            )
        }
    }

    /**
     * Spending split by category, each segment as wide as its share. Glance
     * cannot weight a row's children by share, so widths come from the
     * breakpoint's width, and the largest segment also takes whatever the widget
     * has beyond it, so the bar always runs edge to edge. Every segment keeps a
     * sliver, so a small category still shows.
     */
    @Composable
    private fun Bar(categories: List<Slice>, width: Dp) {
        val usable = width.value - SegmentGap.value * (categories.size - 1)
        val widths = segmentWidths(categories.map { it.cents }, usable)
        val largest = widths.indices.maxByOrNull { widths[it] } ?: 0
        Row(modifier = GlanceModifier.fillMaxWidth()) {
            categories.forEachIndexed { i, c ->
                if (i > 0) Spacer(GlanceModifier.width(SegmentGap))
                val segment = if (i == largest) {
                    GlanceModifier.defaultWeight()
                } else {
                    GlanceModifier.width(widths[i].dp)
                }
                Box(
                    modifier = segment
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
     * rather than wraps, so entries are measured roughly and dropped from the
     * end instead of being cut through.
     */
    private fun legendThatFits(categories: List<Slice>, width: Dp, scale: Float): List<Slice> {
        var used = 0f
        val fits = mutableListOf<Slice>()
        for (c in categories) {
            val gap = if (fits.isEmpty()) 0f else LegendSpacing.value
            val entry = gap + DotSize.value + 9f +
                textWidth(c.label + c.amount, LabelSp, scale)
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
                    fontSize = RecentSp.sp,
                ),
            )
            Spacer(GlanceModifier.width(12.dp))
            Text(
                r.amount,
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(
                        if (r.inflow) RookWidgetTokens.inflow else RookWidgetTokens.bone),
                    fontSize = RecentSp.sp,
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

/** Type sizes in sp: each figure's label, net worth, and the month's spending. */
private class Type(val label: Int, val figure: Int, val spent: Int)

/**
 * Largest first. A wide widget starts at the first and a narrower one at the
 * second; either steps down while the two figures would not fit side by side.
 * RemoteViews clips text rather than shrinking it, and a figure cut short
 * would misstate the amount.
 */
private val Types = listOf(Type(12, 30, 20), Type(12, 26, 17), Type(12, 22, 15))

private fun startType(width: Dp) = if (width >= WideWidth) Types[0] else Types[1]

private fun typeThatFits(s: Snapshot, width: Dp, contentWidth: Dp, scale: Float): Type =
    Types.drop(if (width >= WideWidth) 0 else 1)
        .firstOrNull { figuresWidth(s, it, scale) <= contentWidth.value }
        ?: Types.last()

/** The two figures side by side, labels included, estimated generously. */
private fun figuresWidth(s: Snapshot, t: Type, scale: Float): Float {
    val net = maxOf(
        textWidth(s.netWorth, t.figure, scale),
        textWidth(s.netWorthLabel, t.label, scale),
    )
    val spent = s.monthSpend ?: return net
    return net + FiguresGap.value + maxOf(
        textWidth(spent, t.spent, scale),
        textWidth(s.spentLabel, t.label, scale),
    )
}

/**
 * Text width from an average glyph of 0.55em: generous for figures, whose
 * commas and points are narrow, and about right for words.
 */
private fun textWidth(text: String, textSize: Int, scale: Float): Float =
    text.length * textSize * GlyphEm * scale

/**
 * A line of text at [textSize] sp, with the platform's font padding, in dp.
 * Roboto measures 1.35em; the rest is for system fonts that run taller, since
 * a section that overruns is clipped through its last line.
 */
private fun lineHeight(textSize: Int, scale: Float): Dp = (textSize * 1.38f * scale).dp

private fun figuresHeight(t: Type, scale: Float) =
    lineHeight(t.label, scale) + lineHeight(t.figure, scale)

private fun fullHeight(width: Dp, scale: Float) =
    PadV * 2 + figuresHeight(startType(width), scale)

private fun oneLineHeight(scale: Float) = PadVOneLine * 2 + lineHeight(OneLineSp, scale)

private fun spendHeight(scale: Float) =
    SpendGap + BarHeight + LegendGap + lineHeight(LabelSp, scale)

private fun statusHeight(scale: Float) = StatusGap + lineHeight(LabelSp, scale)

private fun recentRowHeight(scale: Float) = lineHeight(RecentSp, scale) + RowPadding * 2

/**
 * One breakpoint for each width class wherever the layout gains something: the
 * figures; the figures and the status line, for a widget too short for
 * spending by category; the figures and spending; both; then each recent
 * transaction, up to three on a narrow widget and four on a wide one. One more,
 * the smallest, covers widgets too short for the figures, and is what the host
 * falls back to when nothing fits. Sixteen in all, the most a host accepts.
 */
private fun breakpoints(scale: Float): Set<DpSize> {
    val sizes = mutableSetOf(breakpoint(OneLineWidth, oneLineHeight(scale)))
    for (width in listOf(NarrowWidth, WideWidth)) {
        val figures = fullHeight(width, scale)
        sizes += breakpoint(width, figures)
        sizes += breakpoint(width, figures + statusHeight(scale))
        var height = figures + spendHeight(scale)
        sizes += breakpoint(width, height)
        height += statusHeight(scale)
        sizes += breakpoint(width, height)
        height += RecentGap
        repeat(if (width == WideWidth) MaxRows else MaxRows - 1) {
            height += recentRowHeight(scale)
            sizes += breakpoint(width, height)
        }
    }
    return sizes
}

/** Rounded up to a whole dp, so every section a breakpoint was made for fits. */
private fun breakpoint(width: Dp, height: Dp) = DpSize(width, ceil(height.value).dp)

private var cachedSizes: Pair<Float, SizeMode>? = null

/** The breakpoints for the current font size, rebuilt only when it changes. */
private fun responsiveSizes(scale: Float): SizeMode {
    cachedSizes?.let { (cachedScale, mode) -> if (cachedScale == scale) return mode }
    return SizeMode.Responsive(breakpoints(scale)).also { cachedSizes = scale to it }
}

private val PadH = 16.dp
private val PadV = 14.dp
private val PadVOneLine = 8.dp
private val FiguresGap = 12.dp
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
private val Epsilon = 0.01.dp // float error in the sums, never extra room
private const val MaxRows = 4 // a narrow widget gets one fewer, for sixteen breakpoints
private const val LabelSp = 12
private const val OneLineSp = 16
private const val RecentSp = 13
private const val GlyphEm = 0.55f

private val OneLineWidth = 200.dp
private val NarrowWidth = 240.dp // just under the widget's 250dp minimum
private val WideWidth = 330.dp
