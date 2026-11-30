package org.hashilabs.eudaemonia

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * The backup rules are a whitelist: only the listed files leave the phone. These tests pin what
 * each kind of backup may carry, so a new file is never backed up by accident.
 */
class BackupRulesTest {

    private data class Rule(val tag: String, val domain: String, val path: String, val requireFlags: String = "")

    private fun resFile(relative: String): File {
        // Gradle runs unit tests from the module directory; the IDE may run them from `android/`.
        val candidates = listOf(File("src/main/res/$relative"), File("app/src/main/res/$relative"))
        return candidates.firstOrNull { it.exists() } ?: error("Missing res/$relative")
    }

    private fun rules(relative: String, section: String? = null): Set<Rule> {
        val document = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(resFile(relative))
        val root = if (section == null) {
            document.documentElement
        } else {
            document.documentElement.getElementsByTagName(section).item(0) as Element
        }
        val children = root.childNodes
        return (0 until children.length).mapNotNull { children.item(it) as? Element }.map {
            Rule(it.tagName, it.getAttribute("domain"), it.getAttribute("path"), it.getAttribute("requireFlags"))
        }.toSet()
    }

    private val database = Rule("include", "root", "app_flutter/default.isar")
    private val preferences = Rule("include", "sharedpref", "FlutterSharedPreferences.xml")
    private val wholeDocuments = Rule("include", "root", "app_flutter/")
    private val transferExcludes = setOf(
        Rule("exclude", "root", "app_flutter/logs/"),
        Rule("exclude", "root", "app_flutter/model_load_in_progress"),
        Rule("exclude", "root", "app_flutter/default.isar.lock"),
    )

    @Test
    fun cloudBackupCarriesOnlyTheDatabaseAndTheSettings() {
        assertEquals(setOf(database, preferences), rules("xml/data_extraction_rules.xml", "cloud-backup"))
    }

    @Test
    fun deviceTransferAlsoCarriesRecordingsInboxesAndTheQueueButNoLogsOrLoadGuard() {
        assertEquals(
            setOf(wholeDocuments, preferences) + transferExcludes,
            rules("xml/data_extraction_rules.xml", "device-transfer"),
        )
    }

    @Test
    fun beforeAndroid9TheOldRulesCarryOnlyTheDatabaseAndTheSettings() {
        // `requireFlags` is not understood below API 28, so the old rules cannot tell a transfer apart.
        assertEquals(setOf(database, preferences), rules("xml/backup_rules.xml"))
    }

    @Test
    fun fromAndroid9ToAndroid11TheDocumentsGoOnlyToATransfer() {
        val d2d = "deviceToDeviceTransfer"
        assertEquals(
            setOf(database, preferences, wholeDocuments.copy(requireFlags = d2d)) + transferExcludes,
            rules("xml-v28/backup_rules.xml"),
        )
    }

    @Test
    fun noRuleNamesModelFilesDownloadRecordsOrExternalStorage() {
        val all = rules("xml/backup_rules.xml") + rules("xml-v28/backup_rules.xml") +
            rules("xml/data_extraction_rules.xml", "cloud-backup") +
            rules("xml/data_extraction_rules.xml", "device-transfer")
        for (rule in all.filter { it.tag == "include" }) {
            assertTrue(rule.toString(), rule.domain == "root" || rule.domain == "sharedpref")
            assertTrue(rule.toString(), !rule.path.contains("model_download"))
        }
    }
}
