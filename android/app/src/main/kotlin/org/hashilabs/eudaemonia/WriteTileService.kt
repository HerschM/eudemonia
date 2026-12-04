package org.hashilabs.eudaemonia

import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.util.Log

/**
 * Quick Settings tile "Write": one swipe and one tap opens the compose window ([WriteNoteActivity])
 * and closes the panel. Unlike the "Record" tile ([CaptureTileService]) it is not a toggle: it has no
 * on/off state and never touches the capture service, so it always shows as off.
 */
class WriteTileService : TileService() {

    companion object {
        private const val TAG = "WriteTile"

        // Distinct from the notification's (0-4) and the widgets' (101-104) request codes.
        private const val REQUEST_WRITE_NOTE = 201
    }

    override fun onStartListening() {
        super.onStartListening()
        val tile = qsTile ?: return
        tile.state = Tile.STATE_INACTIVE
        tile.label = getString(R.string.write_tile_label)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) tile.subtitle = "Tap to write"
        tile.contentDescription = getString(R.string.capture_write_description)
        tile.updateTile()
    }

    override fun onClick() {
        super.onClick()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                // Android 14+: an activity PendingIntent, straight from the tap (AGENTS.md 4.B).
                startActivityAndCollapse(WriteNoteActivity.pendingIntent(this, REQUEST_WRITE_NOTE))
            } else {
                @Suppress("DEPRECATION")
                startActivityAndCollapse(
                    Intent(this, WriteNoteActivity::class.java).apply { flags = Intent.FLAG_ACTIVITY_NEW_TASK }
                )
            }
        } catch (e: Exception) {
            Log.e(TAG, "Unable to open the compose window from the tile: ${e.message}")
        }
    }
}
