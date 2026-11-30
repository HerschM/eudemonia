package org.hashilabs.eudaemonia

import android.content.Context
import java.io.File
import java.io.FileOutputStream
import java.io.IOException

/** A typed note waiting in the written-note inbox for Dart to save as a thought. */
data class CommittedWrittenNote(val file: File, val createdAtMs: Long)

/**
 * The directory notes typed in [WriteNoteActivity] or the notification's inline field are handed
 * over through (see [WrittenNoteSaver]), beside the audio inbox ([CaptureCore.inboxDirectory]) in
 * the Flutter documents directory.
 *
 * A note is written to `<createdAtMs>.txt.part` (UTF-8) and renamed to `<createdAtMs>.txt` once
 * complete, so a `.txt` file is always whole. Exactly one writer per file: after [commit] native
 * code never touches the file again; Dart (`WrittenNoteInboxIngestor`) saves it and deletes it.
 */
class WrittenNoteInbox(private val directory: File) {

    companion object {
        /** Also named in `lib/features/capture/written_note_inbox_ingestor.dart`. */
        const val DIRECTORY_NAME = "written_note_inbox"

        private const val TXT_SUFFIX = ".txt"
        private const val PART_SUFFIX = ".txt.part"
        private val COMMITTED_NAME = Regex("""^(\d+)\.txt$""")

        fun directory(context: Context): File =
            File(context.getDir("flutter", Context.MODE_PRIVATE), DIRECTORY_NAME)
    }

    fun newPartFile(createdAtMs: Long): File {
        directory.mkdirs()
        return File(directory, "$createdAtMs$PART_SUFFIX")
    }

    /** Atomically renames [part] to its `.txt` name; returns null if the rename failed. */
    fun commit(part: File): File? {
        val target = File(directory, part.name.removeSuffix(PART_SUFFIX) + TXT_SUFFIX)
        return if (part.renameTo(target)) target else null
    }

    /**
     * Writes [text] as one committed note. Its name is [createdAtMs], or the next millisecond no
     * waiting note or part holds, so a note never overwrites another. Returns the committed file,
     * or null when it could not be written (nothing is left behind then).
     */
    fun save(text: String, createdAtMs: Long): File? {
        var at = createdAtMs
        while (File(directory, "$at$TXT_SUFFIX").exists() || File(directory, "$at$PART_SUFFIX").exists()) at++
        val part = newPartFile(at)
        return try {
            FileOutputStream(part).use { out ->
                out.write(text.toByteArray(Charsets.UTF_8))
                // On disk before the rename makes it visible, so a committed note is never empty.
                out.fd.sync()
            }
            commit(part) ?: run {
                part.delete()
                null
            }
        } catch (_: IOException) {
            part.delete()
            null
        }
    }

    fun listCommitted(): List<CommittedWrittenNote> =
        (directory.listFiles() ?: emptyArray())
            .mapNotNull { file ->
                val createdAtMs = COMMITTED_NAME.matchEntire(file.name)
                    ?.groupValues?.get(1)?.toLongOrNull()
                if (createdAtMs != null && file.isFile) CommittedWrittenNote(file, createdAtMs) else null
            }
            .sortedBy { it.createdAtMs }
}
