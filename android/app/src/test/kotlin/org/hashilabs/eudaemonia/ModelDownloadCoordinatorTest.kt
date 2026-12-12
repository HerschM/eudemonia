package org.hashilabs.eudaemonia

import android.app.DownloadManager
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.security.MessageDigest

class ModelDownloadCoordinatorTest {

    @get:Rule
    val tmp = TemporaryFolder()

    private class FakeStore : ModelDownloadRecordStore {
        val records = linkedMapOf<String, ModelDownloadRecord>()
        override fun get(relativePath: String) = records[relativePath]
        override fun all() = records.values.toList()
        override fun put(record: ModelDownloadRecord) {
            records[record.relativePath] = record
        }
        override fun remove(relativePath: String) {
            records.remove(relativePath)
        }
    }

    private class FakeTransport : ModelDownloadTransport {
        val enqueued = mutableListOf<ModelTransferRequest>()
        val rows = mutableMapOf<Long, DownloadRow>()
        val removed = mutableListOf<Long>()
        var enqueueFailure: RuntimeException? = null
        private var nextId = 100L

        override fun enqueue(request: ModelTransferRequest): Long {
            enqueueFailure?.let { throw it }
            enqueued.add(request)
            val id = nextId++
            rows[id] = DownloadRow(DownloadManager.STATUS_PENDING, 0, 0L, -1L, null)
            return id
        }

        override fun query(downloadId: Long) = rows[downloadId]

        override fun remove(downloadId: Long) {
            removed.add(downloadId)
            rows.remove(downloadId)
        }
    }

    private val content = "model weights".toByteArray()
    private val goodHash =
        MessageDigest.getInstance("SHA-256").digest(content).joinToString("") { "%02x".format(it) }
    private val path = "parakeet/encoder.int8.onnx"

    private lateinit var root: File
    private lateinit var store: FakeStore
    private lateinit var transport: FakeTransport
    private var freeSpace = Long.MAX_VALUE
    private var hashCalls = 0
    private val pendingVerifications = mutableListOf<Runnable>()
    private var runVerificationInline = true
    private var changes = 0
    private val logLines = mutableListOf<String>()
    private lateinit var coordinator: ModelDownloadCoordinator

    @Before
    fun setUp() {
        root = tmp.newFolder("files")
        store = FakeStore()
        transport = FakeTransport()
        val verifier = Sha256Verifier()
        coordinator = ModelDownloadCoordinator(
            rootDir = root,
            store = store,
            transport = transport,
            freeSpaceBytes = { freeSpace },
            hasher = { file -> hashCalls++; verifier.hexDigest(file) },
            runVerification = { task -> if (runVerificationInline) task.run() else pendingVerifications.add(task) },
            onChanged = { changes++ },
            log = { logLines.add(it) }
        )
    }

    private fun request(
        relativePath: String = path,
        sha256: String = goodHash,
        size: Long = content.size.toLong(),
        urls: List<String> = listOf("https://example.org/$relativePath"),
        title: String = "Speech model",
        wifiOnly: Boolean = true
    ) = ModelDownloadRequest(relativePath, urls, sha256, size, title, wifiOnly)

    private val first = "https://first.example/$path"
    private val second = "https://second.example/$path"
    private val third = "https://third.example/$path"

    private fun twoAddresses() = request(urls = listOf(first, second))

    /** Plays DownloadManager giving up on the current transfer. */
    private fun failTransfer(reason: Int) {
        val record = store.records.getValue(path)
        transport.rows[record.downloadId] = DownloadRow(DownloadManager.STATUS_FAILED, reason, 0L, -1L, null)
    }

    private fun stateOf(relativePath: String = path, size: Long = content.size.toLong()) =
        coordinator.status(listOf(ModelFileQuery(relativePath, size))).single()

