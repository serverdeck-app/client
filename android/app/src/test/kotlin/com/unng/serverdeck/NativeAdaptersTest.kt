package com.unng.serverdeck

import org.junit.Assert.*
import org.junit.Test
import org.junit.Rule
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayInputStream
import java.io.File
import java.io.RandomAccessFile
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import javax.crypto.spec.SecretKeySpec

class NativeAdaptersTest {
    @get:Rule val temp = TemporaryFolder()
    private fun fails(code: String, body: () -> Unit) {
        try { body(); fail("Expected $code") } catch (e: NativeFailure) { assertEquals(code, e.code) }
    }
    private val key = SecretKeySpec(ByteArray(32) { (it + 1).toByte() }, "AES")
    private fun box() = LocalEnvelope { key }
    @Test fun envelopeRoundTripAndNonce() {
        val bytes = byteArrayOf(0, 1, -1, 19)
        val a = box().protect(bytes, "credential.v1:test")
        val b = box().protect(bytes, "credential.v1:test")
        assertFalse(a.contentEquals(b))
        assertArrayEquals(bytes, box().unprotect(a, "credential.v1:test"))
        assertArrayEquals(byteArrayOf(0, 1, -1, 19), bytes)
        assertEquals(33 + bytes.size, a.size)
        assertEquals(33, box().protect(byteArrayOf(), "receipt-hmac.v1").size)
    }
    @Test fun envelopePurposeKeyAndTamperingAreAuthenticated() {
        val encrypted = box().protect(byteArrayOf(1, 2), "purpose:A")
        fails("PROTECTION_UNAVAILABLE") { box().unprotect(encrypted, "purpose:B") }
        val other = LocalEnvelope { SecretKeySpec(ByteArray(32) { 9 }, "AES") }
        fails("PROTECTION_UNAVAILABLE") { other.unprotect(encrypted, "purpose:A") }
        for (index in listOf(0, 4, 5, encrypted.lastIndex)) {
            val bad = encrypted.clone(); bad[index] = (bad[index].toInt() xor 1).toByte()
            fails("PROTECTION_UNAVAILABLE") { box().unprotect(bad, "purpose:A") }
        }
    }
    @Test fun envelopeLimitsAndPurposes() {
        val max = ByteArray(NativeLimits.secretBytes) { 17 }
        assertArrayEquals(max, box().unprotect(box().protect(max, "valid"), "valid"))
        fails("INVALID_ARGUMENT") { box().protect(ByteArray(max.size + 1), "valid") }
        for (purpose in listOf("", "x".repeat(129), "bad\u0000", "非ASCII")) {
            fails("INVALID_ARGUMENT") { box().protect(byteArrayOf(1), purpose) }
        }
        fails("PROTECTION_UNAVAILABLE") { box().unprotect(ByteArray(32), "valid") }
        fails("PROTECTION_UNAVAILABLE") { box().unprotect(ByteArray(NativeLimits.protectedBytes + 1), "valid") }
    }
    @Test fun startupDoesNotReplaceMissingExistingKey() {
        var creates = 0
        var current: javax.crypto.SecretKey? = null
        val store = object: LocalKeyStore {
            override fun load() = current
            override fun create(): javax.crypto.SecretKey { creates++; current = key; return key }
        }
        fails("PROTECTION_UNAVAILABLE") { LocalKeys(store) { true }.prepare() }
        assertEquals(0, creates)
        val keys = LocalKeys(store) { false }
        keys.prepare(); keys.prepare(); assertEquals(1, creates)
        current = null
        fails("PROTECTION_UNAVAILABLE") { keys.key() }
        assertEquals(1, creates)
    }
    @Test fun boundedPickerPreservesExactBytesAndCloses() {
        var closed = false
        val bytes = ByteArray(NativeLimits.secretBytes) { it.toByte() }
        val stream = object: ByteArrayInputStream(bytes) { override fun close() { closed = true; super.close() } }
        assertArrayEquals(bytes, readPickedBytes(stream) {})
        assertTrue(closed)
    }
    @Test fun pickerOversizeErrorAndCancelNeverReturnPartialContent() {
        var closed = false
        val stream = object: ByteArrayInputStream(ByteArray(NativeLimits.secretBytes + 1)) {
            override fun close() { closed = true; super.close() }
        }
        fails("INVALID_ARGUMENT") { readPickedBytes(stream) {} }
        assertTrue(closed)
        fails("CANCELLED") { readPickedBytes(ByteArrayInputStream(byteArrayOf(1))) { throw NativeFailure("CANCELLED") } }
        fails("KEY_PICK_UNAVAILABLE") { readPickedBytes(object: java.io.InputStream() {
            override fun read(): Int = throw java.io.IOException("synthetic private error")
        }) {} }
    }
    @Test fun browserWhitelistAndExactOrigin() {
        for (path in listOf("/devices", "/account", "/activate", "/activate?user_code=ABCDEFGHJK")) {
            assertEquals("https://sync.example.test$path", servicePage("https://sync.example.test", "https://sync.example.test$path"))
        }
        for (uri in listOf("https://other.test/devices", "http://sync.example.test/devices", "https://sync.example.test/devices?token=secret", "https://sync.example.test/activate?user_code=ABCDEFGHIJ", "https://sync.example.test/activate?user_code=ABCDEFGHJK&x=y", "https://sync.example.test/%64evices", "https://sync.example.test/devices#", "https://u@sync.example.test/devices", "file:///devices")) {
            fails("INVALID_ARGUMENT") { servicePage("https://sync.example.test", uri) }
        }
        for (origin in listOf("https://0x", "https://127.1", "https://sync.example.test:443", "https://SYNC.example.test", "https://sync.example.test/")) {
            fails("INVALID_ARGUMENT") { servicePage(origin, "$origin/devices") }
        }
        assertEquals("https://[::1]:8443/devices", servicePage("https://[::1]:8443", "https://[::1]:8443/devices"))
    }
    private class TestIo: MetadataIo {
        val events = mutableListOf<String>()
        var failCurrent = false
        var failDirectory: String? = null
        override fun syncFile(file: File) { events.add("file:" + file.name); RandomAccessFile(file, "rw").use { it.fd.sync() } }
        override fun syncDirectory(file: File) {
            events.add("dir:" + file.name)
            if (failDirectory == file.name) { failDirectory = null; throw java.io.IOException("synthetic directory sync failure") }
        }
        override fun rename(source: File, target: File) {
            if (target.name == "CURRENT.json" && failCurrent) throw java.io.IOException("synthetic rename failure")
            events.add("rename:" + target.name)
            Files.move(source.toPath(), target.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
        }
    }
    private val id = "00000000-0000-4000-8000-000000000001"
    @Test fun publicationGuardMatchesDartAndReplacesOnlyCurrent() {
        fun expected(version: Int) =
            """{"publicationVersion":$version,"formatVersion":2,"storeId":"$id","relativeDirectory":"stores/$id"}""".toByteArray(Charsets.UTF_8)
        val fresh = expected(4)
        assertArrayEquals(fresh, publicationBytes(id))
        for (version in listOf(1, 2, 3)) {
            val root = temp.newFolder("guard-$version")
            val dir = File(root, "data/stores/$id").apply { mkdirs() }
            val db = File(dir, "serverdeck.isar").apply { writeBytes(byteArrayOf(7)) }
            val current = File(root, "data/CURRENT.json").apply { writeBytes(expected(version)) }
            val io = TestIo()
            val metadata = AtomicMetadata(root, io)
            io.failCurrent = true
            fails("STORAGE_IO") { metadata.flushAtomic("data/CURRENT.json", fresh) }
            assertArrayEquals(expected(version), current.readBytes())
            io.failCurrent = false
            repeat(2) { metadata.flushAtomic("data/CURRENT.json", fresh) }
            for (path in listOf("data/CURRENT.json", "data/publish/$id")) {
                for (bytes in listOf(expected(version), expected(5), fresh + byteArrayOf(10))) {
                    fails("INVALID_ARGUMENT") { metadata.flushAtomic(path, bytes) }
                }
            }
            assertArrayEquals(fresh, current.readBytes())
            assertArrayEquals(byteArrayOf(7), db.readBytes())
        }
    }
    @Test fun metadataFlushPublishAndRetryNeverInventEmptyData() {
        val root = temp.newFolder("workspace"); val io = TestIo(); val metadata = AtomicMetadata(root, io)
        assertFalse(metadata.hasPersistentData())
        val staging = File(root, "data/staging-$id"); staging.mkdirs()
        File(staging, "serverdeck.isar").writeBytes(byteArrayOf(3, 5, 7))
        assertTrue(metadata.hasPersistentData())
        metadata.flushAtomic("data/flush/$id", byteArrayOf())
        assertFalse(File(root, "data/CURRENT.json").exists())
        io.failCurrent = true
        fails("STORAGE_IO") { metadata.flushAtomic("data/publish/$id", publicationBytes(id)) }
        assertFalse(File(root, "data/CURRENT.json").exists())
        assertArrayEquals(byteArrayOf(3, 5, 7), File(root, "data/stores/$id/serverdeck.isar").readBytes())
        io.failCurrent = false
        metadata.flushAtomic("data/publish/$id", publicationBytes(id))
        assertArrayEquals(publicationBytes(id), File(root, "data/CURRENT.json").readBytes())
        assertTrue(io.events.indexOf("file:serverdeck.isar") < io.events.indexOf("rename:$id"))
        assertTrue(io.events.indexOf("rename:$id") < io.events.indexOf("rename:CURRENT.json"))
    }
    @Test fun metadataRejectsTraversalMismatchedManifestAndMissingOrAmbiguousSources() {
        val root = temp.newFolder("workspace"); val metadata = AtomicMetadata(root, TestIo())
        fails("INVALID_ARGUMENT") { metadata.flushAtomic("../outside", byteArrayOf()) }
        fails("INVALID_ARGUMENT") { metadata.flushAtomic("data/publish/$id", publicationBytes("00000000-0000-4000-8000-000000000002")) }
        fails("STORAGE_IO") { metadata.flushAtomic("data/publish/$id", publicationBytes(id)) }
        File(root,"data/staging-$id").mkdirs(); File(root,"data/stores/$id").mkdirs()
        fails("STORAGE_IO") { metadata.flushAtomic("data/publish/$id", publicationBytes(id)) }
        fails("INVALID_ARGUMENT") { metadata.flushAtomic("data/flush/$id", byteArrayOf(1)) }
    }
    @Test fun metadataFailurePreservesPreviousCurrent() {
        val root=temp.newFolder("workspace"); val io=TestIo(); val metadata=AtomicMetadata(root,io)
        File(root,"data/staging-$id").mkdirs()
        metadata.flushAtomic("data/publish/$id",publicationBytes(id))
        val another="00000000-0000-4000-8000-000000000002"
        File(root,"data/staging-$another").mkdirs(); io.failCurrent=true
        fails("STORAGE_IO") { metadata.flushAtomic("data/publish/$another",publicationBytes(another)) }
        assertArrayEquals(publicationBytes(id),File(root,"data/CURRENT.json").readBytes())
    }
    @Test fun pickerGateRejectsStalledReadReplacementAndStaleSelectorResults() {
        val gate=PickerGate(); val first=gate.reserve()
        fails("RESOURCE_EXHAUSTED") { gate.reserve() }
        gate.beginRead(first); gate.cancel(first)
        fails("CANCELLED") { first.check() }
        fails("RESOURCE_EXHAUSTED") { gate.reserve() }
        gate.readFinished(first)
        val second=gate.reserve()
        assertNotEquals(first.code,second.code)
        assertFalse(gate.finish(first))
        gate.beginRead(second); gate.readFinished(second)
        assertTrue(gate.finish(second))
        val third=gate.reserve(); gate.close()
        fails("CANCELLED") { third.check() }
        fails("SHUTTING_DOWN") { gate.reserve() }
    }
    @Test fun exclusiveWorkspaceLeaseCanOnlyBeReacquiredAfterClose() {
        val root=temp.newFolder("lease")
        val first=WorkspaceLease.acquire(root)
        fails("RESOURCE_EXHAUSTED") { WorkspaceLease.acquire(root) }
        first.close(); first.close()
        WorkspaceLease.acquire(root).close()
    }
    @Test fun metadataRejectsOversizeAndTooManySyntheticStoreEntries() {
        val root=temp.newFolder("many"); val metadata=AtomicMetadata(root,TestIo())
        fails("INVALID_ARGUMENT") { metadata.flushAtomic("data/CURRENT.json",ByteArray(8193)) }
        val staging=File(root,"data/staging-$id"); staging.mkdirs()
        repeat(129) { File(staging,"synthetic-$it").writeBytes(byteArrayOf(1)) }
        fails("RESOURCE_EXHAUSTED") { metadata.flushAtomic("data/flush/$id",byteArrayOf()) }
        assertFalse(File(root,"data/CURRENT.json").exists())
    }

