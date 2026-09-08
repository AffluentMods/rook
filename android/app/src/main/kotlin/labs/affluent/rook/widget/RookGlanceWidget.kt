package labs.affluent.rook.widget

import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.unit.ColorProvider
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import labs.affluent.rook.MainActivity
import org.json.JSONArray

/**
 * The Rook home-screen widget. Renders entirely from the snapshot the app writes
 * through home_widget (a plain SharedPreferences file), so it works with the app
 * force stopped and no network. It grows with size: the figure and status marks
 * always; recent transactions at 4x2; the category ramp and month total at 5x2.
 */
class RookGlanceWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val prefs = context.getSharedPreferences(
                "HomeWidgetPreferences", Context.MODE_PRIVATE)
            Content(context, prefs)
        }
    }

    @Composable
    private fun Content(context: Context, prefs: android.content.SharedPreferences) {
        val size = LocalSize.current
        val netWorth = prefs.getString("net_worth", null) ?: "—"
        val monthSpend = prefs.getString("month_spend", null)
        val markStates = parseStrings(prefs.getString("account_marks", null))
        val recent = parseRecent(prefs.getString("recent", null))
        val ramp = parseInts(prefs.getString("ramp", null))

        val showRecent = size.height >= 110.dp
        val showRamp = size.width >= 300.dp

        Box(
            modifier = GlanceModifier
                .fillMaxSize()
                .background(ColorProvider(RookWidgetTokens.background()))
                .padding(horizontal = 15.dp, vertical = 13.dp)
                .clickable(actionStartActivity(
                    Intent(context, MainActivity::class.java))),
        ) {
            Column(modifier = GlanceModifier.fillMaxSize()) {
                Row(modifier = GlanceModifier.fillMaxWidth()) {
                    Column(modifier = GlanceModifier.defaultWeight()) {
                        Text(
                            "net worth",
                            style = TextStyle(
                                color = ColorProvider(RookWidgetTokens.text3),
                                fontSize = 10.sp,
                            ),
                        )
                        Text(
                            netWorth,
                            style = TextStyle(
                                color = ColorProvider(RookWidgetTokens.bone),
                                fontSize = 25.sp,
                                fontWeight = FontWeight.Medium,
                            ),
                        )
                    }
                    if (showRamp && monthSpend != null) {
                        Column(horizontalAlignment = Alignment.End) {
                            Text(
                                "this month",
                                style = TextStyle(
                                    color = ColorProvider(RookWidgetTokens.text3),
                                    fontSize = 10.sp,
                                ),
                            )
                            Text(
                                monthSpend,
                                style = TextStyle(
                                    color = ColorProvider(RookWidgetTokens.text2),
                                    fontSize = 15.sp,
                                ),
                            )
                        }
                    }
                }
                Spacer(GlanceModifier.height(9.dp))
                Marks(markStates)
                if (showRamp && ramp.isNotEmpty()) {
                    Spacer(GlanceModifier.height(10.dp))
                    Ramp(ramp)
                }
                if (showRecent && recent.isNotEmpty()) {
                    Spacer(GlanceModifier.height(9.dp))
                    val count = if (showRamp) 2 else 3
                    recent.take(count).forEach { RecentRow(it) }
                }
            }
        }
    }

    @Composable
    private fun Marks(states: List<String>) {
        Row {
            states.forEach { state ->
                Box(
                    modifier = GlanceModifier
                        .height(14.dp)
                        .width(3.dp)
                        .background(ColorProvider(RookWidgetTokens.markColor(state))),
                ) {}
                Spacer(GlanceModifier.width(5.dp))
            }
        }
    }

    @Composable
    private fun Ramp(weights: List<Int>) {
        Row(modifier = GlanceModifier.fillMaxWidth().height(5.dp)) {
            weights.take(5).forEachIndexed { i, _ ->
                Box(
                    modifier = GlanceModifier
                        .defaultWeight()
                        .height(5.dp)
                        .background(ColorProvider(
                            RookWidgetTokens.ramp[i % RookWidgetTokens.ramp.size])),
                ) {}
            }
        }
    }

    @Composable
    private fun RecentRow(entry: Pair<String, String>) {
        Row(modifier = GlanceModifier.fillMaxWidth().padding(vertical = 3.dp)) {
            Text(
                entry.first,
                style = TextStyle(
                    color = ColorProvider(RookWidgetTokens.text2),
                    fontSize = 12.sp,
                ),
                modifier = GlanceModifier.defaultWeight(),
            )
            Text(
                entry.second,
                style = TextStyle(
                    color = ColorProvider(RookWidgetTokens.bone),
                    fontSize = 12.sp,
                ),
            )
        }
    }

    private fun parseStrings(json: String?): List<String> {
        if (json == null) return emptyList()
        return try {
            val arr = JSONArray(json)
            (0 until arr.length()).map { arr.getString(it) }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun parseInts(json: String?): List<Int> {
        if (json == null) return emptyList()
        return try {
            val arr = JSONArray(json)
            (0 until arr.length()).map { arr.getInt(it) }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun parseRecent(json: String?): List<Pair<String, String>> {
        if (json == null) return emptyList()
        return try {
            val arr = JSONArray(json)
            (0 until arr.length()).map {
                val o = arr.getJSONObject(it)
                o.getString("merchant") to o.getString("amount")
            }
        } catch (_: Exception) {
            emptyList()
        }
    }
}
