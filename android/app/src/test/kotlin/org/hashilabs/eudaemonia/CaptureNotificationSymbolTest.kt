package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The symbol of the capture notification is the app's own mark. User decision 2026-12-14: "the lock screen
 * image icon is not the icon of the app. instead it is showing some mic icon which is wrong. correct that."
 * Android versions that show an app's symbol at the left of a notification and in the status bar showed a
 * microphone there; the newest show the launcher icon and never showed it. The microphone stays the icon of
 * the Quick Settings tile, which is an action (`Record`) and not the app's sign.
 */
class CaptureNotificationSymbolTest {

    private val androidNamespace = "http://schemas.android.com/apk/res/android"

    private fun main(path: String): File =
        listOf(File("src/main/$path"), File("app/src/main/$path")).firstOrNull { it.exists() } ?: error("Missing $path")

    private fun xml(path: String): Element =
        DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
            .newDocumentBuilder().parse(main(path)).documentElement

    private fun Element.android(name: String): String = getAttributeNS(androidNamespace, name)

    private fun Element.paths(): List<String> {
        val nodes = getElementsByTagName("path")
        return (0 until nodes.length).map { (nodes.item(it) as Element).android("pathData") }
    }

    @Test
    fun `the notification is built with the mark and not with the microphone`() {
        val factory = main("kotlin/org/hashilabs/eudaemonia/CaptureNotificationFactory.kt").readText()
        assertTrue(factory.contains(".setSmallIcon(R.drawable.ic_stat_eudae)"))
        assertFalse(factory.contains("setSmallIcon(R.drawable.ic_stat_capture)"))
        assertEquals(1, Regex("""\.setSmallIcon\(""").findAll(factory).count())
    }

    @Test
    fun `the mark is the launcher icon's own shape, sized for the status bar and filling its box`() {
        val symbol = xml("res/drawable/ic_stat_eudae.xml")
        val launcher = xml("res/drawable/ic_launcher_monochrome.xml")
        assertEquals("24dp", symbol.android("width"))
        assertEquals("24dp", symbol.android("height"))
        assertEquals(launcher.android("viewportWidth"), symbol.android("viewportWidth"))
        assertEquals(launcher.android("viewportHeight"), symbol.android("viewportHeight"))
        assertEquals(launcher.paths(), symbol.paths())
        assertEquals(1, symbol.paths().size)
        // The launcher layer shrinks the mark into the safe zone of an adaptive icon; the symbol does not.
        assertEquals(0, symbol.getElementsByTagName("group").length)
    }

    @Test
    fun `the Quick Settings tile keeps the microphone`() {
        val services = xml("AndroidManifest.xml").getElementsByTagName("service")
        val tile = (0 until services.length).map { services.item(it) as Element }
            .first { it.android("name") == ".CaptureTileService" }
        assertEquals("@drawable/ic_stat_capture", tile.android("icon"))
        assertTrue(main("res/drawable/ic_stat_capture.xml").exists())
    }
}