    @Test fun pickerReadBudgetSurvivesOldOwnerCancellationAndRejectsStaleRelease() {
        val first=PickTicket(1); val second=PickTicket(2)
        try {
            assertTrue(PickerReadBudget.reserve(first)); first.cancelled.set(true)
            assertTrue(PickerReadBudget.busy()); assertFalse(PickerReadBudget.reserve(second))
            PickerReadBudget.release(second); assertTrue(PickerReadBudget.busy())
            PickerReadBudget.release(first); assertTrue(PickerReadBudget.reserve(second))
            PickerReadBudget.release(first); assertTrue(PickerReadBudget.busy())
        } finally { PickerReadBudget.release(first); PickerReadBudget.release(second) }
        assertFalse(PickerReadBudget.busy())
    }

    @Test fun metadataRetryAfterRenameFailureReprovesBothParentSyncsBeforeCurrent() {
        for (failed in listOf("stores", "data")) {
            val root=temp.newFolder("parent-$failed"); val io=TestIo(); val metadata=AtomicMetadata(root,io)
            val staging=File(root,"data/staging-$id"); staging.mkdirs()
            File(staging,"synthetic.isar").writeBytes(byteArrayOf(1,2,3))
            io.failDirectory=failed
            fails("STORAGE_IO") { metadata.flushAtomic("data/publish/$id",publicationBytes(id)) }
            assertTrue(File(root,"data/stores/$id").isDirectory)
            assertFalse(File(root,"data/CURRENT.json").exists())
            io.events.clear()
            metadata.flushAtomic("data/publish/$id",publicationBytes(id))
            val current=io.events.indexOf("rename:CURRENT.json")
            assertTrue(current > 0)
            for (parent in listOf("stores","data")) {
                val synced=io.events.indexOf("dir:$parent")
                assertTrue("$parent sync must precede CURRENT on retry", synced >= 0 && synced < current)
            }
            assertArrayEquals(publicationBytes(id),File(root,"data/CURRENT.json").readBytes())
        }
    }
    @Test fun processCodesRejectOldOwnerSelectorAndCancelResultsWithoutReuse() {
        val oldGate=PickerGate(); val old=oldGate.reserve()
        oldGate.cancel(old); oldGate.close()
        val newGate=PickerGate(); val current=newGate.reserve()
        assertNotEquals(old.code,current.code)
        assertFalse(newGate.acceptsResult(old.code))
        // Native dispatch rejects a stale success or CANCEL before interpreting it.
        if (newGate.acceptsResult(old.code)) newGate.cancel(current)
        assertTrue(newGate.acceptsResult(current.code))
        assertTrue(newGate.finish(current))
        assertFalse(oldGate.acceptsResult(current.code))
    }

