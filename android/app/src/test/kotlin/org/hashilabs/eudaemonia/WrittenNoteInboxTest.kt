package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class WrittenNoteInboxTest {

    @get:Rule
    val tmp = TemporaryFolder()

    private lateinit var dir: File
    private lateinit var inbox: WrittenNoteInbox

    @Before
    fun setUp() {
        dir = File(tmp.root, "written_note_inbox")
        inbox = WrittenNoteInbox(dir)
    }

    @Test
    fun directoryIsASiblingOfTheAudioInbox() {
        assertEquals("written_note_inbox", WrittenNoteInbox.DIRECTORY_NAME)
    }

    @Test
    fun newPartFileIsNamedAfterCreationTimeInsideCreatedDirectory() {
        val part = inbox.newPartFile(1700000000123)

        assertEquals(File(dir, "1700000000123.txt.part"), part)
        assertTrue(dir.isDirectory)
    }

    @Test
    fun commitRenamesPartToTxtAndReturnsIt() {
        val part = inbox.newPartFile(42)
        part.writeText("A thought")

        val committed = inbox.commit(part)

        assertEquals(File(dir, "42.txt"), committed)
        assertFalse(part.exists())
        assertEquals("A thought", committed!!.readText())
    }

    @Test
    fun saveWritesTheTextAsUtf8AndLeavesNoPartBehind() {
        val text = "Café with Zoë, 3 € — ask about the 日本 trip\nsecond line"

        val saved = inbox.save(text, 1000)

        assertEquals(File(dir, "1000.txt"), saved)
        assertEquals(text, String(saved!!.readBytes(), Charsets.UTF_8))
        assertFalse(File(dir, "1000.txt.part").exists())
        assertEquals(listOf(1000L), inbox.listCommitted().map { it.createdAtMs })
    }

    @Test
    fun saveInTheSameMillisecondAsAWaitingNoteTakesTheNextFreeOne() {
        inbox.save("first", 1000)
        val second = inbox.save("second", 1000)

        assertEquals(File(dir, "1001.txt"), second)
        assertEquals("first", File(dir, "1000.txt").readText())
        assertEquals(listOf(1000L, 1001L), inbox.listCommitted().map { it.createdAtMs })
    }

    @Test
    fun saveSkipsAMillisecondHeldByAStalePart() {
        inbox.newPartFile(1000).writeText("interrupted")

        val saved = inbox.save("new", 1000)

        assertEquals(File(dir, "1001.txt"), saved)
        assertEquals("interrupted", File(dir, "1000.txt.part").readText())
    }

    @Test
    fun saveReturnsNullWhenTheDirectoryCannotBeCreated() {
        val blocker = File(tmp.root, "blocked")
        blocker.writeText("a file where the directory should be")

        assertNull(WrittenNoteInbox(blocker).save("text", 5))
    }

    @Test
    fun listCommittedIsSortedByCreationTimeAndIgnoresPartsAndForeignFiles() {
        inbox.save("c", 300)
        inbox.save("a", 100)
        inbox.save("b", 200)
        inbox.newPartFile(50).writeText("stale part")
        File(dir, "notes.wav").writeText("x")
        File(dir, "abc.txt").writeText("x")

        val listed = inbox.listCommitted()

        assertEquals(listOf(100L, 200L, 300L), listed.map { it.createdAtMs })
        assertEquals(File(dir, "100.txt"), listed.first().file)
    }

    @Test
    fun listCommittedIsEmptyWhenDirectoryIsMissing() {
        assertTrue(inbox.listCommitted().isEmpty())
    }
}
