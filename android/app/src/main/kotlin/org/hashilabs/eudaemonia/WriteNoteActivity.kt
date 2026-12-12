package org.hashilabs.eudaemonia

import android.app.Activity
import android.app.AlertDialog
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.Bundle
import android.text.Editable
import android.text.TextWatcher
import android.util.Log
import android.view.WindowInsets
import android.view.inputmethod.InputMethodManager
import android.widget.Button
import android.widget.Toast
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import androidx.annotation.RequiresApi

/**
 * The small compose window the notification's and the widget's pen and the Write tile open: a card
 * that comes up together with the keyboard and sits on it ([WriteNoteSheetMotion]), with no Flutter
 * engine behind it. Its colours are neutral and follow the phone's light or dark mode.
 *
 * It runs in a task of its own (see its manifest entry: own task affinity, excluded from recents),
 * so it never brings the main app to the front, and it removes that task when it closes. Nothing
 * typed is lost silently: touching outside does nothing, Back and Cancel ask before discarding
 * text, rotation keeps the window as it is, and text left behind when the window goes to the
 * background is kept as a draft for the next time it opens.
 *
 * It is shown over the lock screen (user decision 2026-12-02; `showWhenLocked` in the manifest), so
 * a thought can be typed without unlocking. There it only takes text in: it shows no stored note,
 * shows no draft that was typed while the phone was unlocked ([WriteNoteDraftRules]), refuses to
 * paste ([WriteNoteEditText]), and never stays open in the background, so text typed while unlocked
 * cannot reappear over the lock screen when the screen comes back on.
 *
 * Save goes through [WrittenNoteSaver]: it commits the text to the [WrittenNoteInbox], confirms it
 * with the native haptic and tells a live Flutter engine through [WrittenNoteEvents]; without an
 * engine Dart picks the note up at its next start or return to the foreground.
 */
class WriteNoteActivity : Activity() {

