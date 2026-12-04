package org.hashilabs.eudaemonia

import android.Manifest
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.SystemClock
import android.util.Log
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import androidx.annotation.RequiresApi

/**
 * Re-renders every capture widget instance (Record & write, Record and Write) whenever the capture
 * state changes. It only maps the decisions of [CaptureWidgetRenderState] to views.
 */
class CaptureWidgetUpdater(private val context: Context) : CaptureListener {

    companion object {
        // Distinct from the notification's request codes (0-4) and the Write tile's.
        private const val REQUEST_START_CAPTURE = 101
        private const val REQUEST_STOP_CAPTURE = 102
        private const val REQUEST_OPEN_APP = 103
        private const val REQUEST_WRITE_NOTE = 104

        /** Height the responsive layouts are offered at; every size fits any widget that is one row high. */
        private const val RESPONSIVE_HEIGHT_DP = 40f

        private val providers = mapOf(
            CaptureWidgetRenderState.Kind.BOTH to CaptureWidgetProvider::class.java,
            CaptureWidgetRenderState.Kind.RECORD to RecordWidgetProvider::class.java,
            CaptureWidgetRenderState.Kind.WRITE to WriteWidgetProvider::class.java,
        )

        fun renderAll(context: Context, state: CaptureState) {
            val manager = try {
                AppWidgetManager.getInstance(context)
            } catch (e: Exception) {
                Log.w("CaptureWidget", "Unable to update capture widgets: ${e.message}")
                null
            } ?: return
            for ((kind, providerClass) in providers) {
                try {
                    val ids = manager.getAppWidgetIds(ComponentName(context, providerClass))
                    if (ids == null || ids.isEmpty()) continue
                    render(context, manager, ids, state, kind)
                } catch (e: Exception) {
                    Log.w("CaptureWidget", "Unable to update the $kind capture widgets: ${e.message}")
                }
            }
        }

        fun render(
            context: Context,
            manager: AppWidgetManager,
            ids: IntArray,
            state: CaptureState,
            kind: CaptureWidgetRenderState.Kind,
        ) {
            val hasMic = context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                PackageManager.PERMISSION_GRANTED
            val render = CaptureWidgetRenderState.from(
                state,
                hasMicPermission = hasMic,
                nowWallMs = System.currentTimeMillis(),
                nowElapsedMs = SystemClock.elapsedRealtime(),
                kind = kind,
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // Android 12+: the launcher picks the layout that fits each instance's size.
                manager.updateAppWidget(ids, responsiveViews(context, render))
            } else {
                for (id in ids) {
                    val widthDp = manager.getAppWidgetOptions(id)
                        ?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
                    manager.updateAppWidget(
                        id,
                        buildViews(context, render, CaptureWidgetRenderState.layoutSizeFor(widthDp, kind))
                    )
                }
            }
        }

        @RequiresApi(Build.VERSION_CODES.S)
        private fun responsiveViews(context: Context, render: CaptureWidgetRenderState): RemoteViews =
            RemoteViews(
                mapOf(
                    SizeF(CaptureWidgetRenderState.SINGLE_MIN_WIDTH_DP.toFloat(), RESPONSIVE_HEIGHT_DP) to
                        buildViews(context, render, CaptureWidgetRenderState.LayoutSize.SINGLE),
                    SizeF(CaptureWidgetRenderState.PAIR_MIN_WIDTH_DP.toFloat(), RESPONSIVE_HEIGHT_DP) to
                        buildViews(context, render, CaptureWidgetRenderState.LayoutSize.PAIR),
                    SizeF(CaptureWidgetRenderState.FULL_MIN_WIDTH_DP.toFloat(), RESPONSIVE_HEIGHT_DP) to
                        buildViews(context, render, CaptureWidgetRenderState.LayoutSize.FULL),
                )
            )

        private fun layoutFor(size: CaptureWidgetRenderState.LayoutSize): Int = when (size) {
            CaptureWidgetRenderState.LayoutSize.SINGLE -> R.layout.capture_widget_single
            CaptureWidgetRenderState.LayoutSize.PAIR -> R.layout.capture_widget_pair
            CaptureWidgetRenderState.LayoutSize.FULL -> R.layout.capture_widget
        }

        private fun buildViews(
            context: Context,
            render: CaptureWidgetRenderState,
            size: CaptureWidgetRenderState.LayoutSize,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, layoutFor(size))
            views.setInt(
                android.R.id.background,
                "setBackgroundResource",
                if (render.isRecording) R.drawable.capture_widget_bg_recording else R.drawable.capture_widget_bg_idle
            )
            val icon = render.primaryIcon(size)
            views.setInt(
                R.id.capture_widget_button,
                "setBackgroundResource",
                when (icon) {
                    CaptureWidgetRenderState.Icon.STOP -> R.drawable.capture_widget_button_recording
                    CaptureWidgetRenderState.Icon.PEN -> R.drawable.capture_widget_write_button
                    CaptureWidgetRenderState.Icon.MIC -> R.drawable.capture_widget_button_idle
                }
            )
            views.setImageViewResource(
                R.id.capture_widget_icon,
                when (icon) {
                    CaptureWidgetRenderState.Icon.MIC -> R.drawable.ic_capture_mic
                    CaptureWidgetRenderState.Icon.PEN -> R.drawable.ic_capture_pen
                    CaptureWidgetRenderState.Icon.STOP -> R.drawable.ic_capture_stop
                }
            )

            // The main button's action goes on the whole card where the card is one big target, and on
            // the round button alone in the paired size (a stray tap beside two buttons does nothing).
            val primaryIntent = clickIntent(context, render.primaryClickTarget(size))
            val description = render.primaryContentDescription(size)
            if (render.cardClickTarget(size) != null) {
                views.setContentDescription(android.R.id.background, description)
                views.setOnClickPendingIntent(android.R.id.background, primaryIntent)
            } else {
                views.setContentDescription(R.id.capture_widget_button, description)
                views.setOnClickPendingIntent(R.id.capture_widget_button, primaryIntent)
            }

            // Only the paired and full layouts have a timer view, and only the full one has the texts.
            if (size != CaptureWidgetRenderState.LayoutSize.SINGLE) {
                val showsText = render.showsText(size)
                if (showsText) {
                    views.setTextViewText(R.id.capture_widget_label, render.title)
                    views.setTextViewText(R.id.capture_widget_subtitle, render.subtitle)
                }
                val base = render.chronometerBase
                if (render.showsChronometer(size) && base != null) {
                    views.setChronometer(R.id.capture_widget_chronometer, base, render.chronometerFormatFor(size), true)
                    views.setViewVisibility(R.id.capture_widget_chronometer, View.VISIBLE)
                    if (showsText) views.setViewVisibility(R.id.capture_widget_label, View.GONE)
                } else {
                    views.setChronometer(R.id.capture_widget_chronometer, SystemClock.elapsedRealtime(), null, false)
                    views.setViewVisibility(R.id.capture_widget_chronometer, View.GONE)
                    if (showsText) views.setViewVisibility(R.id.capture_widget_label, View.VISIBLE)
                }

                if (render.showsWriteButton(size)) {
                    views.setViewVisibility(R.id.capture_widget_write, View.VISIBLE)
                    views.setContentDescription(
                        R.id.capture_widget_write,
                        CaptureWidgetRenderState.WRITE_CONTENT_DESCRIPTION
                    )
                    views.setOnClickPendingIntent(
                        R.id.capture_widget_write,
                        clickIntent(context, CaptureWidgetRenderState.ClickTarget.WRITE_NOTE)
                    )
                } else {
                    views.setViewVisibility(R.id.capture_widget_write, View.GONE)
                }
            }
            return views
        }

