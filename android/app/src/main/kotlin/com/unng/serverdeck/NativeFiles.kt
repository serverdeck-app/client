package com.unng.serverdeck

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.CancellationSignal
import android.os.Handler
import android.os.ParcelFileDescriptor
import android.os.Process
import android.os.SystemClock
import android.provider.DocumentsContract.Document
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.Closeable
import java.io.FileNotFoundException
import java.io.InputStream
import java.io.OutputStream
import java.security.SecureRandom
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference

private const val chunkLimit = 16384
private const val transferLimit = 67108864
private val pickLimitNanos = TimeUnit.MINUTES.toNanos(10)
private val random by lazy { SecureRandom() }
private val tokenPattern = Regex("[0-9a-f]{32}")

private fun invalid(): Nothing = throw NativeFailure("INVALID_RESPONSE")
private fun conflict(): Nothing = throw NativeFailure("CONFLICT")

private fun fileError(error: Exception): String = when (error) {
    is NativeFailure -> when (error.code) {
        "CANCELLED" -> "STALE"
        "RESOURCE_EXHAUSTED" -> "BUSY"
        else -> error.code
    }
    is SecurityException -> "PERMISSION_DENIED"
    is FileNotFoundException -> "CONFLICT"
    else -> "LOCAL_IO"
}

internal fun fileAction(method: String, args: Map<*, *>, epoch: String): String {
    if (args["ownerEpoch"] != epoch) throw NativeFailure("STALE")
    val id = args["actionId"] as? String ?: invalid()
    if (!storeIdPattern.matches(id) || args["version"] != 1) invalid()
    val fields = when (method) {
        "cancel" -> emptySet()
        "pick" -> setOf("direction")
        "verifySource", "finish" -> setOf("token")
        "read" -> setOf("token", "offset", "count")
        "write" -> setOf("token", "offset", "bytes")
        else -> invalid()
    }
    if (args.keys != fields + setOf("version", "ownerEpoch", "actionId")) invalid()
    if (method == "pick" && args["direction"] !in setOf("upload", "download")) invalid()
    if ("token" in fields && !tokenPattern.matches(args["token"] as? String ?: invalid())) invalid()
    if ("offset" in fields && (args["offset"] as? Int ?: invalid()) !in 0..transferLimit) invalid()
    if ("count" in fields && (args["count"] as? Int ?: invalid()) !in 1..chunkLimit) invalid()
    if ("bytes" in fields && (args["bytes"] as? ByteArray ?: invalid()).size !in 1..chunkLimit) invalid()
    return id
}

internal fun checkPickedUri(scheme: String?, authority: String?, single: Boolean, grant: Boolean) {
    if (scheme != "content" || authority.isNullOrBlank() || !single) throw NativeFailure("UNSUPPORTED")
    if (!grant) throw NativeFailure("PERMISSION_DENIED")
}

internal data class SafSnapshot(
    val uri: String, val authority: String, val id: String?,
    val name: String?, val size: Long?, val modified: Long?
)

internal interface SafDocument {
    fun query(beforeQuery: () -> Unit): SafSnapshot?
    fun input(): InputStream
    fun output(): OutputStream
    fun cancel()
}