    @Test fun boundedProcessCodeAllocatorFailsWithoutWrapping() {
        val codes=PickerCodes(0x5300,0x5301)
        val first=PickerGate(codes); first.cancel(first.reserve())
        val second=PickerGate(codes); second.cancel(second.reserve())
        fails("RESOURCE_EXHAUSTED") { PickerGate(codes).reserve() }
    }


    private open class Document(size: Long? = 0) : SafDocument {
        var row: SafSnapshot? = SafSnapshot("content://test/doc/1", "test", "1", "download (1).bin", size, 1)
        var queries = 0
        var opened = 0
        var closed = 0
        var cancelled = 0
        var failOpen = false
        var failClose = false
        var denied = false
        var bytes = byteArrayOf()
        var afterPermission: () -> Unit = {}
        var afterInput: () -> Unit = {}
        val sink = java.io.ByteArrayOutputStream()

        override fun query(beforeQuery: () -> Unit): SafSnapshot? {
            afterPermission()
            beforeQuery()
            queries++
            if (denied) throw SecurityException("synthetic private provider data")
            return row
        }

        override fun input(): java.io.InputStream {
            opened++
            afterInput()
            return object : ByteArrayInputStream(bytes) {
                override fun close() { closed++; super.close() }
            }
        }

        override fun output(): java.io.OutputStream {
            opened++
            if (failOpen) throw java.io.IOException()
            return object : java.io.FilterOutputStream(sink) {
                override fun close() {
                    closed++
                    if (failClose) throw java.io.IOException()
                    super.close()
                }
            }
        }
        override fun cancel() { cancelled++ }
    }

