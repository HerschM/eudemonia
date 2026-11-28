package com.eudemonia.eudemonia

import android.app.Activity
import android.app.AlertDialog
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.text.Editable
import android.text.TextWatcher
import android.util.Log
import android.view.Gravity
import android.view.ViewGroup
import android.view.inputmethod.InputMethodManager
import android.widget.Button
import android.widget.EditText
import android.widget.Toast
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import androidx.annotation.RequiresApi

/**
 * The small compose window the notification's and the widget's pen open: a card at the bottom of
 * the screen above the keyboard, with no Flutter engine behind it.
 *
 * It runs in a task of its own (see its manifest entry: own task affinity, excluded from recents),
 * so it never brings the main app to the front, and it removes that task when it closes. It is not
 * shown over the lock screen. Nothing typed is lost silently: touching outside does nothing, Back
 * and Cancel ask before discarding text, rotation keeps the window as it is, and text left behind
 * when the window goes to the background is kept as a draft for the next time it opens.
 *
 * Save commits the text to the [WrittenNoteInbox], confirms it with the native haptic and tells a
 * live Flutter engine through [WrittenNoteEvents]; without an engine Dart picks the note up at its
 * next start or return to the foreground.
 */
class WriteNoteActivity : Activity() {

    companion object {
        private const val TAG = "WriteNoteActivity"
        private const val DRAFT_PREFERENCES = "write_note_draft"
        private const val DRAFT_KEY = "text"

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

    private lateinit var textField: EditText
    private lateinit var saveButton: Button
    private var discardDialog: AlertDialog? = null
    private var keyboardRequested = false

    /** Receives Back under predictive back (Android 13+); null before. */
    private val backCallback: OnBackInvokedCallback? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) createBackCallback() else null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_write_note)
        setFinishOnTouchOutside(false)
        window.setLayout(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        // The keyboard opens at once and the card sits above it: windowSoftInputMode in the manifest.
        window.setGravity(Gravity.BOTTOM)

        textField = findViewById(R.id.write_note_text)
        saveButton = findViewById(R.id.write_note_save)
        findViewById<Button>(R.id.write_note_cancel).setOnClickListener { requestClose() }
        saveButton.setOnClickListener { save() }

        // After a recreation the field restores its own text; a fresh window takes the draft.
        if (savedInstanceState == null) {
            val draft = readDraft()
            if (!draft.isNullOrEmpty()) {
                textField.setText(draft)
                textField.setSelection(draft.length)
            }
        }
        textField.addTextChangedListener(object : TextWatcher {
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
            override fun afterTextChanged(s: Editable?) = updateSaveEnabled()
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

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        // The keyboard opens at once; the soft-input state alone is not honoured on every device.
        if (hasFocus && !keyboardRequested) {
            keyboardRequested = true
            textField.requestFocus()
            getSystemService(InputMethodManager::class.java)
                ?.showSoftInput(textField, InputMethodManager.SHOW_IMPLICIT)
        }
    }

    override fun onStop() {
        super.onStop()
        // Sent to the background with text (Home, the screen going off, another app): keep it.
        if (!isFinishing) writeDraft(textField.text.toString())
    }

    override fun onDestroy() {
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
        val saved = try {
            // A few bytes, written before the window closes so a saved note is never lost.
            WrittenNoteInbox(WrittenNoteInbox.directory(applicationContext)).save(text, System.currentTimeMillis())
        } catch (e: Exception) {
            Log.e(TAG, "Unable to save the written note: ${e.message}")
            null
        }
        if (saved == null) {
            // The window stays open with the text, so nothing is lost.
            Toast.makeText(this, R.string.write_note_save_failed, Toast.LENGTH_LONG).show()
            return
        }
        // The same "saved" double tick a finished recording gives, fired natively (AGENTS.md 4.B).
        VibratorCaptureHaptics(applicationContext).onCaptureStopped()
        WrittenNoteEvents.notifySaved()
        close()
    }

    /** Leaves no draft and no task behind. */
    private fun close() {
        clearDraft()
        discardDialog?.dismiss()
        discardDialog = null
        finishAndRemoveTask()
    }

    private fun draftPreferences() = getSharedPreferences(DRAFT_PREFERENCES, Context.MODE_PRIVATE)

    private fun readDraft(): String? = try {
        draftPreferences().getString(DRAFT_KEY, null)
    } catch (e: Exception) {
        Log.w(TAG, "Unable to read the draft: ${e.message}")
        null
    }

    private fun writeDraft(text: String) {
        try {
            if (text.isBlank()) clearDraft() else draftPreferences().edit().putString(DRAFT_KEY, text).apply()
        } catch (e: Exception) {
            Log.w(TAG, "Unable to keep the draft: ${e.message}")
        }
    }

    private fun clearDraft() {
        try {
            draftPreferences().edit().remove(DRAFT_KEY).apply()
        } catch (e: Exception) {
            Log.w(TAG, "Unable to clear the draft: ${e.message}")
        }
    }
}