    /** Plays DownloadManager finishing the transfer: the bytes land in the partial file. */
    private fun completeTransfer(bytes: ByteArray = content) {
        val record = store.records.getValue(path)
        File(root, "model_downloads/$path.part").apply { parentFile!!.mkdirs(); writeBytes(bytes) }
        transport.rows[record.downloadId] =
            DownloadRow(DownloadManager.STATUS_SUCCESSFUL, 0, bytes.size.toLong(), bytes.size.toLong(), null)
    }

    @Test
    fun downloadEnqueuesTransferAndPersistsRecord() {
        assertTrue(coordinator.download(request()))

        val sent = transport.enqueued.single()
        assertEquals("https://example.org/$path", sent.url)
        assertEquals("model_downloads/$path.part", sent.destinationSubPath)
        assertEquals("Speech model", sent.title)
        assertTrue(sent.wifiOnly)
        assertEquals(
            ModelDownloadRecord(
                path, 100L, goodHash, content.size.toLong(), listOf("https://example.org/$path"), 0, "Speech model", true
            ),
            store.records[path]
        )
        assertEquals(ModelFileStateResolver.STATE_QUEUED, stateOf().state)
    }

    @Test
    fun downloadDeletesStalePartialFileFirst() {
        val stale = File(root, "model_downloads/$path.part").apply { parentFile!!.mkdirs(); writeText("old") }

        coordinator.download(request())

        assertFalse(stale.exists())
    }

    @Test
    fun downloadWhileActiveDoesNotEnqueueAgain() {
        coordinator.download(request())

        assertTrue(coordinator.download(request()))

        assertEquals(1, transport.enqueued.size)
    }

    @Test
    fun downloadOfReadyFileDoesNothing() {
        File(root, path).apply { parentFile!!.mkdirs(); writeBytes(content) }

        assertTrue(coordinator.download(request()))

        assertTrue(transport.enqueued.isEmpty())
    }

    @Test
    fun insufficientSpaceRefusesAndReportsFailure() {
        freeSpace = content.size + ModelDownloadCoordinator.SPACE_HEADROOM_BYTES - 1

        assertFalse(coordinator.download(request()))

        assertTrue(transport.enqueued.isEmpty())
        assertTrue(store.records.isEmpty())
        val state = stateOf()
        assertEquals(ModelFileStateResolver.STATE_FAILED, state.state)
        assertEquals("insufficient_space", state.reason)
    }

    @Test
    fun successfulTransferWithGoodHashBecomesReady() {
        coordinator.download(request())
        completeTransfer()

        val state = stateOf()

        assertEquals(ModelFileStateResolver.STATE_READY, state.state)
        assertTrue(File(root, path).readBytes().contentEquals(content))
        assertFalse(File(root, "model_downloads/$path.part").exists())
        assertTrue(store.records.isEmpty())
        assertEquals(listOf(100L), transport.removed)
        assertEquals(1, changes)
    }

    @Test
    fun badHashDeletesFileAndFailsWithChecksum() {
        coordinator.download(request())
        completeTransfer("tampered bits!".toByteArray().copyOf(content.size))

        val state = stateOf()

        assertEquals(ModelFileStateResolver.STATE_FAILED, state.state)
        assertEquals("checksum", state.reason)
        assertFalse(File(root, path).exists())
        assertFalse(File(root, "model_downloads/$path.part").exists())
        assertTrue(store.records.isEmpty())
        assertEquals(1, changes)
    }

    @Test
    fun wrongLengthFailsWithChecksumWithoutHashing() {
        coordinator.download(request())
        completeTransfer(content + 1)

        assertEquals("checksum", stateOf().reason)
        assertEquals(0, hashCalls)
    }

    @Test
    fun checksumFailureIsClearedByNextDownload() {
        coordinator.download(request())
        completeTransfer(ByteArray(content.size))
        assertEquals("checksum", stateOf().reason)

        assertTrue(coordinator.download(request()))

        assertEquals(ModelFileStateResolver.STATE_QUEUED, stateOf().state)
    }

