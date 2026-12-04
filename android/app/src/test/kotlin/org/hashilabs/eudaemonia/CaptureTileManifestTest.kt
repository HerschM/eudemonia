package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The one Quick Settings tile. User decision 2026-12-04: "let's remove the write tile option
 * altogether. the interface is not at all user friendly ... the record option is fine as it records
 * in place." So only "Record" exists; it toggles a recording and is toggleable.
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

    private fun tileServices(): List<Element> {
        val services = manifest().getElementsByTagName("service")
        return (0 until services.length).map { services.item(it) as Element }
            .filter { it.actions().contains("android.service.quicksettings.action.QS_TILE") }
    }

    @Test
    fun theRecordTileIsDeclaredWithThePermissionTheActionAndItsLabel() {
        val record = service(".CaptureTileService")

        assertEquals("android.permission.BIND_QUICK_SETTINGS_TILE", record.android("permission"))
        assertEquals("true", record.android("exported"))
        assertTrue(record.actions().contains("android.service.quicksettings.action.QS_TILE"))
        assertEquals("@string/capture_tile_label", record.android("label"))
    }

    @Test
    fun theRecordTileIsToggleable() {
        assertTrue(service(".CaptureTileService").isToggleable())
    }

    // user decision 2026-12-04: the Write tile is removed altogether.
    @Test
    fun theRecordTileIsTheOnlyTile() {
        assertEquals(listOf(".CaptureTileService"), tileServices().map { it.android("name") })
    }

    @Test
    fun theLabelIsRecordAndThereIsNoWriteTileLabel() {
        val candidates = listOf(File("src/main/res/values/strings.xml"), File("app/src/main/res/values/strings.xml"))
        val strings = DocumentBuilderFactory.newInstance().newDocumentBuilder()
            .parse(candidates.first { it.exists() }).getElementsByTagName("string")
        val values = (0 until strings.length).map { strings.item(it) as Element }
            .associate { it.getAttribute("name") to it.textContent }

        assertEquals("Record", values["capture_tile_label"])
        assertFalse(values.containsKey("write_tile_label"))
    }
}
