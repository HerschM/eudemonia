package org.hashilabs.eudaemonia

/**
 * What a capture widget shows and does for a given [CaptureState], [Kind] and [LayoutSize]; pure so
 * it can be unit-tested. The updater only maps these decisions to views.
 *
 * Which widget the user placed ([Kind]) decides the symbol of its one-button size; the width
 * decides everything else (user decision 2026-12-04: one widget with only the microphone, one with
 * only the pen, one with both, and no filler text until the widget is slid wide).
 */
data class CaptureWidgetRenderState(
    val kind: Kind,
    val isRecording: Boolean,
    /** First line of the full layout; while recording the running chronometer takes its place. */
    val title: String,
    /** Second line of the full layout. */
    val subtitle: String,
    /** Content description of the record / stop button. */
    val contentDescription: String,
    /** Symbol of the record / stop button of the paired and full layouts. */
    val icon: Icon,
    /** What the record / stop button does. */
    val clickTarget: ClickTarget,
    /** `SystemClock.elapsedRealtime()` base for the running chronometer, or null to hide it. */
    val chronometerBase: Long?,
    /** Chronometer format of the full layout (`%s` is the elapsed time); null when idle. */
    val chronometerFormat: String?,
) {
    /** Which of the three home-screen widgets an instance belongs to. */
    enum class Kind {
        RECORD, WRITE, BOTH;

        companion object {
            /**
             * The widget the Settings chooser asked to pin (`record`, `write` or `both`); a missing
             * or unknown value is the full widget (user report 2026-12-04).
             */
            fun fromWire(wire: String?): Kind = when (wire) {
                "record" -> RECORD
                "write" -> WRITE
                else -> BOTH
            }
        }
    }

    enum class Icon { MIC, PEN, STOP }

    /**
     * [SINGLE] is one round button and no text, [PAIR] two round buttons (microphone, pen) and no
     * text, [FULL] the button, title and subtitle (or the timer) and the pen.
     */
    enum class LayoutSize { SINGLE, PAIR, FULL }

    enum class ClickTarget { START_CAPTURE, STOP_CAPTURE, OPEN_APP, WRITE_NOTE }

    /**
     * Whether the pen that opens the native compose window sits beside the microphone. Nothing is
     * written while recording, and the pen needs no microphone permission. The single-button size
     * has no second target: a Write widget's one button is the pen itself, see [primaryIcon].
     */
    fun showsWriteButton(size: LayoutSize): Boolean = !isRecording && size != LayoutSize.SINGLE

    /** Whether the widget is a lone pen: a Write widget with no room for more, and not recording. */
    private fun isLonePen(size: LayoutSize): Boolean =
        kind == Kind.WRITE && size == LayoutSize.SINGLE && !isRecording

    /** Symbol of the main button: the pen of a lone Write widget, otherwise [icon]. */
    fun primaryIcon(size: LayoutSize): Icon = if (isLonePen(size)) Icon.PEN else icon

    /** What the main button does: opens the compose window for a lone pen, otherwise [clickTarget]. */
    fun primaryClickTarget(size: LayoutSize): ClickTarget =
        if (isLonePen(size)) ClickTarget.WRITE_NOTE else clickTarget

    /** Content description of the main button. */
    fun primaryContentDescription(size: LayoutSize): String =
        if (isLonePen(size)) WRITE_CONTENT_DESCRIPTION else contentDescription

    /**
     * What a tap on the card itself does: the main button's action where the card is one big
     * target, nothing in the paired size where the two round buttons are the targets.
     */
    fun cardClickTarget(size: LayoutSize): ClickTarget? = when (size) {
        LayoutSize.SINGLE -> primaryClickTarget(size)
        LayoutSize.PAIR -> null
        LayoutSize.FULL -> clickTarget
    }

    /** Title and subtitle only exist in the full layout. */
    fun showsText(size: LayoutSize): Boolean = size == LayoutSize.FULL

    /** The running timer: next to the stop button where there is room, never in the single size. */
    fun showsChronometer(size: LayoutSize): Boolean = chronometerBase != null && size != LayoutSize.SINGLE

    /** The paired layout has room for the bare timer only. */
    fun chronometerFormatFor(size: LayoutSize): String? =
        if (size == LayoutSize.FULL) chronometerFormat else null

    companion object {
        /** Content description of the pen. */
        const val WRITE_CONTENT_DESCRIPTION = "Write a thought"

        /** Narrowest width of the one-button widgets (one launcher cell: 70 * 1 - 30). */
        const val SINGLE_MIN_WIDTH_DP = 40

        /** From this width (two launcher cells) the microphone and the pen sit side by side. */
        const val PAIR_MIN_WIDTH_DP = 110

        /**
         * From this width (the launcher's 3-cell width is 180) the title and subtitle fit between
         * the microphone and the pen.
         */
        const val FULL_MIN_WIDTH_DP = 180

        /** The size a widget of [kind] is first placed at (and assumed to have when the host reports none). */
        fun defaultSizeFor(kind: Kind): LayoutSize =
            if (kind == Kind.BOTH) LayoutSize.PAIR else LayoutSize.SINGLE

        /** Narrowest width a widget of [kind] can be resized to; matches its `appwidget-provider` xml. */
        fun minWidthDpFor(kind: Kind): Int =
            if (kind == Kind.BOTH) PAIR_MIN_WIDTH_DP else SINGLE_MIN_WIDTH_DP

        /**
         * Which layout fits a widget [widthDp] wide. An unknown width (a host older than Android 12
         * that reports none, or 0) gets the [defaultSizeFor] that [kind].
         */
        fun layoutSizeFor(widthDp: Int?, kind: Kind): LayoutSize = when {
            widthDp == null || widthDp <= 0 -> defaultSizeFor(kind)
            widthDp >= FULL_MIN_WIDTH_DP -> LayoutSize.FULL
            widthDp >= PAIR_MIN_WIDTH_DP -> LayoutSize.PAIR
            else -> LayoutSize.SINGLE
        }

        /**
         * [nowWallMs] and [nowElapsedMs] are the same instant on the wall clock and on the
         * elapsed-realtime clock, used to convert the wall-clock start into a chronometer base.
         * Without the microphone permission an idle tap on the microphone opens the app so it can
         * ask for it.
         */
        fun from(
            state: CaptureState,
            hasMicPermission: Boolean,
            nowWallMs: Long,
            nowElapsedMs: Long,
            kind: Kind = Kind.BOTH,
        ): CaptureWidgetRenderState {
            val startedAtMs = state.startedAtMs
            if (state.isRecording && startedAtMs != null) {
                val elapsedSinceStart = (nowWallMs - startedAtMs).coerceAtLeast(0)
                return CaptureWidgetRenderState(
                    kind = kind,
                    isRecording = true,
                    title = "Recording",
                    subtitle = "Tap to stop and save",
                    contentDescription = "Stop and save the recording",
                    icon = Icon.STOP,
                    clickTarget = ClickTarget.STOP_CAPTURE,
                    chronometerBase = nowElapsedMs - elapsedSinceStart,
                    chronometerFormat = CaptureLimits.RECORDING_CHRONOMETER_FORMAT,
                )
            }
            return CaptureWidgetRenderState(
                kind = kind,
                isRecording = false,
                title = "Capture a thought",
                subtitle = if (hasMicPermission) "Tap to record" else "Open the app to allow the microphone",
                contentDescription = "Record a thought",
                icon = Icon.MIC,
                clickTarget = if (hasMicPermission) ClickTarget.START_CAPTURE else ClickTarget.OPEN_APP,
                chronometerBase = null,
                chronometerFormat = null,
            )
        }
    }
}