        private fun clickIntent(context: Context, target: CaptureWidgetRenderState.ClickTarget): PendingIntent =
            when (target) {
                CaptureWidgetRenderState.ClickTarget.START_CAPTURE -> captureServicePendingIntent(
                    context, ForegroundServiceCoordinator.ACTION_START_CAPTURE, REQUEST_START_CAPTURE
                )
                CaptureWidgetRenderState.ClickTarget.STOP_CAPTURE -> captureServicePendingIntent(
                    context, ForegroundServiceCoordinator.ACTION_STOP_CAPTURE, REQUEST_STOP_CAPTURE
                )
                // An activity PendingIntent straight from the tap, never via a service or receiver (AGENTS.md 4.B).
                CaptureWidgetRenderState.ClickTarget.WRITE_NOTE ->
                    WriteNoteActivity.pendingIntent(context, REQUEST_WRITE_NOTE)
                CaptureWidgetRenderState.ClickTarget.OPEN_APP -> PendingIntent.getActivity(
                    context,
                    REQUEST_OPEN_APP,
                    Intent(context, MainActivity::class.java).apply {
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                    },
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
            }
    }

    override fun onStateChanged(state: CaptureState) {
        renderAll(context, state)
        // The Quick Settings tile mirrors the same state; it is redrawn the next time it is shown.
        CaptureTileService.requestRefresh(context)
    }
}