    @Test fun safWaitsForActivityAndFocusBeforeQueryAndAgainForSingleDelivery() {
        for (upload in listOf(true, false)) {
            val provider = Document()
            val ticket = PickTicket(1)
            val foreground = SafForeground()
            val selection = SafSelection(ticket, foreground) { 0L }
            val transfer = SafTransfer(ticket, upload, provider)
            val io = ArrayDeque<Runnable>()
            val main = ArrayDeque<Runnable>()
            val worker = FileWorker(ticket, transfer, { main.add(it) }, { io.add(it) }, { it.run() })
            var deliveries = 0
            fun advance() {
                selection.advance(provider, submit = {
                    worker.run("pick", emptyMap<String, Any>(), selection) { result, error ->
                        assertNull(error)
                        selection.completed(result as Map<*, *>?)
                        advance()
                    }
                }, deliver = {
                    assertEquals(selection.token, it["token"])
                    deliveries++
                })
            }
            fun lifecycle(resumed: Boolean, focused: Boolean) {
                foreground.update(resumed, focused)
                advance()
            }
            try {
                advance()
                lifecycle(false, true)
                lifecycle(true, false)
                assertTrue(io.isEmpty())
                lifecycle(true, true)
                lifecycle(true, true)
                assertEquals(1, io.size)
                // Focus lost while the worker was queued.
                lifecycle(true, false)
                io.removeFirst().run()
                main.removeFirst().run()
                assertTrue(io.isEmpty())
                assertEquals(0, provider.queries)
                // A permission check can also outlive foreground admission.
                lifecycle(true, true)
                provider.afterPermission = { lifecycle(true, false) }
                io.removeFirst().run()
                main.removeFirst().run()
                assertEquals(0, provider.queries)
                provider.afterPermission = {}
                lifecycle(true, true)
                io.removeFirst().run()
                lifecycle(true, false)
                main.removeFirst().run()
                assertNull(selection.token)
                assertEquals(0, deliveries)
                lifecycle(true, true)
                lifecycle(true, false)
                lifecycle(true, true)
                assertTrue(io.isEmpty())
                assertEquals(1, deliveries)
                assertEquals(1, provider.queries)
                assertEquals(0, provider.opened)
            } finally { worker.retire(success = false) }
        }
    }

    @Test fun safRevokedSelectionNeverStartsOrDeliversOnFocusGain() {
        val provider = Document()
        val gate = PickerGate()
        val ticket = gate.reserve()
        val foreground = SafForeground()
        val selection = SafSelection(ticket, foreground) { 0L }
        val transfer = SafTransfer(ticket, true, provider)
        fun advance() = selection.advance(provider, { fail("unexpected query") }, { fail("late reply") })
        foreground.update(true, false)
        advance()
        gate.cancel(ticket)
        foreground.update(true, true)
        fails("CANCELLED") { advance() }
        fails("CANCELLED") { selection.query(transfer) }
        assertNull(selection.token)
        assertEquals(0, provider.queries)
        assertEquals(0, provider.opened)
    }

