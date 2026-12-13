package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MailComposerTest {

    @Test
    fun `the product address is a plain address`() {
        assertTrue(MailComposer.isPlainAddress("hello@hashilabs.org"))
        assertTrue(MailComposer.isPlainAddress("first.last+tag@mail.example.co.uk"))
    }

    @Test
    fun `nothing that is not one plain address is accepted`() {
        assertFalse(MailComposer.isPlainAddress(null))
        assertFalse(MailComposer.isPlainAddress(""))
        assertFalse(MailComposer.isPlainAddress("hello"))
        assertFalse(MailComposer.isPlainAddress("@hashilabs.org"))
        assertFalse(MailComposer.isPlainAddress("hello@"))
        assertFalse(MailComposer.isPlainAddress("@"))
        assertFalse(MailComposer.isPlainAddress("a@b@hashilabs.org"))
    }

    @Test
    fun `whitespace and the characters of a mailto link or a list of addresses are refused`() {
        assertFalse(MailComposer.isPlainAddress("hello @hashilabs.org"))
        assertFalse(MailComposer.isPlainAddress(" hello@hashilabs.org"))
        assertFalse(MailComposer.isPlainAddress("hello@hashilabs.org "))
        assertFalse(MailComposer.isPlainAddress("hello@hashilabs.org\n"))
        assertFalse(MailComposer.isPlainAddress("hello@hashilabs.org\tother"))
        assertFalse(MailComposer.isPlainAddress("hello@hashilabs.org?subject=x"))
        assertFalse(MailComposer.isPlainAddress("hello@hashilabs.org&cc=a@b.org"))
        assertFalse(MailComposer.isPlainAddress("hello@hashilabs.org,other@hashilabs.org"))
        assertFalse(MailComposer.isPlainAddress("hello@hashilabs.org;other@hashilabs.org"))
        assertFalse(MailComposer.isPlainAddress("mailto:hello@hashilabs.org?bcc=x@y.z"))
    }

    @Test
    fun `the line names the build, the Android version and the phone`() {
        assertEquals(
            "Eudae 1.0.0 (4) · Android 16 · Pixel 7a",
            MailComposer.buildLine("1.0.0", 4L, "16", "Pixel 7a"),
        )
        assertEquals(
            "Eudae 1.2.3 (120) · Android 14 · SM-S911B",
            MailComposer.buildLine("1.2.3", 120L, "14", "SM-S911B"),
        )
    }

    @Test
    fun `the body is empty except for two newlines and the last line`() {
        val line = MailComposer.buildLine("1.0.0", 4L, "16", "Pixel 7a")
        val body = MailComposer.bodyWith(line)
        assertEquals("\n\n$line", body)
        assertTrue(body.startsWith("\n\n"))
        assertTrue(body.endsWith(line))
        assertEquals(1, body.trimStart('\n').lines().size)
    }

    @Test
    fun `a blank or missing text leaves the body as it was, byte for byte`() {
        val line = MailComposer.buildLine("1.0.0", 4L, "16", "Pixel 7a")
        val today = "\n\n$line"
        assertEquals(today, MailComposer.bodyWith(line, null))
        assertEquals(today, MailComposer.bodyWith(line, ""))
        assertEquals(today, MailComposer.bodyWith(line, "   \n\t "))
    }

    @Test
    fun `a typed text comes first, trimmed, then an empty line and the last line`() {
        val line = MailComposer.buildLine("1.0.0", 4L, "16", "Pixel 7a")
        assertEquals("The widget is slow.\n\n$line", MailComposer.bodyWith(line, "The widget is slow."))
        assertEquals("Two\nlines.\n\n$line", MailComposer.bodyWith(line, "  \nTwo\nlines.\n\n "))
    }

    @Test
    fun `an overlong text is cut to the most the draft takes`() {
        val line = MailComposer.buildLine("1.0.0", 4L, "16", "Pixel 7a")
        assertEquals(4000, MailComposer.MAX_BODY_CHARS)
        val exact = "a".repeat(4000)
        assertEquals("$exact\n\n$line", MailComposer.bodyWith(line, exact))
        val body = MailComposer.bodyWith(line, "a".repeat(5000))
        assertEquals("a".repeat(4000) + "\n\n$line", body)
    }

    @Test
    fun `a cut never leaves half of a character at the end`() {
        val line = MailComposer.buildLine("1.0.0", 4L, "16", "Pixel 7a")
        // The emoji is two chars; the limit falls between them.
        val text = "a".repeat(3999) + "\uD83D\uDE00" + "b"
        assertEquals("a".repeat(3999) + "\n\n$line", MailComposer.bodyWith(line, text))
    }
}
