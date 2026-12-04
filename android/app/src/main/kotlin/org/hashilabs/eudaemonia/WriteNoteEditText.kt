package org.hashilabs.eudaemonia

import android.content.Context
import android.util.AttributeSet
import android.view.ActionMode
import android.view.Menu
import android.view.MenuItem
import android.widget.EditText

/**
 * The compose window's text field. While [pasteAllowed] answers false (the phone is locked) it
 * refuses to paste, from the text menu, a keyboard shortcut or the keyboard app's paste command, and
 * hides the menu entries: the clipboard may hold something private, and the window is shown over
 * the lock screen. What a keyboard app types by itself cannot be refused here.
 */
class WriteNoteEditText @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null,
) : EditText(context, attrs) {

    companion object {
        /** The text-menu entries that bring in content from outside the field. */
        fun bringsInOutsideContent(itemId: Int): Boolean =
            itemId == android.R.id.paste ||
                itemId == android.R.id.pasteAsPlainText ||
                itemId == android.R.id.autofill
    }

    /** Asked at the moment of each paste, so unlocking the phone allows it again. */
    var pasteAllowed: () -> Boolean = { true }

    private val menuWithoutPaste = object : ActionMode.Callback {
        override fun onCreateActionMode(mode: ActionMode, menu: Menu): Boolean = true

        override fun onPrepareActionMode(mode: ActionMode, menu: Menu): Boolean {
            if (pasteAllowed()) return false
            menu.removeItem(android.R.id.paste)
            menu.removeItem(android.R.id.pasteAsPlainText)
            menu.removeItem(android.R.id.autofill)
            return true
        }

        override fun onActionItemClicked(mode: ActionMode, item: MenuItem): Boolean = false

        override fun onDestroyActionMode(mode: ActionMode) {}
    }

    init {
        customSelectionActionModeCallback = menuWithoutPaste
        customInsertionActionModeCallback = menuWithoutPaste
    }

    override fun onTextContextMenuItem(id: Int): Boolean {
        if (bringsInOutsideContent(id) && !pasteAllowed()) return true
        return super.onTextContextMenuItem(id)
    }
}