    @Test fun safSelectionIncludesDeepSleepAtReturnQueryAndDelivery() {
        val tenMinutes = java.util.concurrent.TimeUnit.MINUTES.toNanos(10)
        for (delta in listOf(-1L, 0L, 1L)) {
            val provider = Document()
            val ticket = PickTicket(1)
            val foreground = SafForeground()
            var uptime = 8_000_000_000L
            var sleep = 42_000_000_000L
            val selection = SafSelection(ticket, foreground) { uptime + sleep }
            val transfer = SafTransfer(ticket, false, provider)
            var deliveries = 0
            fun advance() = selection.advance(provider, submit = {
                selection.completed(selection.query(transfer))
            }, deliver = { deliveries++ })
            uptime += 1_000_000_000L
            sleep += tenMinutes - 1_000_000_000L + delta
            foreground.update(true, true)
            if (delta < 0) {
                selection.check()
                advance()
                advance()
                assertEquals(1, deliveries)
                assertEquals(1, provider.queries)
                // A completed selection no longer limits the separate transfer.
                sleep += tenMinutes
                advance()
                assertEquals(1, deliveries)
            } else {
                fails("TIMEOUT") { selection.check() }
                fails("TIMEOUT") { advance() }
                fails("TIMEOUT") { selection.query(transfer) }
                assertEquals(0, deliveries)
                assertEquals(0, provider.queries)
                assertNull(selection.token)
            }
            assertEquals(0, provider.opened)
        }
    }

    @Test fun safSleepDuringPermissionOrBeforeDeliveryCannotPublishAToken() {
        for (afterQuery in listOf(false, true)) {
            val provider = Document()
            val ticket = PickTicket(1)
            val foreground = SafForeground().apply { update(true, true) }
            var now = 0L
            val selection = SafSelection(ticket, foreground) { now }
            val transfer = SafTransfer(ticket, true, provider)
            val deadline = java.util.concurrent.TimeUnit.MINUTES.toNanos(10)
            if (!afterQuery) provider.afterPermission = { now = deadline }
            fun advance() = selection.advance(provider, submit = {
                selection.completed(selection.query(transfer))
            }, deliver = { fail("expired token") })
            if (afterQuery) {
                advance()
                foreground.update(true, false)
                advance()
                now = deadline
                foreground.update(true, true)
            }
            fails("TIMEOUT") { advance() }
            assertNull(selection.token)
            assertEquals(if (afterQuery) 1 else 0, provider.queries)
            assertEquals(0, provider.opened)
        }
    }

    @Test fun safTimeoutTakesPriorityOverLateProviderFailure() {
        val deadline = java.util.concurrent.TimeUnit.MINUTES.toNanos(10)
        for (elapsed in listOf(deadline - 1, deadline)) {
            val provider = Document().apply { denied = true }
            val ticket = PickTicket(1)
            val foreground = SafForeground().apply { update(true, true) }
            var now = 0L
            val selection = SafSelection(ticket, foreground) { now }
            val main = ArrayDeque<Runnable>()
            val worker = FileWorker(ticket, SafTransfer(ticket, true, provider),
                { main.add(it) }, { it.run() }, { it.run() })
            fun advance() = selection.advance(provider, submit = {
                worker.run("pick", emptyMap<String, Any>(), selection) { result, error ->
                    selection.completed(result as Map<*, *>?, error)
                }
            }, deliver = { fail("unexpected result") })
            try {
                advance()
                now = elapsed
                main.removeFirst().run()
                fails(if (elapsed < deadline) "PERMISSION_DENIED" else "TIMEOUT") { advance() }
                assertNull(selection.token)
                assertEquals(0, provider.opened)
            } finally { worker.retire(success = false) }
        }
    }

    @Test fun restoredPickerBoundaryRejectsOldFileAndKeyResults() {
        val oldCodes = PickerCodes()
        val key = PickerGate(oldCodes).reserve()
        val files = PickerGate(oldCodes).reserve()
        val restored = PickerCodes()
        restored.restore(oldCodes.boundary())
        restored.restore(key.code)
        val gate = PickerGate(restored)
        val selected = gate.reserve()
        assertTrue(selected.code > files.code)
        assertFalse(gate.acceptsResult(key.code))
        assertFalse(gate.acceptsResult(files.code))
        assertTrue(gate.acceptsResult(selected.code))
        fails("RESOURCE_EXHAUSTED") { gate.reserve() }
        gate.beginRead(selected)
        assertFalse(gate.acceptsResult(selected.code))
        gate.readFinished(selected)
        assertFalse(gate.acceptsResult(selected.code))
        restored.restore(0x8000)
        fails("RESOURCE_EXHAUSTED") { restored.allocate() }
    }

