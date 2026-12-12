package org.hashilabs.eudaemonia

import android.content.Context
import android.content.SharedPreferences
import java.net.URLDecoder
import java.net.URLEncoder

/**
 * A model file transfer handed to DownloadManager and not yet finalised.
 *
 * [urls] are the addresses of the file in the order they are tried and [urlIndex] the one this
 * transfer comes from; [title] and [wifiOnly] are kept so the next address is started exactly as
 * the first was. A record written by the app before second sources existed
 * (`downloadId|sha256|sizeBytes`) decodes as a single-address download: no [urls], index 0.
 */
data class ModelDownloadRecord(
    val relativePath: String,
    val downloadId: Long,
    val sha256: String,
    val sizeBytes: Long,
    val urls: List<String> = emptyList(),
    val urlIndex: Int = 0,
    val title: String = "",
    val wifiOnly: Boolean = true
) {
    /** True when the transfer comes from an address that has another one after it. */
    val hasNextAddress: Boolean get() = urlIndex + 1 < urls.size

    /**
     * `downloadId|sha256|sizeBytes|urlIndex|wifiOnly|title|urls`. The title and each address are
     * percent-encoded, so neither `|` nor `,` of the text can break the fields, and the addresses
     * are joined with `,`.
     */
    fun encode(): String = listOf(
        downloadId.toString(),
        sha256,
        sizeBytes.toString(),
        urlIndex.toString(),
        if (wifiOnly) "1" else "0",
        escape(title),
        urls.joinToString(",") { escape(it) }
    ).joinToString("|")

    companion object {
        private const val LEGACY_FIELDS = 3
        private const val FIELDS = 7

        private fun escape(text: String) = URLEncoder.encode(text, "UTF-8")

        fun decode(relativePath: String, encoded: String?): ModelDownloadRecord? {
            val parts = encoded?.split('|') ?: return null
            if (parts.size != LEGACY_FIELDS && parts.size != FIELDS) return null
            val id = parts[0].toLongOrNull() ?: return null
            val size = parts[2].toLongOrNull() ?: return null
            if (parts.size == LEGACY_FIELDS) return ModelDownloadRecord(relativePath, id, parts[1], size)
            val index = parts[3].toIntOrNull()?.takeIf { it >= 0 } ?: return null
            val wifiOnly = when (parts[4]) {
                "1" -> true
                "0" -> false
                else -> return null
            }
            return try {
                val urls = if (parts[6].isEmpty()) emptyList() else parts[6].split(',').map { URLDecoder.decode(it, "UTF-8") }
                ModelDownloadRecord(
                    relativePath, id, parts[1], size, urls, index, URLDecoder.decode(parts[5], "UTF-8"), wifiOnly
                )
            } catch (e: IllegalArgumentException) {
                null
            }
        }
    }
}

/** Keeps transfer records across process death, keyed by relative path. */
interface ModelDownloadRecordStore {
    fun get(relativePath: String): ModelDownloadRecord?
    fun all(): List<ModelDownloadRecord>
    fun put(record: ModelDownloadRecord)
    fun remove(relativePath: String)
}

class SharedPreferencesModelDownloadRecordStore(context: Context) : ModelDownloadRecordStore {

    private val prefs: SharedPreferences =
        context.getSharedPreferences("eudaemonia_model_downloads", Context.MODE_PRIVATE)

    override fun get(relativePath: String) = ModelDownloadRecord.decode(relativePath, prefs.getString(relativePath, null))

    override fun all(): List<ModelDownloadRecord> =
        prefs.all.mapNotNull { (key, value) -> ModelDownloadRecord.decode(key, value as? String) }

    // commit, not apply: callers run off the main thread and the id must survive a kill right after.
    override fun put(record: ModelDownloadRecord) {
        prefs.edit().putString(record.relativePath, record.encode()).commit()
    }

    override fun remove(relativePath: String) {
        prefs.edit().remove(relativePath).commit()
    }
}
