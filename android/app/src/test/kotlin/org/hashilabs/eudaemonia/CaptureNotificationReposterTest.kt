package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The capture notification comes back when it is swiped away (user report 2026-12-04). The receiver
 * that does it is reached only through the notification's own delete intent.
 */
class CaptureNotificationReposterTest {

    private val androidNamespace = "http://schemas.android.com/apk/res/android"

    private fun receiver(name: String): Element? {
        // Gradle runs unit tests from the module directory; the IDE may run them from `android/`.
        val manifest = listOf(File("src/main/AndroidManifest.xml"), File("app/src/main/AndroidManifest.xml"))
            .firstOrNull { it.exists() } ?: error("Missing AndroidManifest.xml")
        val factory = DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
        val nodes = factory.newDocumentBuilder().parse(manifest).getElementsByTagName("receiver")
        return (0 until nodes.length).map { nodes.item(it) as Element }
            .firstOrNull { it.getAttributeNS(androidNamespace, "name") == name }
    }

    @Test
    fun theReposterIsDeclaredAndNotExported() {
        val reposter = receiver(".CaptureNotificationReposter")

        assertNotNull(reposter)
        assertEquals("false", reposter!!.getAttributeNS(androidNamespace, "exported"))
    }

    @Test
    fun noOtherAppCanReachItThroughAnIntentFilter() {
        val reposter = receiver(".CaptureNotificationReposter")!!

        assertEquals(0, reposter.getElementsByTagName("intent-filter").length)
    }
}