    @Test fun safValidatesSingleGrantAndStrictChannelFields() {
        checkPickedUri("content", "test", true, true)
        fails("UNSUPPORTED") { checkPickedUri("file", "test", true, true) }
        fails("UNSUPPORTED") { checkPickedUri("content", null, true, true) }
        fails("UNSUPPORTED") { checkPickedUri("content", "test", false, true) }
        fails("PERMISSION_DENIED") { checkPickedUri("content", "test", true, false) }
        val header = mapOf("version" to 1, "ownerEpoch" to id, "actionId" to id)
        val pick = header + ("direction" to "upload")
        assertEquals(id, fileAction("pick", pick, id))
        assertEquals(id, fileAction("cancel", header, id))
        fails("STALE") { fileAction("pick", pick, "foreign") }
        fails("INVALID_RESPONSE") { fileAction("pick", pick + ("path" to "test"), id) }
        fails("INVALID_RESPONSE") { fileAction("pick", pick + ("actionId" to "fake"), id) }
        fails("INVALID_RESPONSE") { fileAction("pick", pick + ("version" to 2), id) }
        fails("INVALID_RESPONSE") { fileAction("cancel", pick, id) }
        val read = header + mapOf("token" to "a".repeat(32), "offset" to 0, "count" to 16384)
        assertEquals(id, fileAction("read", read, id))
        for (pair in listOf("token" to "A".repeat(32), "offset" to -1, "count" to 16385, "offset" to 0.0)) {
            fails("INVALID_RESPONSE") { fileAction("read", read + pair, id) }
        }
    }

    @Test fun safDestinationMustBeIdentifiableAndEmptyAtSelection() {
        for ((size, code) in listOf(null to "UNSUPPORTED", 1L to "CONFLICT")) {
            val provider = Document(size)
            fails(code) { SafTransfer(PickTicket(1), false, provider).select() }
            assertEquals(0, provider.opened)
        }
        val provider = Document()
        provider.row = provider.row!!.copy(id = "")
        fails("UNSUPPORTED") { SafTransfer(PickTicket(1), false, provider).select() }
        provider.row = null
        fails("UNSUPPORTED") { SafTransfer(PickTicket(1), false, provider).select() }
        assertEquals(0, provider.opened)
    }

    @Test fun safValidatesDestinationAgainBeforeFirstWriteAndEmptyFinish() {
        val original = Document().row!!
        for (replacement in listOf(null, original.copy(id = "2"), original.copy(uri = "content://test/doc/2"),
            original.copy(authority = "foreign"), original.copy(name = null), original.copy(size = 1),
            original.copy(size = null), original.copy(modified = 42), original.copy(modified = null))) {
            for (empty in listOf(true, false)) {
                val provider = Document()
                val transfer = SafTransfer(PickTicket(1), false, provider)
                val pick = transfer.select()
                assertEquals("download (1).bin", pick["name"])
                assertEquals(0L, pick["size"])
                assertTrue(Regex("[a-f0-9]{32}").matches(pick["token"] as String))
                assertEquals(0, provider.opened)
                provider.row = replacement
                fails("CONFLICT") {
                    if (empty) transfer.finish() else transfer.write(0, byteArrayOf(1))
                }
                assertEquals(0, provider.opened)
            }
        }
    }

    @Test fun safWritesToOneLazyStreamAndChecksOpenAndCloseEvenWithoutWrites() {
        for (size in listOf(0, 1, 16383, 16384, 16385)) {
            val provider = Document()
            val transfer = SafTransfer(PickTicket(1), false, provider)
            transfer.select()
            fails("INVALID_RESPONSE") { transfer.write(1, byteArrayOf(1)) }
            fails("INVALID_RESPONSE") { transfer.write(0, byteArrayOf()) }
            assertEquals(0, provider.opened)
            val bytes = ByteArray(size) { it.toByte() }
            var offset = 0
            while (offset < size) {
                offset += transfer.write(offset, bytes.copyOfRange(offset, minOf(size, offset + 16384)))
            }
            assertTrue(transfer.finish())
            assertEquals(1, provider.opened)
            assertEquals(1, provider.closed)
            assertEquals(2, provider.queries)
            assertArrayEquals(bytes, provider.sink.toByteArray())
        }
        for (open in listOf(true, false)) {
            val provider = Document().apply { failOpen = open; failClose = !open }
            val transfer = SafTransfer(PickTicket(1), false, provider)
            transfer.select()
            assertThrows(java.io.IOException::class.java) { transfer.finish() }
            assertEquals(1, provider.opened)
            assertEquals(if (open) 0 else 1, provider.closed)
        }
    }