    @Test
    fun unknownDownloadIdIsCancelled() {
        coordinator.download(request())
        transport.rows.clear()

        val state = stateOf()

        assertEquals(ModelFileStateResolver.STATE_FAILED, state.state)
        assertEquals("cancelled", state.reason)
    }

    @Test
    fun failedTransferIsReplacedOnRetry() {
        coordinator.download(request())
        transport.rows[100L] = DownloadRow(DownloadManager.STATUS_FAILED, 404, 0L, -1L, null)
        assertEquals("http_404", stateOf().reason)

        assertTrue(coordinator.download(request()))

        assertEquals(listOf(100L), transport.removed)
        assertEquals(101L, store.records.getValue(path).downloadId)
    }

    @Test
    fun doubleReconcileVerifiesOnce() {
        runVerificationInline = false
        coordinator.download(request())
        completeTransfer()

        coordinator.reconcile()
        coordinator.reconcile()
        assertEquals(ModelFileStateResolver.STATE_VERIFYING, stateOf().state)

        assertEquals(1, pendingVerifications.size)
        pendingVerifications.removeAt(0).run()
        coordinator.reconcile()

        assertTrue(pendingVerifications.isEmpty())
        assertEquals(1, hashCalls)
        assertEquals(ModelFileStateResolver.STATE_READY, stateOf().state)
    }

    @Test
    fun cancelDuringVerificationDiscardsTheResult() {
        runVerificationInline = false
        coordinator.download(request())
        completeTransfer()
        coordinator.reconcile()

        coordinator.cancel(path)
        pendingVerifications.removeAt(0).run()

        assertFalse(File(root, path).exists())
        assertEquals(ModelFileStateResolver.STATE_ABSENT, stateOf().state)
    }

    @Test
    fun cancelRemovesTransferPartialAndRecord() {
        coordinator.download(request())
        val partial = File(root, "model_downloads/$path.part").apply { parentFile!!.mkdirs(); writeText("half") }

        coordinator.cancel(path)

        assertEquals(listOf(100L), transport.removed)
        assertFalse(partial.exists())
        assertTrue(store.records.isEmpty())
        assertEquals(ModelFileStateResolver.STATE_ABSENT, stateOf().state)
    }

    @Test
    fun deleteRemovesFinalFile() {
        val finalFile = File(root, path).apply { parentFile!!.mkdirs(); writeBytes(content) }
        assertEquals(ModelFileStateResolver.STATE_READY, stateOf().state)

        coordinator.delete(path)

        assertFalse(finalFile.exists())
        assertEquals(ModelFileStateResolver.STATE_ABSENT, stateOf().state)
    }

    @Test
    fun statusKeepsRequestOrder() {
        File(root, "b.gguf").writeBytes(content)

        val states = coordinator.status(
            listOf(ModelFileQuery("a.gguf", content.size.toLong()), ModelFileQuery("b.gguf", content.size.toLong()))
        )

        assertEquals(listOf("a.gguf", "b.gguf"), states.map { it.relativePath })
        assertEquals(listOf("absent", "ready"), states.map { it.state })
    }

    @Test
    fun pathsEscapingTheFilesDirAreRejected() {
        val bad = listOf(
            "../evil.gguf", "/etc/passwd", "a/../../b", "a/./b", "a//b", "", "a\\b",
            "model_downloads/x.gguf", "parakeet/"
        )
        for (relativePath in bad) {
            assertThrows("download $relativePath", IllegalArgumentException::class.java) {
                coordinator.download(request(relativePath = relativePath))
            }
            assertThrows("status $relativePath", IllegalArgumentException::class.java) {
                coordinator.status(listOf(ModelFileQuery(relativePath, 1L)))
            }
            assertThrows("cancel $relativePath", IllegalArgumentException::class.java) {
                coordinator.cancel(relativePath)
            }
            assertThrows("delete $relativePath", IllegalArgumentException::class.java) {
                coordinator.delete(relativePath)
            }
        }
        assertTrue(transport.enqueued.isEmpty())
    }

