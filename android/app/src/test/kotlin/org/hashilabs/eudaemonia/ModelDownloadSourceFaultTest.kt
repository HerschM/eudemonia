package org.hashilabs.eudaemonia

import android.app.DownloadManager
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ModelDownloadSourceFaultTest {

    @Test
    fun theSourcesFaultsMoveToTheNextAddress() {
        val reasons = listOf(
            DownloadManager.ERROR_HTTP_DATA_ERROR,
            DownloadManager.ERROR_UNHANDLED_HTTP_CODE,
            DownloadManager.ERROR_TOO_MANY_REDIRECTS,
            DownloadManager.ERROR_CANNOT_RESUME
        )
        for (reason in reasons) {
            assertTrue("reason $reason", ModelDownloadSourceFault.isSourceFault(reason))
        }
    }

    @Test
    fun everyHttpStatusFrom400To599IsTheSourcesFault() {
        for (status in listOf(400, 401, 403, 404, 416, 429, 487, 500, 502, 503, 599)) {
            assertTrue("status $status", ModelDownloadSourceFault.isSourceFault(status))
        }
    }

    @Test
    fun theDevicesFaultsAndTheUsersCancelDoNotMoveOn() {
        val reasons = listOf(
            DownloadManager.ERROR_INSUFFICIENT_SPACE,
            DownloadManager.ERROR_DEVICE_NOT_FOUND,
            DownloadManager.ERROR_FILE_ERROR,
            DownloadManager.ERROR_FILE_ALREADY_EXISTS,
            // Android's own endings, a cancel from its download notification among them.
            DownloadManager.ERROR_UNKNOWN
        )
        for (reason in reasons) {
            assertFalse("reason $reason", ModelDownloadSourceFault.isSourceFault(reason))
        }
    }

    @Test
    fun codesOutsideTheKnownRangesDoNotMoveOn() {
        // 399 and 600 are the edges just outside the HTTP error range; 0 is "no reason".
        for (code in listOf(Int.MIN_VALUE, -1, 0, 1, 100, 200, 302, 399, 600, 999, 1003, 1010, Int.MAX_VALUE)) {
            assertFalse("code $code", ModelDownloadSourceFault.isSourceFault(code))
        }
    }
}