    @Test fun safSourcePinsTheVersionBeforeAndAfterOpeningAndBeforeClosing() {
        val original = Document(2).row!!
        for (replacement in listOf(null, original.copy(id = "2"), original.copy(uri = "content://test/doc/2"),
            original.copy(name = "new"), original.copy(size = null), original.copy(modified = 2),
            original.copy(modified = null))) {
            for (stage in 0..2) {
                val provider = Document(2).apply { bytes = byteArrayOf(1, 2) }
                val transfer = SafTransfer(PickTicket(1), true, provider)
                transfer.select()
                fails("INVALID_RESPONSE") { transfer.read(0, 1) }
                assertEquals(0, provider.opened)
                if (stage == 0) provider.row = replacement
                if (stage == 1) provider.afterInput = { provider.row = replacement }
                if (stage < 2) {
                    fails("CONFLICT") { transfer.verifySource() }
                } else {
                    assertEquals(2L, transfer.verifySource()["size"])
                    assertArrayEquals(provider.bytes, transfer.read(0, 16384))
                    assertNull(transfer.read(2, 1))
                    provider.row = replacement
                    fails("CONFLICT") { transfer.finish() }
                }
                transfer.interrupt()
                assertEquals(if (stage == 0) 0 else 1, provider.opened)
                assertEquals(provider.opened, provider.closed)
            }
        }
    }

    @Test fun safSourcePromotesNewMetadataAndChecksActualCountEvenAtFinish() {
        val provider = Document(null)
        provider.row = provider.row!!.copy(name = "a/\u202e", modified = null)
        val transfer = SafTransfer(PickTicket(1), true, provider)
        assertEquals("Выбранный документ", transfer.select()["name"])
        provider.afterInput = { provider.row = provider.row!!.copy(size = 10L * 1024 * 1024) }
        assertEquals(10L * 1024 * 1024, transfer.verifySource()["size"])
        fails("CONFLICT") { transfer.read(0, 1) }
        transfer.interrupt()

        for (size in listOf(null, 1L, 2L)) {
            val unknown = Document(null).apply { bytes = byteArrayOf(1) }
            unknown.row = unknown.row!!.copy(modified = null)
            val source = SafTransfer(PickTicket(2), true, unknown)
            assertNull(source.select()["size"])
            assertNull(source.verifySource()["size"])
            fails("INVALID_RESPONSE") { source.read(1, 1) }
            fails("INVALID_RESPONSE") { source.finish() }
            assertArrayEquals(unknown.bytes, source.read(0, 16384))
            assertNull(source.read(1, 1))
            unknown.row = unknown.row!!.copy(size = size)
            if (size == 2L) {
                fails("CONFLICT") { source.finish() }
                source.interrupt()
            } else assertTrue(source.finish())
            assertEquals(1, unknown.opened)
            assertEquals(1, unknown.closed)
        }

        val large = Document(null)
        val source = SafTransfer(PickTicket(3), true, large)
        source.select()
        large.row = large.row!!.copy(size = 67108865)
        fails("LIMIT") { source.verifySource() }
        assertEquals(0, large.opened)
    }

    @Test fun safRevokedPermissionDoesNotOpenAnyStreamOrLeakProviderDetails() {
        val direct = java.util.concurrent.Executor { it.run() }
        for (upload in listOf(true, false)) {
            val provider = Document()
            val ticket = PickTicket(1)
            val transfer = SafTransfer(ticket, upload, provider)
            transfer.select()
            provider.denied = true
            val worker = FileWorker(ticket, transfer, direct, direct, direct)
            try {
                worker.run(if (upload) "verifySource" else "finish", emptyMap<String, Any>()) { value, code ->
                    assertNull(value)
                    assertEquals("PERMISSION_DENIED", code)
                }
                assertEquals(0, provider.opened)
            } finally { worker.retire(success = false) }
            assertEquals(1, provider.cancelled)
            assertFalse(PickerReadBudget.busy())
        }
    }

    @Test fun safUnknownSourceStopsAtTheLimitAndNeverPublishesAnExtraByte() {
        val limit = 67108864
        val chunk = ByteArray(16384) { it.toByte() }
        for (extra in 0..1) {
            var remaining = limit + extra
            val provider = object : Document(null) {
                override fun input() = object : java.io.InputStream() {
                    override fun read(): Int = error("expected bounded reads")
                    override fun read(bytes: ByteArray, off: Int, len: Int): Int {
                        if (remaining == 0) return -1
                        val n = minOf(len, remaining)
                        chunk.copyInto(bytes, off, 0, n)
                        remaining -= n
                        return n
                    }
                }
            }
            val transfer = SafTransfer(PickTicket(1), true, provider)
            transfer.select()
            transfer.verifySource()
            for (offset in 0 until limit step chunk.size) {
                assertArrayEquals(chunk, transfer.read(offset, chunk.size))
            }
            fails("INVALID_RESPONSE") { transfer.read(limit, 2) }
            if (extra == 0) {
                assertNull(transfer.read(limit, 1))
                assertTrue(transfer.finish())
            } else {
                fails("LIMIT") { transfer.read(limit, 1) }
                transfer.interrupt()
            }
            assertEquals(0, remaining)
        }
        var written = 0
        val destination = object : Document() {
            override fun output() = object : java.io.OutputStream() {
                override fun write(b: Int) = error("expected bounded writes")
                override fun write(bytes: ByteArray, off: Int, len: Int) {
                    assertEquals(0, off)
                    assertEquals(chunk.size, len)
                    assertArrayEquals(chunk, bytes)
                    written += len
                }
            }
        }
        val sink = SafTransfer(PickTicket(2), false, destination)
        sink.select()
        for (offset in 0 until limit step chunk.size) {
            assertEquals(chunk.size, sink.write(offset, chunk))
        }
        fails("LIMIT") { sink.write(limit, byteArrayOf(1)) }
        assertEquals(limit, written)
        sink.interrupt()
    }

