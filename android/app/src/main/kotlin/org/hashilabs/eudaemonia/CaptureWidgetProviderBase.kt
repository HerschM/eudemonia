package org.hashilabs.eudaemonia

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle

/**
 * What the three home-screen widgets share: each is its own entry in the launcher's picker (its own
 * provider class) but renders through [CaptureWidgetUpdater] for its [kind].
 */
abstract class CaptureWidgetProviderBase(private val kind: CaptureWidgetRenderState.Kind) : AppWidgetProvider() {

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        // Creating the core also registers the updater, so later state changes reach the widget.
        CaptureWidgetUpdater.render(context, appWidgetManager, appWidgetIds, CaptureCore.get(context).state, kind)
    }

    /** Below Android 12 the layout is chosen from the instance's size, so re-render when it is resized. */
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle?,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        CaptureWidgetUpdater.render(context, appWidgetManager, intArrayOf(appWidgetId), CaptureCore.get(context).state, kind)
    }
}
