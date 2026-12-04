package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The three home-screen widgets (user decision 2026-12-04: "one is just the mic, one is just the
 * writing pen, one is both of them together") are three launcher picker entries. These tests pin
 * that each is declared, private to the app, points at its own info file, and that the info files'
 * smallest widths are the ones [CaptureWidgetRenderState] lays out for.
 */
class CaptureWidgetManifestTest {

    private val androidNamespace = "http://schemas.android.com/apk/res/android"

    private fun mainFile(relative: String): File {
        // Gradle runs unit tests from the module directory; the IDE may run them from `android/`.
        val candidates = listOf(File("src/main/$relative"), File("app/src/main/$relative"))
        return candidates.firstOrNull { it.exists() } ?: error("Missing $relative")
    }

    private fun parse(file: File): Element =
        DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
            .newDocumentBuilder().parse(file).documentElement

    private fun Element.android(name: String): String = getAttributeNS(androidNamespace, name)

    private fun receiver(name: String): Element {
        val receivers = parse(mainFile("AndroidManifest.xml")).getElementsByTagName("receiver")
        return (0 until receivers.length).map { receivers.item(it) as Element }
            .firstOrNull { it.android("name") == name } ?: error("Receiver $name is not declared")
    }

    private fun infoOf(receiver: Element): Element {
        val metaData = receiver.getElementsByTagName("meta-data")
        val provider = (0 until metaData.length).map { metaData.item(it) as Element }
            .first { it.android("name") == "android.appwidget.provider" }
        val resource = provider.android("resource").removePrefix("@xml/")
        return parse(mainFile("res/xml/$resource.xml"))
    }

    private data class Declared(
        val receiver: String,
        val kind: CaptureWidgetRenderState.Kind,
        val infoFile: String,
        val label: String,
    )

    private val declared = listOf(
        Declared(".CaptureWidgetProvider", CaptureWidgetRenderState.Kind.BOTH, "@xml/capture_widget_info", "@string/capture_widget_label"),
        Declared(".RecordWidgetProvider", CaptureWidgetRenderState.Kind.RECORD, "@xml/record_widget_info", "@string/record_widget_label"),
        Declared(".WriteWidgetProvider", CaptureWidgetRenderState.Kind.WRITE, "@xml/write_widget_info", "@string/write_widget_label"),
    )

    @Test
    fun threeProvidersAreDeclaredPrivateAndEachPointsAtItsOwnInfoFile() {
        for (entry in declared) {
            val receiver = receiver(entry.receiver)
            assertEquals(entry.receiver, "false", receiver.android("exported"))
            assertEquals(entry.receiver, entry.label, receiver.android("label"))
            val metaData = receiver.getElementsByTagName("meta-data")
            val provider = (0 until metaData.length).map { metaData.item(it) as Element }
                .first { it.android("name") == "android.appwidget.provider" }
            assertEquals(entry.receiver, entry.infoFile, provider.android("resource"))
            val actions = receiver.getElementsByTagName("action")
            assertTrue(
                (0 until actions.length).any {
                    (actions.item(it) as Element).android("name") == "android.appwidget.action.APPWIDGET_UPDATE"
                }
            )
        }
        assertEquals(3, declared.map { it.infoFile }.toSet().size)
    }

    @Test
    fun theProviderClassesExistAndTheExistingComponentNameIsKept() {
        // Widgets users already placed belong to CaptureWidgetProvider; it must stay the "Record & write" one.
        assertNotNull(CaptureWidgetProvider::class.java)
        assertNotNull(RecordWidgetProvider::class.java)
        assertNotNull(WriteWidgetProvider::class.java)
    }

    @Test
    fun infoFilesMatchTheRenderStateConstants() {
        for (entry in declared) {
            val info = infoOf(receiver(entry.receiver))
            val expectedMin = CaptureWidgetRenderState.minWidthDpFor(entry.kind)
            assertEquals(entry.receiver, "${expectedMin}dp", info.android("minWidth"))
            assertEquals(entry.receiver, "${expectedMin}dp", info.android("minResizeWidth"))
            assertEquals(entry.receiver, if (entry.kind == CaptureWidgetRenderState.Kind.BOTH) "2" else "1", info.android("targetCellWidth"))
            assertEquals(entry.receiver, "1", info.android("targetCellHeight"))
            assertEquals(entry.receiver, "horizontal", info.android("resizeMode"))
            assertEquals(entry.receiver, "0", info.android("updatePeriodMillis"))
            assertEquals(entry.receiver, "home_screen|keyguard", info.android("widgetCategory"))
            assertEquals(entry.receiver, "56dp", info.android("minHeight"))
            assertTrue(entry.receiver, info.android("description").startsWith("@string/"))
            assertEquals(entry.receiver, info.android("initialLayout"), info.android("previewLayout"))
        }
    }

    @Test
    fun theLayoutsBeforeTheFirstUpdateShowTheRightSymbols() {
        val initial = declared.associate { it.kind to infoOf(receiver(it.receiver)).android("initialLayout") }
        // The two-cell Record & write widget opens as microphone and pen; the one-cell ones as one symbol.
        assertEquals("@layout/capture_widget_pair", initial[CaptureWidgetRenderState.Kind.BOTH])
        assertEquals("@layout/capture_widget_single", initial[CaptureWidgetRenderState.Kind.RECORD])
        assertEquals("@layout/capture_widget_single_write", initial[CaptureWidgetRenderState.Kind.WRITE])
        for (layout in initial.values) {
            assertFalse(layout, layout.contains("compact"))
        }
    }

    @Test
    fun theOldCompactLayoutIsGone() {
        val layouts = mainFile("res/layout").listFiles().orEmpty().map { it.name }
        assertFalse(layouts.contains("capture_widget_compact.xml"))
    }

    @Test
    fun thePickerLabelsAreRecordAndWriteRecordAndWrite() {
        val strings = DocumentBuilderFactory.newInstance().newDocumentBuilder()
            .parse(mainFile("res/values/strings.xml")).getElementsByTagName("string")
        val values = (0 until strings.length).map { strings.item(it) as Element }
            .associate { it.getAttribute("name") to it.textContent }

        // user decision 2026-12-04: the original widget is now "Record & write" (was "Capture thought").
        assertEquals("Record & write", values["capture_widget_label"])
        assertEquals("Record", values["record_widget_label"])
        assertEquals("Write", values["write_widget_label"])
    }
}