/** Only an application context and a transient grant escape the activity. */
private class AndroidDocument(
    private val context: Context, private val uri: Uri, private val access: Int
) : SafDocument {
    private val signal = CancellationSignal()
    private fun permission() {
        signal.throwIfCanceled()
        if (context.checkUriPermission(uri, Process.myPid(), Process.myUid(), access) != PackageManager.PERMISSION_GRANTED) {
            throw NativeFailure("PERMISSION_DENIED")
        }
    }

    override fun query(beforeQuery: () -> Unit): SafSnapshot? {
        permission()
        val columns = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED)
        // The permission check can block across a lifecycle or deadline change.
        beforeQuery()
        val rows = context.contentResolver.query(uri, columns, null, null, null, signal)
            ?: throw NativeFailure("LOCAL_IO")
        rows.use { cursor ->
            fun string(column: String): String? {
                val index = cursor.getColumnIndex(column)
                if (index < 0 || cursor.isNull(index)) return null
                if (cursor.getType(index) != Cursor.FIELD_TYPE_STRING) invalid()
                return cursor.getString(index)
            }
            fun number(column: String): Long? {
                val index = cursor.getColumnIndex(column)
                if (index < 0 || cursor.isNull(index)) return null
                if (cursor.getType(index) != Cursor.FIELD_TYPE_INTEGER) invalid()
                return cursor.getLong(index)
            }
            if (!cursor.moveToFirst()) return null
            val row = SafSnapshot(uri.toString(), uri.authority!!, string(Document.COLUMN_DOCUMENT_ID),
                string(Document.COLUMN_DISPLAY_NAME), number(Document.COLUMN_SIZE), number(Document.COLUMN_LAST_MODIFIED))
            return if (cursor.moveToNext()) null else row
        }
    }

    private fun <D : Closeable, T : Closeable> open(descriptor: D?, create: (D) -> T): T {
        if (descriptor == null) throw NativeFailure("LOCAL_IO")
        // The returned AutoClose stream owns the descriptor on success.
        try {
            signal.throwIfCanceled()
            return create(descriptor)
        } catch (error: Exception) {
            descriptor.close()
            throw error
        }
    }
    override fun input(): InputStream {
        permission()
        return open(context.contentResolver.openAssetFileDescriptor(uri, "r", signal)) { it.createInputStream() }
    }
    override fun output(): OutputStream {
        permission()
        // A bounded asset stream can discard bytes past its declared slice.
        // Request the whole document for output so a write cannot silently clip.
        return open(context.contentResolver.openFileDescriptor(uri, "w", signal)) {
            ParcelFileDescriptor.AutoCloseOutputStream(it)
        }
    }
    override fun cancel() = signal.cancel()
}

private fun displayName(value: String?): String {
    if (value.isNullOrEmpty() || value == "." || value == ".." ||
        value.length > 255 || value.toByteArray().size > 255 ||
        value.codePoints().anyMatch { it == '/'.code || it in 0..31 ||
            it in 0x7f..0x9f || it in 0x2028..0x202e || it in 0x2066..0x2069 ||
            it in 0xd800..0xdfff || it == 0xfeff }) return "Выбранный документ"
    return value
}

/** Serialized on the file worker, except for interrupting a blocked provider. */
internal class SafTransfer(
    private val ticket: PickTicket, private val upload: Boolean, private val document: SafDocument
) {
    private val stream = AtomicReference<Closeable?>()
    private var snapshot: SafSnapshot? = null
    private var offset = 0
    private var eof = false

    private fun checkDocument(beforeQuery: () -> Unit = ticket::check): SafSnapshot {
        beforeQuery()
        val old = snapshot
        val row = document.query(beforeQuery)
        ticket.check()
        if (row == null || row.id.isNullOrEmpty()) {
            if (old != null) conflict()
            throw NativeFailure("UNSUPPORTED")
        }
        if (old != null && (old.uri != row.uri || old.authority != row.authority || old.id != row.id ||
            old.name != null && old.name != row.name || old.size != null && old.size != row.size ||
            old.modified != null && old.modified != row.modified)) conflict()
        if (!upload) {
            if (row.size == null) throw NativeFailure("UNSUPPORTED")
            if (row.size != 0L) conflict()
        } else if (row.size != null) {
            if (row.size < 0) invalid()
            if (row.size > transferLimit) throw NativeFailure("LIMIT")
        }
        snapshot = row
        return row
    }

    fun select(beforeQuery: () -> Unit = ticket::check): Map<String, Any?> {
        if (snapshot != null) invalid()
        val row = checkDocument(beforeQuery)
        val bytes = ByteArray(16)
        random.nextBytes(bytes)
        val token = bytes.toHexString()
        bytes.fill(0)
        return mapOf("token" to token, "name" to displayName(row.name), "size" to row.size)
    }

    fun verifySource(): Map<String, Long?> {
        if (!upload || snapshot == null || stream.get() != null) invalid()
        checkDocument()
        ticket.check()
        stream.set(document.input())
        return mapOf("size" to checkDocument().size)
    }

    fun read(at: Int, count: Int): ByteArray? {
        ticket.check()
        if (!upload || eof || at != offset || count !in 1..chunkLimit ||
            (if (offset == transferLimit) count != 1 else offset + count > transferLimit)) invalid()
        val source = stream.get() as? InputStream ?: invalid()
        val bytes = ByteArray(count)
        try {
            val n = source.read(bytes, 0, count)
            ticket.check()
            val expected = snapshot?.size
            if (n == -1) {
                if (expected != null && offset.toLong() != expected) conflict()
                eof = true
                return null
            }
            if (n !in 1..count) invalid()
            if (offset + n > transferLimit) throw NativeFailure("LIMIT")
            if (expected != null && offset + n > expected) conflict()
            offset += n
            return bytes.copyOf(n)
        } finally {
            bytes.fill(0)
        }
    }

    private fun output(): OutputStream {
        ticket.check()
        if (upload || snapshot == null) invalid()
        (stream.get() as? OutputStream)?.let { return it }
        checkDocument()
        ticket.check()
        val sink = document.output()
        stream.set(sink)
        ticket.check()
        return sink
    }

    fun write(at: Int, bytes: ByteArray): Int {
        if (at != offset || bytes.size !in 1..chunkLimit) invalid()
        if (offset + bytes.size > transferLimit) throw NativeFailure("LIMIT")
        output().write(bytes)
        ticket.check()
        offset += bytes.size
        return bytes.size
    }

    fun finish(): Boolean {
        if (upload) {
            if (!eof) invalid()
            val size = checkDocument().size
            if (size != null && offset.toLong() != size) conflict()
        } else {
            output().flush()
        }
        stream.getAndSet(null)?.close()
        ticket.check()
        return true
    }

    fun interrupt() {
        try { document.cancel() } catch (_: Exception) {}
        closeSilently()
    }

    fun closeSilently() {
        try { stream.getAndSet(null)?.close() } catch (_: Exception) {}
    }
}