    @Test fun safCancellationDuringReadInterruptsAndClosesWithoutDeliveringLateBytes() {
        val direct = java.util.concurrent.Executor { it.run() }
        lateinit var worker: FileWorker
        val provider = object : Document(1) {
            override fun input() = object : ByteArrayInputStream(byteArrayOf(1)) {
                override fun read(bytes: ByteArray, off: Int, len: Int): Int {
                    worker.retire(success = false)
                    assertTrue(PickerReadBudget.busy())
                    return super.read(bytes, off, len)
                }
                override fun close() { closed++ }
            }
        }
        val ticket = PickTicket(1)
        val transfer = SafTransfer(ticket, true, provider)
        transfer.select()
        transfer.verifySource()
        worker = FileWorker(ticket, transfer, direct, direct, direct)
        worker.run("read", mapOf("offset" to 0, "count" to 1)) { _, _ -> fail("late reply") }
        assertEquals(1, provider.cancelled)
        assertEquals(1, provider.closed)
        assertFalse(PickerReadBudget.busy())
    }

    @Test fun safCancelDetachesBlockedProviderAndKeepsQuotaUntilPhysicalRetirement() {
        val direct = java.util.concurrent.Executor { it.run() }
        val pending = ArrayDeque<Runnable>()
        val queued = java.util.concurrent.Executor { pending.add(it) }
        val provider = Document()
        val ticket = PickTicket(1)
        val transfer = SafTransfer(ticket, false, provider)
        transfer.select()
        val worker = FileWorker(ticket, transfer, direct, queued, direct)
        val bytes = byteArrayOf(1, 2, 3)
        worker.run("write", mapOf("offset" to 0, "bytes" to bytes)) { _, _ -> fail("late reply") }
        fails("BUSY") { worker.run("finish", emptyMap<String, Any>()) { _, _ -> fail() } }
        worker.retire(success = false)
        assertEquals(1, provider.cancelled)
        assertTrue(PickerReadBudget.busy())
        assertFalse(PickerReadBudget.reserve(PickTicket(2)))
        pending.removeFirst().run()
        assertArrayEquals(ByteArray(3), bytes)
        assertEquals(0, provider.opened)
        assertFalse(PickerReadBudget.busy())
    }

    @Test fun nativeSleepSampleBoundsContainSuspendOffsetAndRejectClockRollback() {
        val sample = sleepBounds(1000000L, 600001234000L, 2000000L)
        assertTrue(sample.first <= 600000000L)
        assertTrue(sample.second >= 600000000L)
        fails("TIMEOUT") { sleepBounds(20,30,10) }
    }


    @org.junit.Test fun customTabRestoresTheInitiatingTaskEvenIfCloseFails() {
        for (fail in listOf(false, true)) {
            val calls = mutableListOf<String>()
            returnFromCustomTab({
                calls.add("close")
                if (fail) throw SecurityException()
            }, { flags ->
                assertEquals(android.content.Intent.FLAG_ACTIVITY_CLEAR_TOP or android.content.Intent.FLAG_ACTIVITY_SINGLE_TOP, flags)
                calls.add("owner")
                if (fail) throw SecurityException()
            })
            assertEquals(listOf("close", "owner"), calls)
        }
    }

    @org.junit.Test fun authTabUsesOnlyFixedOriginAndCallback() {
        val token = "A".repeat(43)
        val nonCanonical = "A".repeat(42) + "B"
        org.junit.Assert.assertNull(authTicket("com.unng.serverdeck://vk/ABCDEFGHJK?ticket=$nonCanonical", "ABCDEFGHJK"))
        assertEquals("https://sync.example.test/v1/web/vk/android?user_code=ABCDEFGHJK", authTabPage("https://sync.example.test", "ABCDEFGHJK"))
        fails("INVALID_ARGUMENT") { authTabPage("https://sync.example.test/r", "ABCDEFGHJK") }
        fails("INVALID_ARGUMENT") { authTabPage("https://sync.example.test", "ABCDEFGHJK&") }
        org.junit.Assert.assertNull(authTicket("com.unng.serverdeck://vk/ABCDEFGHJK?ticket=$token", "ABCDEFGHJL"))
        assertEquals(token, authTicket("com.unng.serverdeck://vk/ABCDEFGHJK?ticket=$token", "ABCDEFGHJK"))
        org.junit.Assert.assertNull(authTicket("com.unng.serverdeck://other/vk?ticket=$token", "ABCDEFGHJK"))
        org.junit.Assert.assertNull(authTicket("com.unng.serverdeck://vk/ABCDEFGHJK?ticket=$token&ticket=$token", "ABCDEFGHJK"))
    }
}