    @Test
    fun malformedDownloadArgumentsAreRejected() {
        assertThrows(IllegalArgumentException::class.java) { coordinator.download(request(sha256 = "abc")) }
        assertThrows(IllegalArgumentException::class.java) { coordinator.download(request(size = 0L)) }
        assertNull(store.records[path])
    }

    @Test
    fun recordEncodingRoundTrips() {
        val record = ModelDownloadRecord(path, 42L, goodHash, 1_234_567_890_123L)

        assertEquals(record, ModelDownloadRecord.decode(path, record.encode()))
        assertNull(ModelDownloadRecord.decode(path, "garbage"))
        assertNull(ModelDownloadRecord.decode(path, null))
    }
    // ---- Second download source (Round 8, decision 16) ----

    @Test
    fun everySourceFaultMovesToTheNextAddressAndTheFileKeepsDownloading() {
        val reasons = listOf(
            DownloadManager.ERROR_HTTP_DATA_ERROR,
            DownloadManager.ERROR_UNHANDLED_HTTP_CODE,
            DownloadManager.ERROR_TOO_MANY_REDIRECTS,
            DownloadManager.ERROR_CANNOT_RESUME,
            400, 404, 416, 500, 503
        )
        for (reason in reasons) {
            coordinator.download(twoAddresses())
            failTransfer(reason)

            val state = stateOf()

            assertEquals("reason $reason", ModelFileStateResolver.STATE_QUEUED, state.state)
            assertNull("reason $reason", state.reason)
            assertEquals("reason $reason", second, transport.enqueued.last().url)
            assertEquals("reason $reason", 1, store.records.getValue(path).urlIndex)

            coordinator.cancel(path)
            transport.enqueued.clear()
        }
    }

    @Test
    fun theNextAddressKeepsTheDestinationTheTitleAndTheNetworkChoice() {
        coordinator.download(request(urls = listOf(first, second), title = "Language model", wifiOnly = false))
        failTransfer(503)
        stateOf()

        val sent = transport.enqueued.last()

        assertEquals(second, sent.url)
        assertEquals("model_downloads/$path.part", sent.destinationSubPath)
        assertEquals("Language model", sent.title)
        assertFalse(sent.wifiOnly)
    }

    @Test
    fun movingOnRemovesTheFailedTransferAndItsPartialFile() {
        coordinator.download(twoAddresses())
        val partial = File(root, "model_downloads/$path.part").apply { parentFile!!.mkdirs(); writeText("half") }
        failTransfer(503)

        stateOf()

        assertEquals(listOf(100L), transport.removed)
        assertFalse(partial.exists())
        assertEquals(101L, store.records.getValue(path).downloadId)
        assertEquals(2, transport.enqueued.size)
    }

    @Test
    fun reconcileAloneMovesToTheNextAddress() {
        coordinator.download(twoAddresses())
        failTransfer(502)

        coordinator.reconcile()

        assertEquals(second, transport.enqueued.last().url)
        assertEquals(1, store.records.getValue(path).urlIndex)
    }

    @Test
    fun aFailureThatIsNotTheSourcesFaultIsReportedAsBeforeWithoutMovingOn() {
        val cases = mapOf(
            DownloadManager.ERROR_INSUFFICIENT_SPACE to "insufficient_space",
            DownloadManager.ERROR_DEVICE_NOT_FOUND to "file_error",
            DownloadManager.ERROR_FILE_ERROR to "file_error",
            DownloadManager.ERROR_FILE_ALREADY_EXISTS to "file_error",
            // Android's own endings (a cancel from its download notification among them).
            DownloadManager.ERROR_UNKNOWN to "unknown"
        )
        for ((reason, expected) in cases) {
            coordinator.download(twoAddresses())
            failTransfer(reason)

            val state = stateOf()

            assertEquals("reason $reason", ModelFileStateResolver.STATE_FAILED, state.state)
            assertEquals("reason $reason", expected, state.reason)
            assertEquals("reason $reason", 1, transport.enqueued.size)
            assertEquals("reason $reason", 0, store.records.getValue(path).urlIndex)
            assertTrue("reason $reason", transport.removed.isEmpty())

            coordinator.cancel(path)
            transport.enqueued.clear()
            transport.removed.clear()
        }
    }