    companion object {
        private const val TAG = "WriteNoteActivity"
        private const val DRAFT_PREFERENCES = "write_note_draft"
        private const val DRAFT_KEY = "text"
        private const val LOCKED_DRAFT_KEY = "text_locked"

        /**
         * Opens the window straight from a notification or widget tap. It is an activity
         * PendingIntent, never a service or receiver that starts one (AGENTS.md 4.B).
         */
        fun pendingIntent(context: Context, requestCode: Int): PendingIntent =
            PendingIntent.getActivity(
                context,
                requestCode,
                Intent(context, WriteNoteActivity::class.java).apply { flags = Intent.FLAG_ACTIVITY_NEW_TASK },
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
    }

    private lateinit var textField: WriteNoteEditText
    private lateinit var saveButton: Button
    private var discardDialog: AlertDialog? = null
    private var keyboardRequested = false
    private var sheetMotion: WriteNoteSheetMotion? = null

    /** The phone was locked when the window opened: the field started from the lock-screen draft. */
    private var openedLocked = false

    /** The phone has been locked ever since; false from the first moment it is seen unlocked. */
    private var stayedLocked = false

    /** Receives Back under predictive back (Android 13+); null before. */
    private val backCallback: OnBackInvokedCallback? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) createBackCallback() else null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_write_note)
        // The keyboard is asked for at once (windowSoftInputMode in the manifest); the card comes up with it.
        sheetMotion = WriteNoteSheetMotion(
            window,
            findViewById(R.id.write_note_root),
            findViewById(R.id.write_note_sheet),
        ).also { it.attach() }

        openedLocked = isPhoneLocked()
        stayedLocked = openedLocked

        textField = findViewById(R.id.write_note_text)
        textField.pasteAllowed = { !isPhoneLocked() }
        saveButton = findViewById(R.id.write_note_save)
        findViewById<Button>(R.id.write_note_cancel).setOnClickListener { requestClose() }
        saveButton.setOnClickListener { save() }

        // After a recreation the field restores its own text; a fresh window takes the draft.
        if (savedInstanceState == null) {
            val draft = WriteNoteDraftRules.textToShow(openedLocked, readDrafts())
            if (!draft.isNullOrEmpty()) {
                textField.setText(draft)
                textField.setSelection(draft.length)
            }
        }
        textField.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: Editable?) {
                noteLockState()
                updateSaveEnabled()
            }
        })
        updateSaveEnabled()
        textField.requestFocus()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            backCallback?.let {
                onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, it)
            }
        }
    }

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun createBackCallback() = OnBackInvokedCallback { requestClose() }

    @Deprecated("Back before Android 13; later versions use the OnBackInvokedCallback.")
    override fun onBackPressed() = requestClose()

    override fun onResume() {
        super.onResume()
        noteLockState()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        noteLockState()
        // The keyboard opens at once; the soft-input state alone is not honoured on every device.
        if (hasFocus && !keyboardRequested) {
            keyboardRequested = true
            textField.requestFocus()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                window.insetsController?.show(WindowInsets.Type.ime())
            } else {
                getSystemService(InputMethodManager::class.java)
                    ?.showSoftInput(textField, InputMethodManager.SHOW_IMPLICIT)
            }
        }
        if (hasFocus) sheetMotion?.onWindowFocused()
    }

    override fun onStop() {
        super.onStop()
        if (isFinishing || isChangingConfigurations) return
        // Sent to the background (Home, the screen going off, another app): keep the text as a draft
        // and close. A window left open would come back over the lock screen with its text.
        noteLockState()
        writeDrafts(
            WriteNoteDraftRules.afterLeaving(openedLocked, stayedLocked, textField.text.toString(), readDrafts())
        )
        discardDialog?.dismiss()
        discardDialog = null
        finishAndRemoveTask()
    }

    override fun onDestroy() {
        sheetMotion?.detach()
        sheetMotion = null
        discardDialog?.dismiss()
        discardDialog = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            backCallback?.let { onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it) }
        }
        super.onDestroy()
    }

    private fun updateSaveEnabled() {
        saveButton.isEnabled = WriteNoteRules.canSave(textField.text)
    }

    /** Back or Cancel: closes at once when nothing is typed, otherwise asks first. */
    private fun requestClose() {
        if (!WriteNoteRules.asksBeforeClosing(textField.text)) {
            close()
            return
        }
        if (discardDialog?.isShowing == true) return
        discardDialog = AlertDialog.Builder(this, R.style.WriteNoteDiscardDialog)
            .setMessage(R.string.write_note_discard_question)
            .setNegativeButton(R.string.write_note_keep_writing, null)
            .setPositiveButton(R.string.write_note_discard) { _, _ -> close() }
            .show()
    }

    private fun save() {
        val text = textField.text.toString()
        if (!WriteNoteRules.canSave(text)) return
        // A few bytes, written before the window closes so a saved note is never lost.
        if (!WrittenNoteSaver.forContext(applicationContext).save(text)) {
            // The window stays open with the text, so nothing is lost.
            Toast.makeText(this, R.string.write_note_save_failed, Toast.LENGTH_LONG).show()
            return
        }
        // With no engine to take the note, the notification's count of thoughts waiting for the app grew
        // (Round 8, answer r8-03). The inline field posts it again itself ([WrittenNoteReplyReceiver]).
        if (!AppEnginePresence.isAttached) CaptureNotificationReposter.repostIfShown(applicationContext)
        close()
    }

    /** Leaves no task behind, and no draft of what the field was showing. */
    private fun close() {
        writeDrafts(WriteNoteDraftRules.afterClosing(openedLocked, readDrafts()))
        discardDialog?.dismiss()
        discardDialog = null
        finishAndRemoveTask()
    }

    /** A lock screen is in front. Unknown counts as locked, the careful answer for what is shown. */
    private fun isPhoneLocked(): Boolean = PhoneLock.isLocked(this, whenUnknown = true)

    /** Once the phone is seen unlocked, what is typed counts as private for the rest of this window. */
    private fun noteLockState() {
        if (stayedLocked && !isPhoneLocked()) stayedLocked = false
    }

    private fun draftPreferences() = getSharedPreferences(DRAFT_PREFERENCES, Context.MODE_PRIVATE)

    private fun readDrafts(): WriteNoteDrafts = try {
        val preferences = draftPreferences()
        WriteNoteDrafts(
            whileUnlocked = preferences.getString(DRAFT_KEY, null),
            whileLocked = preferences.getString(LOCKED_DRAFT_KEY, null),
        )
    } catch (e: Exception) {
        Log.w(TAG, "Unable to read the drafts: ${e.message}")
        WriteNoteDrafts()
    }

    private fun writeDrafts(drafts: WriteNoteDrafts) {
        try {
            val editor = draftPreferences().edit()
            putOrRemove(editor, DRAFT_KEY, drafts.whileUnlocked)
            putOrRemove(editor, LOCKED_DRAFT_KEY, drafts.whileLocked)
            editor.apply()
        } catch (e: Exception) {
            Log.w(TAG, "Unable to keep the drafts: ${e.message}")
        }
    }

    private fun putOrRemove(editor: SharedPreferences.Editor, key: String, value: String?) {
        if (value == null) editor.remove(key) else editor.putString(key, value)
    }
}