/** Mirrors Flutter's resumed state without holding an Activity on the I/O thread. */
internal class SafForeground {
    @Volatile var resumed = false
        private set

    fun update(activityResumed: Boolean, focused: Boolean) {
        resumed = activityResumed && focused
    }
}

/** The selection clock starts before launching SAF and stops at token delivery. */
internal class SafSelection(
    private val ticket: PickTicket, private val foreground: SafForeground,
    private val elapsedNanos: () -> Long = SystemClock::elapsedRealtimeNanos
) {
    private val started = elapsedNanos()
    private var queued = false
    private var pending: Map<*, *>? = null
    private var failure: String? = null
    var token: String? = null
        private set

    fun check() {
        ticket.check()
        if (elapsedNanos() - started >= pickLimitNanos) throw NativeFailure("TIMEOUT")
    }

    // Main-thread transitions. Repeated focus events must neither repeat a
    // query nor publish its result twice.
    fun advance(document: SafDocument?, submit: (SafDocument) -> Unit, deliver: (Map<*, *>) -> Unit) {
        if (token != null) return
        check()
        failure?.let { throw NativeFailure(it) }
        if (document == null || queued || !foreground.resumed) return
        val result = pending
        if (result == null) {
            queued = true
            submit(document)
        } else {
            token = result["token"] as String
            pending = null
            deliver(result)
        }
    }

    fun completed(result: Map<*, *>?, error: String? = null) {
        queued = false
        pending = result
        failure = error
    }

    // Focus can disappear after enqueueing. Defer only if no query was sent.
    private class WaitForFocus : Exception()
    fun query(transfer: SafTransfer): Map<String, Any?>? = try {
        transfer.select {
            check()
            if (!foreground.resumed) throw WaitForFocus()
        }
    } catch (_: WaitForFocus) {
        null
    }
}

private object FileThreads {
    val io: Executor = Executors.newSingleThreadExecutor { job ->
        Thread(job, "ServerDeck-SAF").apply { isDaemon = true }
    }
    val closer: Executor = Executors.newSingleThreadExecutor { job ->
        Thread(job, "ServerDeck-SAF-close").apply { isDaemon = true }
    }
}

