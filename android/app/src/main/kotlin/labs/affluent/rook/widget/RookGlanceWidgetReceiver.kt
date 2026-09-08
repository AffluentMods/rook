package labs.affluent.rook.widget

import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver

/**
 * Hosts [RookGlanceWidget]. A standard Glance receiver: the app pushes an
 * APPWIDGET_UPDATE (via home_widget's updateWidget) and Glance re-runs the
 * widget's provideGlance against the freshly written snapshot.
 */
class RookGlanceWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = RookGlanceWidget()
}