    @Test
    fun theLastAddressFailingIsReportedAsAFailureIs() {
        coordinator.download(twoAddresses())
        failTransfer(404)
        stateOf()
        failTransfer(503)

        val state = stateOf()

        assertEquals(ModelFileStateResolver.STATE_FAILED, state.state)
        assertEquals("http_503", state.reason)
        assertEquals(2, transport.enqueued.size)
        assertEquals(1, store.records.getValue(path).urlIndex)
    }

    @Test
    fun aDataErrorAtTheLastAddressIsReportedAsUnknownAsBefore() {
        coordinator.download(twoAddresses())
        failTransfer(DownloadManager.ERROR_HTTP_DATA_ERROR)
        stateOf()
        failTransfer(DownloadManager.ERROR_HTTP_DATA_ERROR)

        assertEquals("unknown", stateOf().reason)
        assertEquals(2, transport.enqueued.size)
    }

    @Test
    fun aListOfOneAddressBehavesAsBefore() {
        coordinator.download(request())
        failTransfer(503)

        val state = stateOf()

        assertEquals(ModelFileStateResolver.STATE_FAILED, state.state)
        assertEquals("http_503", state.reason)
        assertEquals(1, transport.enqueued.size)
        assertTrue(transport.removed.isEmpty())
        assertTrue(logLines.isEmpty())
    }

    @Test
    fun aWrongCopyAtAnAddressMovesOnAndAfterTheLastAddressIsReportedAsAChecksumFailure() {
        coordinator.download(twoAddresses())
        completeTransfer(ByteArray(content.size))

        val moved = stateOf()

        assertEquals(ModelFileStateResolver.STATE_QUEUED, moved.state)
        assertEquals(second, transport.enqueued.last().url)
        assertEquals(1, store.records.getValue(path).urlIndex)
        assertFalse(File(root, "model_downloads/$path.part").exists())
        assertFalse(File(root, path).exists())
        assertEquals(listOf(100L), transport.removed.take(1))

        completeTransfer(ByteArray(content.size))

        val failed = stateOf()

        assertEquals(ModelFileStateResolver.STATE_FAILED, failed.state)
        assertEquals("checksum", failed.reason)
        assertFalse(File(root, path).exists())
        assertFalse(File(root, "model_downloads/$path.part").exists())
        assertTrue(store.records.isEmpty())
        assertEquals(2, transport.enqueued.size)
    }

    @Test
    fun aWrongSizeAtAnAddressMovesOnWithoutHashing() {
        coordinator.download(twoAddresses())
        completeTransfer(content + 1)

        assertEquals(ModelFileStateResolver.STATE_QUEUED, stateOf().state)
        assertEquals(second, transport.enqueued.last().url)

        completeTransfer(content + 1)

        assertEquals("checksum", stateOf().reason)
        assertEquals(0, hashCalls)
    }

    @Test
    fun aFileErrorWhileVerifyingDoesNotMoveOn() {
        coordinator.download(twoAddresses())
        completeTransfer()
        File(root, "model_downloads/$path.part").delete()

        val state = stateOf()

        assertEquals(ModelFileStateResolver.STATE_FAILED, state.state)
        assertEquals("file_error", state.reason)
        assertEquals(1, transport.enqueued.size)
    }

