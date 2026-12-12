package org.hashilabs.eudaemonia

import android.app.DownloadManager

/**
 * Whether a failed transfer says the address it came from is at fault, so the next address of
 * the file is worth trying (Round 8, decision 16). A full disk, a missing or unwritable storage
 * and a cancel are the same at any address, so those are never the source's fault. Nor is
 * `ERROR_UNKNOWN`: Android reports several of its own endings under it, a cancel from the system's
 * download notification among them, and moving on would undo what the user asked for.
 */
object ModelDownloadSourceFault {

    /** [reason] is the `COLUMN_REASON` of a `STATUS_FAILED` row: an `ERROR_*` code or an HTTP status. */
    fun isSourceFault(reason: Int): Boolean = when (reason) {
        DownloadManager.ERROR_HTTP_DATA_ERROR,
        DownloadManager.ERROR_UNHANDLED_HTTP_CODE,
        DownloadManager.ERROR_TOO_MANY_REDIRECTS,
        DownloadManager.ERROR_CANNOT_RESUME -> true
        in HTTP_CLIENT_ERROR_FIRST..HTTP_SERVER_ERROR_LAST -> true
        else -> false
    }

    private const val HTTP_CLIENT_ERROR_FIRST = 400
    private const val HTTP_SERVER_ERROR_LAST = 599
}
