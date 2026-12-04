package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * Writing from the lock screen (user decision 2026-12-02): the compose window, and only it, may be
 * shown over the lock screen, and its field refuses content from outside while the phone is locked.
 */
class WriteNoteLockScreenTest {

    private val androidNamespace = "http://schemas.android.com/apk/res/android"

    private fun activities(): Map<String, Element> {
        // Gradle runs unit tests from the module directory; the IDE may run them from `android/`.
        val manifest = listOf(File("src/main/AndroidManifest.xml"), File("app/src/main/AndroidManifest.xml"))
            .firstOrNull { it.exists() } ?: error("Missing AndroidManifest.xml")
        val factory = DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
        val nodes = factory.newDocumentBuilder().parse(manifest).getElementsByTagName("activity")
        return (0 until nodes.length).map { nodes.item(it) as Element }
            .associateBy { it.getAttributeNS(androidNamespace, "name") }
    }

    @Test
    fun theComposeWindowIsShownOverTheLockScreen() {
        val writeNote = activities().getValue(".WriteNoteActivity")

        assertEquals("true", writeNote.getAttributeNS(androidNamespace, "showWhenLocked"))
        assertEquals("false", writeNote.getAttributeNS(androidNamespace, "exported"))
    }

    @Test
    fun noOtherScreenIsShownOverTheLockScreen() {
        val others = activities().filterKeys { it != ".WriteNoteActivity" }

        assertTrue(others.isNotEmpty())
        others.forEach { (name, activity) ->
            assertEquals("$name must stay behind the lock screen", "", activity.getAttributeNS(androidNamespace, "showWhenLocked"))
        }
    }

    @Test
    fun pasteAndAutofillCountAsContentFromOutside() {
        assertTrue(WriteNoteEditText.bringsInOutsideContent(android.R.id.paste))
        assertTrue(WriteNoteEditText.bringsInOutsideContent(android.R.id.pasteAsPlainText))
        assertTrue(WriteNoteEditText.bringsInOutsideContent(android.R.id.autofill))
    }

    @Test
    fun editingWhatWasTypedIsNotContentFromOutside() {
        assertFalse(WriteNoteEditText.bringsInOutsideContent(android.R.id.copy))
        assertFalse(WriteNoteEditText.bringsInOutsideContent(android.R.id.cut))
        assertFalse(WriteNoteEditText.bringsInOutsideContent(android.R.id.selectAll))
    }
}