    @Test
    fun successOnTheSecondAddressEndsAsANormalSuccess() {
        coordinator.download(twoAddresses())
        failTransfer(404)
        stateOf()
        completeTransfer()

        val state = stateOf()

        assertEquals(ModelFileStateResolver.STATE_READY, state.state)
        assertTrue(File(root, path).readBytes().contentEquals(content))
        assertFalse(File(root, "model_downloads/$path.part").exists())
        assertTrue(store.records.isEmpty())
        assertEquals(listOf(100L, 101L), transport.removed)
        assertEquals(1, changes)
    }

    @Test
    fun threeAddressesAreTriedInOrderUntilOneServesAGoodCopy() {
        coordinator.download(request(urls = listOf(first, second, third)))
        failTransfer(404)
        assertEquals(ModelFileStateResolver.STATE_QUEUED, stateOf().state)
        completeTransfer(ByteArray(content.size))
        assertEquals(ModelFileStateResolver.STATE_QUEUED, stateOf().state)
        assertEquals(2, store.records.getValue(path).urlIndex)
        completeTransfer()

        assertEquals(ModelFileStateResolver.STATE_READY, stateOf().state)
        assertEquals(listOf(first, second, third), transport.enqueued.map { it.url })
        assertTrue(store.records.isEmpty())
    }

    @Test
    fun theUsersCancelDuringTheSecondAddressCancelsTheWholeDownload() {
        coordinator.download(twoAddresses())
        failTransfer(503)
        stateOf()

        coordinator.cancel(path)

        assertEquals(listOf(100L, 101L), transport.removed)
        assertTrue(store.records.isEmpty())
        assertEquals(ModelFileStateResolver.STATE_ABSENT, stateOf().state)
        coordinator.reconcile()
        assertEquals(2, transport.enqueued.size)
    }

    @Test
    fun aTransferThatVanishedDuringTheSecondAddressIsCancelledNotRetried() {
        coordinator.download(twoAddresses())
        failTransfer(503)
        stateOf()
        transport.rows.remove(101L)

        val state = stateOf()

        assertEquals(ModelFileStateResolver.STATE_FAILED, state.state)
        assertEquals("cancelled", state.reason)
        assertEquals(2, transport.enqueued.size)
    }

    @Test
    fun aDownloadWhileTheSecondAddressIsRunningDoesNotRestart() {
        coordinator.download(twoAddresses())
        failTransfer(503)
        stateOf()

        assertTrue(coordinator.download(twoAddresses()))

        assertEquals(2, transport.enqueued.size)
        assertEquals(1, store.records.getValue(path).urlIndex)
    }

    @Test
    fun aNewDownloadAfterAFailureStartsAgainFromTheFirstAddress() {
        coordinator.download(twoAddresses())
        failTransfer(404)
        stateOf()
        failTransfer(500)
        assertEquals("http_500", stateOf().reason)

        assertTrue(coordinator.download(twoAddresses()))

        assertEquals(first, transport.enqueued.last().url)
        assertEquals(3, transport.enqueued.size)
        val record = store.records.getValue(path)
        assertEquals(0, record.urlIndex)
        assertEquals(102L, record.downloadId)
        assertEquals(listOf(100L, 101L), transport.removed)
        assertEquals(ModelFileStateResolver.STATE_QUEUED, stateOf().state)
    }

    @Test
    fun aNewDownloadAfterAChecksumFailureStartsAgainFromTheFirstAddress() {
        coordinator.download(twoAddresses())
        completeTransfer(ByteArray(content.size))
        stateOf()
        completeTransfer(ByteArray(content.size))
        assertEquals("checksum", stateOf().reason)

        assertTrue(coordinator.download(twoAddresses()))

        assertEquals(first, transport.enqueued.last().url)
        assertEquals(0, store.records.getValue(path).urlIndex)
    }

