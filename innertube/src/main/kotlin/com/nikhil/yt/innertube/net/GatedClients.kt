package com.nikhil.yt.innertube.net

import io.ktor.client.HttpClient
import io.ktor.client.HttpClientConfig
import io.ktor.client.engine.cio.CIO
import io.ktor.client.engine.cio.CIOEngineConfig
import io.ktor.client.engine.okhttp.OkHttp
import io.ktor.client.engine.okhttp.OkHttpConfig
import io.ktor.client.plugins.api.createClientPlugin
import io.ktor.client.statement.HttpResponse
import io.ktor.http.contentLength
import io.ktor.util.AttributeKey
import okhttp3.Interceptor
import okhttp3.OkHttpClient

private val TraceIdKey = AttributeKey<Long>("NetTraceId")
private val TraceStartKey = AttributeKey<Long>("NetTraceStart")

private val NetworkGatePlugin = createClientPlugin("NetworkGate") {
    onRequest { request, _ ->
        NetworkGate.requireOnline(request.url.host)
        if (NetworkGate.observer != null) {
            val id = NetworkGate.nextRequestId()
            request.attributes.put(TraceIdKey, id)
            request.attributes.put(TraceStartKey, System.nanoTime())
            NetworkGate.report(
                NetworkRequestEvent(
                    id = id, via = "ktor", phase = "START", method = request.method.value,
                    host = request.url.host, path = request.url.build().encodedPath,
                    origin = listOfNotNull(kotlin.coroutines.coroutineContext[NetOrigin]?.let { "tag=${it.name}" }) +
                        NetworkGate.callerFrames(),
                )
            )
        }
    }
    onResponse { response ->
        val attributes = response.call.request.attributes
        val id = attributes.getOrNull(TraceIdKey) ?: return@onResponse
        val began = attributes.getOrNull(TraceStartKey) ?: System.nanoTime()
        NetworkGate.report(
            NetworkRequestEvent(
                id = id, via = "ktor", phase = "DONE", method = response.call.request.method.value,
                host = response.call.request.url.host, path = response.call.request.url.encodedPath,
                status = response.status.value, tookMs = (System.nanoTime() - began) / 1_000_000,
                contentLength = response.contentLength() ?: -1,
            )
        )
    }
}

private class NetworkGateInterceptor : Interceptor {

    override fun intercept(
        chain: Interceptor.Chain
    ): okhttp3.Response {
        val request = chain.request()

        NetworkGate.requireOnline(request.url.host)

        if (NetworkGate.observer == null) return chain.proceed(request)

        val id = NetworkGate.nextRequestId()
        val host = request.url.host
        val path = request.url.encodedPath
        NetworkGate.report(
            NetworkRequestEvent(
                id = id, via = "okhttp", phase = "START", method = request.method,
                host = host, path = path, origin = NetworkGate.callerFrames(),
            )
        )
        val began = System.nanoTime()
        try {
            val response = chain.proceed(request)
            NetworkGate.report(
                NetworkRequestEvent(
                    id = id, via = "okhttp", phase = "DONE", method = request.method, host = host, path = path,
                    status = response.code, tookMs = (System.nanoTime() - began) / 1_000_000,
                    contentLength = response.body?.contentLength() ?: -1,
                )
            )
            return response
        } catch (e: Exception) {
            NetworkGate.report(
                NetworkRequestEvent(
                    id = id, via = "okhttp", phase = "FAIL", method = request.method, host = host, path = path,
                    tookMs = (System.nanoTime() - began) / 1_000_000, error = e.javaClass.simpleName,
                )
            )
            throw e
        }
    }
}

fun ktor(
    configure: HttpClientConfig<OkHttpConfig>.() -> Unit
): HttpClient {
    return HttpClient(OkHttp) {
        install(NetworkGatePlugin)
        configure()
    }
}

fun ktorCio(
    configure: HttpClientConfig<CIOEngineConfig>.() -> Unit
): HttpClient {
    return HttpClient(CIO) {
        install(NetworkGatePlugin)
        configure()
    }
}

fun okhttp(
    configure: OkHttpClient.Builder.() -> Unit
): OkHttpClient {
    return OkHttpClient.Builder()
        .addInterceptor(NetworkGateInterceptor())
        .apply(configure)
        .build()
}
