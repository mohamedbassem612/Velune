package com.nikhil.yt.innertube.net

/** One step of an HTTP request made through the gated clients. Only host and path are kept, never the query. */
data class NetworkRequestEvent(
    val id: Long,
    val via: String,
    /** START, DONE or FAIL */
    val phase: String,
    val method: String,
    val host: String,
    val path: String,
    val status: Int = 0,
    val tookMs: Long = 0,
    val contentLength: Long = -1,
    val error: String? = null,
    /** Best effort: the app code that was on the call stack when the request started. */
    val origin: List<String> = emptyList(),
)

object NetworkGate {

    /** Set by the app to see every request that goes through the gated clients. */
    @Volatile
    var observer: ((NetworkRequestEvent) -> Unit)? = null

    private val requestIds = java.util.concurrent.atomic.AtomicLong()

    fun nextRequestId(): Long = requestIds.incrementAndGet()

    fun report(event: NetworkRequestEvent) {
        try {
            observer?.invoke(event)
        } catch (_: Throwable) {
        }
    }

    fun callerFrames(limit: Int = 4): List<String> =
        Throwable().stackTrace.asSequence()
            .filter { it.className.startsWith("com.nikhil.yt.") && !it.className.contains(".innertube.net.") }
            .map { "${it.className.substringAfterLast('.').substringBefore('$')}.${it.methodName}:${it.lineNumber}" }
            .distinct()
            .take(limit)
            .toList()

    @Volatile
    private var source: () -> NetworkState = { NetworkState() }

    @Volatile
    var exemptLocalNetwork: Boolean = false

    fun install(source: () -> NetworkState) {
        this.source = source
    }

    fun state(): NetworkState = source()

    fun isOffline(): Boolean = state().isOffline

    fun isExempt(host: String?): Boolean {
        if (!exemptLocalNetwork || host == null) {
            return false
        }

        return when (host.lowercase()) {
            "127.0.0.1",
            "localhost",
            "::1" -> true

            else -> false
        }
    }

    fun requireOnline(host: String? = null) {
        val networkState = state()

        if (networkState.isOffline && !isExempt(host)) {
            throw OfflineBlockedException(
                host = host,
                reach = networkState.reach
            )
        }
    }
}

/**
 * Names the part of the app that starts a network request. Put it on a coroutine (launch(NetOrigin("x")))
 * or around a call (netOrigin("x") { ... }) and NetTrace prints it as tag=x on the request line.
 */
class NetOrigin(val name: String) : kotlin.coroutines.AbstractCoroutineContextElement(Key) {
    companion object Key : kotlin.coroutines.CoroutineContext.Key<NetOrigin>
}

suspend inline fun <T> netOrigin(name: String, crossinline block: suspend () -> T): T =
    kotlinx.coroutines.withContext(NetOrigin(name)) { block() }