/**
 * Main-thread admission owns one reference. Each provider operation borrows
 * another. A cancelled call can outlive the engine without retaining its callback
 * or returning the process-wide quota before both I/O and cleanup have stopped.
 */
internal class FileWorker(
    private val ticket: PickTicket,
    private val transfer: SafTransfer,
    private val main: Executor,
    private val io: Executor = FileThreads.io,
    private val closer: Executor = FileThreads.closer
) {
    private val references = AtomicInteger(1)
    private var completion: ((Any?, String?) -> Unit)? = null
    init {
        if (!PickerReadBudget.reserve(ticket)) throw NativeFailure("BUSY")
    }

    private fun release() {
        if (references.decrementAndGet() == 0) PickerReadBudget.release(ticket)
    }

    fun run(method: String, args: Map<*, *>, selection: SafSelection? = null, callback: (Any?, String?) -> Unit) {
        ticket.check()
        if (completion != null) throw NativeFailure("BUSY")
        completion = callback
        references.incrementAndGet()
        io.execute {
            var value: Any? = null
            var failure: String? = null
            try {
                ticket.check()
                value = when (method) {
                    "pick" -> (selection ?: invalid()).query(transfer)
                    "verifySource" -> transfer.verifySource()
                    "read" -> transfer.read(args["offset"] as Int, args["count"] as Int)
                    "write" -> transfer.write(args["offset"] as Int, args["bytes"] as ByteArray)
                    "finish" -> transfer.finish()
                    else -> invalid()
                }
            } catch (error: Exception) {
                failure = fileError(error)
            } finally {
                (args["bytes"] as? ByteArray)?.fill(0)
                // Cancellation can race with a provider returning a new stream.
                if (ticket.cancelled.get()) transfer.closeSilently()
                release()
            }
            main.execute {
                val deliver = completion
                completion = null
                if (deliver != null && !ticket.cancelled.get()) deliver(value, failure)
                else (value as? ByteArray)?.fill(0)
            }
        }
    }

    fun retire(success: Boolean) {
        completion = null
        if (success) {
            release()
        } else {
            ticket.cancelled.set(true)
            closer.execute {
                try { transfer.interrupt() } finally { release() }
            }
        }
    }
}