    @Test
    fun anAddressThatCannotBeStartedLeavesTheFailureAsItWas() {
        coordinator.download(twoAddresses())
        transport.enqueueFailure = IllegalArgumentException("unsupported")
        failTransfer(503)

        val state = stateOf()

        assertEquals(ModelFileStateResolver.STATE_FAILED, state.state)
        assertEquals("http_503", state.reason)
        assertTrue(store.records.isEmpty())
        assertEquals(1, transport.enqueued.size)
    }

    @Test
    fun theSwitchIsLoggedOnceWithoutTheAddress() {
        coordinator.download(
            request(urls = listOf("https://a.example/f?token=SECRET1", "https://b.example/f?token=SECRET2"))
        )
        failTransfer(503)

        stateOf()
        stateOf()

        val line = logLines.single()
        assertTrue(line, path in line)
        assertTrue(line, "index 1" in line)
        assertTrue(line, "503" in line)
        for (secret in listOf("https", "example", "token", "SECRET")) {
            assertFalse("$secret in: $line", secret in line)
        }
    }

    @Test
    fun addressListsThatAreEmptyOrHaveABlankEntryAreRejected() {
        assertThrows(IllegalArgumentException::class.java) { coordinator.download(request(urls = emptyList())) }
        assertThrows(IllegalArgumentException::class.java) { coordinator.download(request(urls = listOf(first, " "))) }
        assertTrue(transport.enqueued.isEmpty())
        assertTrue(store.records.isEmpty())
    }

    @Test
    fun aRecordWrittenByTheReleasedAppStillDecodesAsASingleAddressDownload() {
        val old = ModelDownloadRecord.decode(path, "100|$goodHash|${content.size}")

        assertEquals(ModelDownloadRecord(path, 100L, goodHash, content.size.toLong()), old)
        assertEquals(emptyList<String>(), old!!.urls)
        assertEquals(0, old.urlIndex)
    }

    @Test
    fun aDownloadStartedByTheReleasedAppFailsAsBeforeAndFinishesAsBefore() {
        store.put(ModelDownloadRecord.decode(path, "100|$goodHash|${content.size}")!!)
        transport.rows[100L] = DownloadRow(DownloadManager.STATUS_FAILED, 503, 0L, -1L, null)

        val failed = stateOf()

        assertEquals(ModelFileStateResolver.STATE_FAILED, failed.state)
        assertEquals("http_503", failed.reason)
        assertTrue(transport.enqueued.isEmpty())

        File(root, "model_downloads/$path.part").apply { parentFile!!.mkdirs(); writeBytes(content) }
        transport.rows[100L] =
            DownloadRow(DownloadManager.STATUS_SUCCESSFUL, 0, content.size.toLong(), content.size.toLong(), null)

        assertEquals(ModelFileStateResolver.STATE_READY, stateOf().state)
        assertTrue(store.records.isEmpty())
    }

    @Test
    fun aRecordWithAddressesRoundTripsWhateverTheTextHolds() {
        val record = ModelDownloadRecord(
            relativePath = path,
            downloadId = 7L,
            sha256 = goodHash,
            sizeBytes = 5L,
            urls = listOf("https://a.example/f?x=1,2|3&y=%7C", "https://b.example/\u00e9 f"),
            urlIndex = 1,
            title = "T\u00eftle | with, separators",
            wifiOnly = false
        )

        assertEquals(record, ModelDownloadRecord.decode(path, record.encode()))
        assertEquals(ModelDownloadRecord(path, 1L, goodHash, 5L), ModelDownloadRecord.decode(path, ModelDownloadRecord(path, 1L, goodHash, 5L).encode()))
    }

    @Test
    fun malformedRecordsAreIgnored() {
        for (encoded in listOf("100|$goodHash", "100|$goodHash|5|0", "100|$goodHash|5|0|1", "100|$goodHash|5|x|1||", "100|$goodHash|5|-1|1||", "x|$goodHash|5|0|1||")) {
            assertNull(encoded, ModelDownloadRecord.decode(path, encoded))
        }
    }
}
