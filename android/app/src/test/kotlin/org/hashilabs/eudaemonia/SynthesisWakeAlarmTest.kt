package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The one inexact alarm that wakes the app for the next check of automatic synthesis (Round 8,
 * decision 1): a Dart timer does not advance while the phone sleeps.
 */
class SynthesisWakeAlarmTest {

    @Test
    fun aDelayInsideTheRangeIsKept() {
        assertEquals(60_000L, SynthesisWakeAlarm.clampDelayMs(60_000L))
        assertEquals(14L * 60_000L, SynthesisWakeAlarm.clampDelayMs(14L * 60_000L))
    }

    @Test
    fun aShorterDelayIsRaisedToFiveSeconds() {
        assertEquals(5_000L, SynthesisWakeAlarm.clampDelayMs(0L))
        assertEquals(5_000L, SynthesisWakeAlarm.clampDelayMs(-3_000L))
        assertEquals(5_000L, SynthesisWakeAlarm.clampDelayMs(4_999L))
        assertEquals(5_000L, SynthesisWakeAlarm.clampDelayMs(5_000L))
    }

    @Test
    fun aLongerDelayIsLoweredToTwoHours() {
        val twoHours = 2L * 60L * 60L * 1000L
        assertEquals(twoHours, SynthesisWakeAlarm.clampDelayMs(twoHours))
        assertEquals(twoHours, SynthesisWakeAlarm.clampDelayMs(twoHours + 1))
        assertEquals(twoHours, SynthesisWakeAlarm.clampDelayMs(Long.MAX_VALUE))
    }

    @Test
    fun theChannelIsTheOneDartListensOn() {
        assertEquals("org.hashilabs.eudaemonia/synthesis_wake", SynthesisWakeAlarm.CHANNEL)
        assertEquals("schedule", SynthesisWakeAlarm.METHOD_SCHEDULE)
        assertEquals("cancel", SynthesisWakeAlarm.METHOD_CANCEL)
        assertEquals("onWake", SynthesisWakeAlarm.METHOD_ON_WAKE)
        assertEquals("delayMs", SynthesisWakeAlarm.ARGUMENT_DELAY_MS)
    }

    // The manifest: the receiver is private to the app and no alarm permission is asked for.

    private val androidNamespace = "http://schemas.android.com/apk/res/android"

    private fun manifest(): Element {
        val candidates = listOf(File("src/main/AndroidManifest.xml"), File("app/src/main/AndroidManifest.xml"))
        val file = candidates.firstOrNull { it.exists() } ?: error("Missing AndroidManifest.xml")
        return DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }
            .newDocumentBuilder().parse(file).documentElement
    }

    private fun Element.android(name: String): String = getAttributeNS(androidNamespace, name)

    private fun elements(tag: String): List<Element> {
        val nodes = manifest().getElementsByTagName(tag)
        return (0 until nodes.length).map { nodes.item(it) as Element }
    }

    @Test
    fun theReceiverIsDeclaredAndNotExported() {
        val receiver = elements("receiver").firstOrNull { it.android("name") == ".SynthesisWakeReceiver" }
            ?: error("SynthesisWakeReceiver is not declared")

        assertEquals("false", receiver.android("exported"))
        assertEquals("an explicit broadcast needs no intent filter", 0, receiver.getElementsByTagName("intent-filter").length)
    }

    @Test
    fun noExactAlarmPermissionIsRequested() {
        val permissions = elements("uses-permission").map { it.android("name") }

        assertFalse(permissions.contains("android.permission.SCHEDULE_EXACT_ALARM"))
        assertFalse(permissions.contains("android.permission.USE_EXACT_ALARM"))
        assertTrue("the wake lock permission is the one already declared", permissions.contains("android.permission.WAKE_LOCK"))
    }
}