internal class NativeFiles(
    private val activity: Activity, main: Handler, messenger: BinaryMessenger,
    private val epoch: String, private val gate: PickerGate, private val admitted: () -> Boolean
) {
    private class Pick(
        val ticket: PickTicket, val action: String, val upload: Boolean, var reply: NativeReply?,
        foreground: SafForeground
    ) {
        val grant = if (upload) Intent.FLAG_GRANT_READ_URI_PERMISSION else Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        val selection = SafSelection(ticket, foreground)
        var document: SafDocument? = null
        var worker: FileWorker? = null
    }

    private val channel = MethodChannel(messenger, "serverdeck/files.v1")
    private val post = Executor { main.post(it) }
    private var active: Pick? = null
    private var disposed = false
    private val foreground = SafForeground()

    fun lifecycle(activityResumed: Boolean, focused: Boolean) {
        foreground.update(activityResumed, focused)
        active?.let(::selected)
    }

    init {
        channel.setMethodCallHandler { call, result ->
            val reply = NativeReply(result) { !disposed }
            val args = call.arguments as? Map<*, *>
            var queued = false
            try {
                val method = call.method
                val id = fileAction(method, args ?: invalid(), epoch)
                if (method == "cancel") {
                    if (active?.action == id) revoke("STALE")
                    reply.success(true)
                } else {
                    if (!admitted()) throw NativeFailure("SHUTTING_DOWN")
                    if (method == "pick") {
                        pick(id, args["direction"] == "upload", reply)
                    } else {
                        val pick = active
                        if (pick == null || pick.action != id || pick.selection.token != args["token"]) throw NativeFailure("STALE")
                        if (pick.reply != null) throw NativeFailure("BUSY")
                        pick.reply = reply
                        if (method == "verifySource" && !foreground.resumed) throw NativeFailure("STALE")
                        submit(pick, method, args)
                        queued = true
                    }
                }
            } catch (error: Exception) {
                val code = fileError(error)
                if (active?.reply === reply) revoke(code) else reply.error(code)
            } finally {
                if (!queued) (args?.get("bytes") as? ByteArray)?.fill(0)
            }
        }
    }

    private fun pick(id: String, upload: Boolean, reply: NativeReply) {
        if (!foreground.resumed) throw NativeFailure("STALE")
        if (active != null || PickerReadBudget.busy()) throw NativeFailure("BUSY")
        val pick = Pick(gate.reserve(), id, upload, reply, foreground)
        active = pick
        try {
            val intent = Intent(if (upload) Intent.ACTION_OPEN_DOCUMENT else Intent.ACTION_CREATE_DOCUMENT)
            intent.addCategory(Intent.CATEGORY_OPENABLE)
            intent.addFlags(pick.grant)
            intent.type = if (upload) "*/*" else "application/octet-stream"
            if (!upload) intent.putExtra(Intent.EXTRA_TITLE, "download.bin")
            activity.startActivityForResult(intent, pick.ticket.code)
        } catch (_: Exception) {
            gate.cancel(pick.ticket)
            active = null
            throw NativeFailure("UNSUPPORTED")
        }
    }

    fun result(code: Int, result: Int, data: Intent?): Boolean {
        val pick = active ?: return false
        if (pick.document != null || pick.ticket.code != code || !gate.acceptsResult(code)) return false
        try {
            pick.selection.check()
            if (result == Activity.RESULT_CANCELED) {
                gate.finish(pick.ticket)
                active = null
                pick.reply?.success(null)
                return true
            }
            if (result != Activity.RESULT_OK || data == null) invalid()
            val uri = data.data ?: invalid()
            val clip = data.clipData
            val single = (clip == null || clip.itemCount == 1 && clip.getItemAt(0).uri == uri) &&
                !data.hasExtra(Intent.EXTRA_STREAM)
            checkPickedUri(uri.scheme, uri.authority, single, data.flags and pick.grant == pick.grant)
            pick.document = AndroidDocument(activity.applicationContext, uri, pick.grant)
            selected(pick)
        } catch (error: Exception) {
            revoke(fileError(error))
        }
        return true
    }

    private fun selected(pick: Pick) {
        try {
            if (!admitted()) throw NativeFailure("SHUTTING_DOWN")
            pick.selection.advance(pick.document, submit = { document ->
                if (pick.worker == null) {
                    gate.beginRead(pick.ticket)
                    pick.worker = FileWorker(pick.ticket, SafTransfer(pick.ticket, pick.upload, document), post)
                }
                submit(pick, "pick", emptyMap<String, Any>())
            }, deliver = { value ->
                val reply = pick.reply
                pick.reply = null
                reply?.success(value)
            })
        } catch (error: Exception) {
            revoke(fileError(error))
        }
    }

    private fun submit(pick: Pick, method: String, args: Map<*, *>) {
        val worker = pick.worker ?: invalid()
        val selection = if (method == "pick") pick.selection else null
        worker.run(method, args, selection) { value, error ->
            if (active !== pick || !admitted()) {
                (value as? ByteArray)?.fill(0)
                if (active === pick) revoke("SHUTTING_DOWN")
            } else if (selection != null) {
                selection.completed(value as Map<*, *>?, error)
                selected(pick)
            } else if (error != null) {
                revoke(error)
            } else {
                if (method == "finish") {
                    active = null
                    gate.readFinished(pick.ticket)
                    gate.finish(pick.ticket)
                    worker.retire(success = true)
                }
                val reply = pick.reply
                pick.reply = null
                reply?.success(value)
            }
        }
    }

    private fun revoke(reason: String) {
        val pick = active ?: return
        active = null
        gate.cancel(pick.ticket)
        gate.readFinished(pick.ticket)
        pick.worker?.retire(success = false)
        pick.reply?.error(reason)
        if (pick.document == null) {
            try { activity.finishActivity(pick.ticket.code) } catch (_: Exception) {}
        }
    }

    fun hidden() {
        if (active?.worker != null) revoke("STALE")
    }
    fun stop() = revoke("SHUTTING_DOWN")
    fun dispose() {
        disposed = true
        stop()
        channel.setMethodCallHandler(null)
    }
}
