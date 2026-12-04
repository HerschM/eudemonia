package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The two Quick Settings tiles (user decision 2026-12-04: "both mic and text individually"):
 * "Record" toggles a recording, "Write" only opens the compose window and so is not toggleable.
 */
class CaptureTileManifestTest {

    private val androidNamespace = "http://schemas.android.com/apk/res/android"

    private fun manifest(): Element {
        val candidates = listOf(File("src/main/AndroidManifest.xml"), File("app/src/main/AndroidManifest.xml"))
        val file = candidates.firstOrNull { it.exists() } ?: error("Missing AndroidManifest.xml")
        return DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
            .newDocumentBuilder().parse(file).documentElement
    }

    private fun Element.android(name: String): String = getAttributeNS(androidNamespace, name)

    private fun service(name: String): Element {
        val services = manifest().getElementsByTagName("service")
        return (0 until services.length).map { services.item(it) as Element }
            .firstOrNull { it.android("name") == name } ?: error("Service $name is not declared")
    }

    private fun Element.isToggleable(): Boolean {
        val metaData = getElementsByTagName("meta-data")
        return (0 until metaData.length).map { metaData.item(it) as Element }
            .any { it.android("name") == "android.service.quicksettings.TOGGLEABLE_TILE" }
    }

    private fun Element.actions(): List<String> {
        val actions = getElementsByTagName("action")
        return (0 until actions.length).map { (actions.item(it) as Element).android("name") }
    }

    @Test
    fun bothTilesAreDeclaredWithThePermissionTheActionAndTheirLabels() {
        val record = service(".CaptureTileService")
        val write = service(".WriteTileService")

        for (tile in listOf(record, write)) {
            assertEquals("android.permission.BIND_QUICK_SETTINGS_TILE", tile.android("permission"))
            assertEquals("true", tile.android("exported"))
            assertTrue(tile.actions().contains("android.service.quicksettings.action.QS_TILE"))
        }
        assertEquals("@string/capture_tile_label", record.android("label"))
        assertEquals("@string/write_tile_label", write.android("label"))
        assertEquals("@drawable/ic_capture_pen", write.android("icon"))
    }

    @Test
    fun onlyTheRecordTileIsToggleable() {
        assertTrue(service(".CaptureTileService").isToggleable())
        assertFalse(service(".WriteTileService").isToggleable())
    }

    @Test
    fun theLabelsAreRecordAndWrite() {
        val candidates = listOf(File("src/main/res/values/strings.xml"), File("app/src/main/res/values/strings.xml"))
        val strings = DocumentBuilderFactory.newInstance().newDocumentBuilder()
            .parse(candidates.first { it.exists() }).getElementsByTagName("string")
        val values = (0 until strings.length).map { strings.item(it) as Element }
            .associate { it.getAttribute("name") to it.textContent }

        assertEquals("Record", values["capture_tile_label"])
        assertEquals("Write", values["write_tile_label"])
    }
}
