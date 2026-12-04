package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CaptureWidgetRenderStateTest {

    private val idle = CaptureState(isRecording = false, startedAtMs = null)

    @Test
    fun idleWithPermissionStartsCapture() {
        val render = CaptureWidgetRenderState.from(idle, hasMicPermission = true, nowWallMs = 0, nowElapsedMs = 0)

        assertEquals("Capture a thought", render.title)
        assertEquals("Tap to record", render.subtitle)
        // user decision 2026-12-04: no filler text in the narrow layouts, so the one-word compact label is gone.
        assertEquals("Record a thought", render.contentDescription)
        assertEquals(CaptureWidgetRenderState.Icon.MIC, render.icon)
        assertEquals(CaptureWidgetRenderState.ClickTarget.START_CAPTURE, render.clickTarget)
        assertFalse(render.isRecording)
        assertNull(render.chronometerBase)
        assertNull(render.chronometerFormat)
    }

    @Test
    fun recordingStopsCaptureAndRunsChronometerFromStartTime() {
        val startedAt = 1_700_000_000_000L
        val recording = CaptureState(isRecording = true, startedAtMs = startedAt)

        val render = CaptureWidgetRenderState.from(
            recording,
            hasMicPermission = true,
            nowWallMs = startedAt + 5_000,
            nowElapsedMs = 90_000,
        )

        assertEquals("Recording", render.title)
        assertEquals("Tap to stop and save", render.subtitle)
        // user decision 2026-12-04: no compact label any more (no filler text in the narrow layouts).
        assertEquals("Stop and save the recording", render.contentDescription)
        assertEquals("Recording %s / 5:00", render.chronometerFormat)
        assertEquals(CaptureWidgetRenderState.Icon.STOP, render.icon)
        assertEquals(CaptureWidgetRenderState.ClickTarget.STOP_CAPTURE, render.clickTarget)
        assertTrue(render.isRecording)
        // Started 5 s ago in wall time, so the chronometer base is 5 s before "now" in elapsed time.
        assertEquals(85_000L, render.chronometerBase)
    }

    @Test
    fun startTimeInTheFutureNeverShowsNegativeElapsedTime() {
        val recording = CaptureState(isRecording = true, startedAtMs = 10_000)

        val render = CaptureWidgetRenderState.from(recording, true, nowWallMs = 9_000, nowElapsedMs = 50_000)

        assertEquals(50_000L, render.chronometerBase)
    }

    @Test
    fun idleWithoutPermissionOpensTheApp() {
        val render = CaptureWidgetRenderState.from(idle, hasMicPermission = false, nowWallMs = 0, nowElapsedMs = 0)

        assertEquals("Capture a thought", render.title)
        assertEquals("Open the app to allow the microphone", render.subtitle)
        // user decision 2026-12-04: no compact label any more (no filler text in the narrow layouts).
        assertEquals("Record a thought", render.contentDescription)
        assertEquals(CaptureWidgetRenderState.Icon.MIC, render.icon)
        assertEquals(CaptureWidgetRenderState.ClickTarget.OPEN_APP, render.clickTarget)
    }

    @Test
    fun layoutIsPairBelowTheFullWidthThresholdAndFullFromIt() {
        val threshold = CaptureWidgetRenderState.FULL_MIN_WIDTH_DP

        assertEquals(180, threshold)
        // user decision 2026-12-04: the layout below the full one is the PAIR of round buttons (was COMPACT).
        assertEquals(CaptureWidgetRenderState.LayoutSize.PAIR, sizeFor(threshold - 1))
        assertEquals(CaptureWidgetRenderState.LayoutSize.FULL, sizeFor(threshold))
        assertEquals(CaptureWidgetRenderState.LayoutSize.FULL, sizeFor(threshold + 70))
    }

    @Test
    fun layoutIsSingleBelowThePairThresholdAndPairFromIt() {
        assertEquals(110, CaptureWidgetRenderState.PAIR_MIN_WIDTH_DP)
        assertEquals(40, CaptureWidgetRenderState.SINGLE_MIN_WIDTH_DP)
        assertEquals(CaptureWidgetRenderState.LayoutSize.SINGLE, sizeFor(39))
        assertEquals(CaptureWidgetRenderState.LayoutSize.SINGLE, sizeFor(40))
        assertEquals(CaptureWidgetRenderState.LayoutSize.SINGLE, sizeFor(109))
        assertEquals(CaptureWidgetRenderState.LayoutSize.PAIR, sizeFor(110))
        assertEquals(CaptureWidgetRenderState.LayoutSize.PAIR, sizeFor(179))
    }

    @Test
    fun theSizeRuleIsTheSameForEveryKind() {
        for (kind in CaptureWidgetRenderState.Kind.values()) {
            assertEquals(CaptureWidgetRenderState.LayoutSize.SINGLE, CaptureWidgetRenderState.layoutSizeFor(109, kind))
            assertEquals(CaptureWidgetRenderState.LayoutSize.PAIR, CaptureWidgetRenderState.layoutSizeFor(110, kind))
            assertEquals(CaptureWidgetRenderState.LayoutSize.PAIR, CaptureWidgetRenderState.layoutSizeFor(179, kind))
            assertEquals(CaptureWidgetRenderState.LayoutSize.FULL, CaptureWidgetRenderState.layoutSizeFor(180, kind))
            assertEquals(CaptureWidgetRenderState.LayoutSize.FULL, CaptureWidgetRenderState.layoutSizeFor(250, kind))
        }
    }

    @Test
    fun twoCellWidgetIsAPairAndFourCellWidgetIsFull() {
        // Typical launcher widths: ~110dp for two cells, ~250dp for four.
        // user decision 2026-12-04: the two-cell widget shows microphone and pen, not microphone and a word (was COMPACT).
        assertEquals(CaptureWidgetRenderState.LayoutSize.PAIR, sizeFor(110))
        assertEquals(CaptureWidgetRenderState.LayoutSize.FULL, sizeFor(250))
    }

    @Test
    fun unknownWidthFallsBackToTheDefaultSizeOfTheKind() {
        // user decision 2026-12-04: the fallback is the kind's default size, no longer always the full layout.
        assertEquals(CaptureWidgetRenderState.LayoutSize.PAIR, sizeFor(null))
        assertEquals(CaptureWidgetRenderState.LayoutSize.PAIR, sizeFor(0))
        for (kind in listOf(CaptureWidgetRenderState.Kind.RECORD, CaptureWidgetRenderState.Kind.WRITE)) {
            assertEquals(CaptureWidgetRenderState.LayoutSize.SINGLE, CaptureWidgetRenderState.layoutSizeFor(null, kind))
            assertEquals(CaptureWidgetRenderState.LayoutSize.SINGLE, CaptureWidgetRenderState.layoutSizeFor(0, kind))
        }
        assertEquals(CaptureWidgetRenderState.LayoutSize.PAIR, CaptureWidgetRenderState.layoutSizeFor(null, CaptureWidgetRenderState.Kind.BOTH))
    }

    @Test
    fun idleFullWidgetShowsThePenBesideTheMicrophone() {
        val render = CaptureWidgetRenderState.from(idle, hasMicPermission = true, nowWallMs = 0, nowElapsedMs = 0)

        assertTrue(render.showsWriteButton(CaptureWidgetRenderState.LayoutSize.FULL))
        assertEquals("Write a thought", CaptureWidgetRenderState.WRITE_CONTENT_DESCRIPTION)
    }

    @Test
    fun penNeedsNoMicrophonePermission() {
        val render = CaptureWidgetRenderState.from(idle, hasMicPermission = false, nowWallMs = 0, nowElapsedMs = 0)

        assertTrue(render.showsWriteButton(CaptureWidgetRenderState.LayoutSize.FULL))
    }

    @Test
    fun singleButtonSizeHasNoSecondTargetAndPairAndFullHaveThePen() {
        val render = CaptureWidgetRenderState.from(idle, hasMicPermission = true, nowWallMs = 0, nowElapsedMs = 0)

        assertFalse(render.showsWriteButton(sizeFor(109)))
        // user decision 2026-12-04: the two-cell widget (110 to 179dp) now has the pen too (was microphone only).
        assertTrue(render.showsWriteButton(sizeFor(110)))
        assertTrue(render.showsWriteButton(sizeFor(179)))
        assertTrue(render.showsWriteButton(sizeFor(180)))
        assertTrue(render.showsWriteButton(sizeFor(250)))
    }

    @Test
    fun recordingShowsNoPenAtAnySize() {
        val recording = CaptureState(isRecording = true, startedAtMs = 1_000L)
        val render = CaptureWidgetRenderState.from(recording, hasMicPermission = true, nowWallMs = 2_000, nowElapsedMs = 9_000)

        assertFalse(render.showsWriteButton(CaptureWidgetRenderState.LayoutSize.FULL))
        assertFalse(render.showsWriteButton(CaptureWidgetRenderState.LayoutSize.PAIR))
        assertFalse(render.showsWriteButton(CaptureWidgetRenderState.LayoutSize.SINGLE))
    }

    @Test
    fun theFullLayoutHasRoomForTwoTouchTargets() {
        // The full layout's narrowest width fits the 50dp microphone and the 48dp pen with its
        // padding and margins (7 + 50 + 12 + 9 + 48 + 7 = 133dp) and still leaves room for text.
        assertTrue(CaptureWidgetRenderState.FULL_MIN_WIDTH_DP >= 133 + 40)
    }

    @Test
    fun smallestResizableWidthIsOneCellForTheOneButtonWidgetsAndTwoForTheBothWidget() {
        // user decision 2026-12-04: the Record and Write widgets are one cell wide (was: every widget two cells).
        assertEquals(110, CaptureWidgetRenderState.minWidthDpFor(CaptureWidgetRenderState.Kind.BOTH))
        assertEquals(40, CaptureWidgetRenderState.minWidthDpFor(CaptureWidgetRenderState.Kind.RECORD))
        assertEquals(40, CaptureWidgetRenderState.minWidthDpFor(CaptureWidgetRenderState.Kind.WRITE))
        assertTrue(CaptureWidgetRenderState.SINGLE_MIN_WIDTH_DP < CaptureWidgetRenderState.PAIR_MIN_WIDTH_DP)
        assertTrue(CaptureWidgetRenderState.PAIR_MIN_WIDTH_DP < CaptureWidgetRenderState.FULL_MIN_WIDTH_DP)
    }

    @Test
    fun thresholdsAreTheLauncherCellWidths() {
        // A launcher reports 70 * cells - 30 dp for a widget that is `cells` wide.
        assertEquals(70 * 1 - 30, CaptureWidgetRenderState.SINGLE_MIN_WIDTH_DP)
        assertEquals(70 * 2 - 30, CaptureWidgetRenderState.PAIR_MIN_WIDTH_DP)
        assertEquals(70 * 3 - 30, CaptureWidgetRenderState.FULL_MIN_WIDTH_DP)
    }

    // --- Kinds, sizes and what each button shows and does (user decision 2026-12-04) ---

    private val recording = CaptureState(isRecording = true, startedAtMs = 1_000L)

    private fun renderOf(
        kind: CaptureWidgetRenderState.Kind,
        recordingNow: Boolean = false,
        hasMic: Boolean = true,
    ): CaptureWidgetRenderState = CaptureWidgetRenderState.from(
        if (recordingNow) recording else idle,
        hasMicPermission = hasMic,
        nowWallMs = 2_000,
        nowElapsedMs = 9_000,
        kind = kind,
    )

    private val allKinds = CaptureWidgetRenderState.Kind.values().toList()
    private val allSizes = CaptureWidgetRenderState.LayoutSize.values().toList()

    @Test
    fun defaultSizeIsOneCellForRecordAndWriteAndTwoCellsForBoth() {
        assertEquals(CaptureWidgetRenderState.LayoutSize.SINGLE, CaptureWidgetRenderState.defaultSizeFor(CaptureWidgetRenderState.Kind.RECORD))
        assertEquals(CaptureWidgetRenderState.LayoutSize.SINGLE, CaptureWidgetRenderState.defaultSizeFor(CaptureWidgetRenderState.Kind.WRITE))
        assertEquals(CaptureWidgetRenderState.LayoutSize.PAIR, CaptureWidgetRenderState.defaultSizeFor(CaptureWidgetRenderState.Kind.BOTH))
    }

    @Test
    fun idleSingleButtonIsTheMicrophoneForRecordAndBothAndThePenForWrite() {
        val single = CaptureWidgetRenderState.LayoutSize.SINGLE
        for (kind in listOf(CaptureWidgetRenderState.Kind.RECORD, CaptureWidgetRenderState.Kind.BOTH)) {
            val render = renderOf(kind)
            assertEquals(CaptureWidgetRenderState.Icon.MIC, render.primaryIcon(single))
            assertEquals(CaptureWidgetRenderState.ClickTarget.START_CAPTURE, render.primaryClickTarget(single))
            assertEquals("Record a thought", render.primaryContentDescription(single))
            assertEquals(CaptureWidgetRenderState.ClickTarget.START_CAPTURE, render.cardClickTarget(single))
        }
        val write = renderOf(CaptureWidgetRenderState.Kind.WRITE)
        assertEquals(CaptureWidgetRenderState.Icon.PEN, write.primaryIcon(single))
        assertEquals(CaptureWidgetRenderState.ClickTarget.WRITE_NOTE, write.primaryClickTarget(single))
        assertEquals("Write a thought", write.primaryContentDescription(single))
        assertEquals(CaptureWidgetRenderState.ClickTarget.WRITE_NOTE, write.cardClickTarget(single))
    }

    @Test
    fun recordingSingleButtonIsTheStopSymbolForEveryKindIncludingWrite() {
        val single = CaptureWidgetRenderState.LayoutSize.SINGLE
        for (kind in allKinds) {
            val render = renderOf(kind, recordingNow = true)
            assertEquals(CaptureWidgetRenderState.Icon.STOP, render.primaryIcon(single))
            assertEquals(CaptureWidgetRenderState.ClickTarget.STOP_CAPTURE, render.primaryClickTarget(single))
            assertEquals("Stop and save the recording", render.primaryContentDescription(single))
            assertEquals(CaptureWidgetRenderState.ClickTarget.STOP_CAPTURE, render.cardClickTarget(single))
        }
    }

    @Test
    fun pairAndFullKeepTheMicrophoneThenThePenForEveryKind() {
        for (kind in allKinds) {
            val render = renderOf(kind)
            for (size in listOf(CaptureWidgetRenderState.LayoutSize.PAIR, CaptureWidgetRenderState.LayoutSize.FULL)) {
                assertEquals(CaptureWidgetRenderState.Icon.MIC, render.primaryIcon(size))
                assertEquals(CaptureWidgetRenderState.ClickTarget.START_CAPTURE, render.primaryClickTarget(size))
                assertTrue(render.showsWriteButton(size))
            }
        }
    }

    @Test
    fun recordingShowsNoPenAtAnySizeForAnyKind() {
        for (kind in allKinds) {
            val render = renderOf(kind, recordingNow = true)
            for (size in allSizes) {
                assertFalse("$kind $size", render.showsWriteButton(size))
            }
        }
    }

    @Test
    fun noTextBelowTheFullSizeAndTheTimerOnlyWhereThereIsRoomForIt() {
        for (kind in allKinds) {
            val idleRender = renderOf(kind)
            val recordingRender = renderOf(kind, recordingNow = true)
            for (size in allSizes) {
                assertEquals(size == CaptureWidgetRenderState.LayoutSize.FULL, idleRender.showsText(size))
                assertFalse(idleRender.showsChronometer(size))
            }
            assertFalse(recordingRender.showsChronometer(CaptureWidgetRenderState.LayoutSize.SINGLE))
            assertTrue(recordingRender.showsChronometer(CaptureWidgetRenderState.LayoutSize.PAIR))
            assertTrue(recordingRender.showsChronometer(CaptureWidgetRenderState.LayoutSize.FULL))
            // The paired size shows the bare timer; the full size keeps its "Recording %s / 5:00" line.
            assertNull(recordingRender.chronometerFormatFor(CaptureWidgetRenderState.LayoutSize.PAIR))
            assertEquals(CaptureLimits.RECORDING_CHRONOMETER_FORMAT, recordingRender.chronometerFormatFor(CaptureWidgetRenderState.LayoutSize.FULL))
        }
    }

    @Test
    fun cardIsOneBigTargetInTheFullSizeAndNoTargetInThePair() {
        for (kind in allKinds) {
            val render = renderOf(kind)
            assertEquals(CaptureWidgetRenderState.ClickTarget.START_CAPTURE, render.cardClickTarget(CaptureWidgetRenderState.LayoutSize.FULL))
            // Two round buttons are the targets, so a stray tap beside them never starts a recording.
            assertNull(render.cardClickTarget(CaptureWidgetRenderState.LayoutSize.PAIR))
            assertNull(renderOf(kind, recordingNow = true).cardClickTarget(CaptureWidgetRenderState.LayoutSize.PAIR))
        }
    }

    @Test
    fun withoutMicrophonePermissionTheMicrophoneOpensTheAppButThePenStillWrites() {
        for (kind in allKinds) {
            val render = renderOf(kind, hasMic = false)
            assertEquals(CaptureWidgetRenderState.ClickTarget.OPEN_APP, render.clickTarget)
            for (size in listOf(CaptureWidgetRenderState.LayoutSize.PAIR, CaptureWidgetRenderState.LayoutSize.FULL)) {
                assertEquals(CaptureWidgetRenderState.ClickTarget.OPEN_APP, render.primaryClickTarget(size))
                assertTrue(render.showsWriteButton(size))
            }
        }
        val record = renderOf(CaptureWidgetRenderState.Kind.RECORD, hasMic = false)
        assertEquals(CaptureWidgetRenderState.ClickTarget.OPEN_APP, record.primaryClickTarget(CaptureWidgetRenderState.LayoutSize.SINGLE))
        val write = renderOf(CaptureWidgetRenderState.Kind.WRITE, hasMic = false)
        assertEquals(CaptureWidgetRenderState.ClickTarget.WRITE_NOTE, write.primaryClickTarget(CaptureWidgetRenderState.LayoutSize.SINGLE))
    }

    @Test
    fun theChooserNamesMapToTheWidgetKinds() {
        assertEquals(CaptureWidgetRenderState.Kind.RECORD, CaptureWidgetRenderState.Kind.fromWire("record"))
        assertEquals(CaptureWidgetRenderState.Kind.WRITE, CaptureWidgetRenderState.Kind.fromWire("write"))
        assertEquals(CaptureWidgetRenderState.Kind.BOTH, CaptureWidgetRenderState.Kind.fromWire("both"))
    }

    @Test
    fun aMissingOrUnknownChooserNameIsTheFullWidget() {
        assertEquals(CaptureWidgetRenderState.Kind.BOTH, CaptureWidgetRenderState.Kind.fromWire(null))
        assertEquals(CaptureWidgetRenderState.Kind.BOTH, CaptureWidgetRenderState.Kind.fromWire("sideways"))
    }

    private fun sizeFor(widthDp: Int?) =
        CaptureWidgetRenderState.layoutSizeFor(widthDp, CaptureWidgetRenderState.Kind.BOTH)
}
