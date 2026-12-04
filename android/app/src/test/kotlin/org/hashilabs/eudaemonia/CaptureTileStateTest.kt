package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CaptureTileStateTest {

    @Test
    fun idleTileStartsACapture() {
        val tile = CaptureTileState.from(CaptureState.IDLE)
        assertFalse(tile.active)
        assertEquals("Record", tile.label)
        assertEquals("Tap to record", tile.subtitle)
        assertEquals(ForegroundServiceCoordinator.ACTION_START_CAPTURE, tile.action)
    }

    @Test
    fun recordingTileStopsAndSaves() {
        val tile = CaptureTileState.from(CaptureState(isRecording = true, startedAtMs = 1_000L))
        assertTrue(tile.active)
        assertEquals("Recording", tile.label)
        assertEquals("Tap to stop", tile.subtitle)
        assertEquals(ForegroundServiceCoordinator.ACTION_STOP_CAPTURE, tile.action)
    }

    // User report 2026-12-04: `Keep capture ready in the background` can be switched off for good.
    // Android then refuses the microphone to a service the tile starts, so the tile says so.

    @Test
    fun withKeepReadyOffTheIdleTileIsUnavailableAndSaysWhereToTurnItOn() {
        val tile = CaptureTileState.from(CaptureState.IDLE, keepReady = false)
        assertFalse(tile.available)
        assertFalse(tile.active)
        assertEquals("Record", tile.label)
        assertEquals("Turn on in Eudae", tile.subtitle)
    }

    @Test
    fun aRunningRecordingCanStillBeStoppedFromTheTileWithKeepReadyOff() {
        val tile = CaptureTileState.from(CaptureState(isRecording = true, startedAtMs = 1_000L), keepReady = false)
        assertTrue(tile.available)
        assertTrue(tile.active)
        assertEquals(ForegroundServiceCoordinator.ACTION_STOP_CAPTURE, tile.action)
    }

    @Test
    fun withKeepReadyOnTheTileIsAvailable() {
        assertTrue(CaptureTileState.from(CaptureState.IDLE, keepReady = true).available)
        assertTrue(CaptureTileState.from(CaptureState.IDLE).available)
    }
}
