package com.nikhil.yt.innertube.net

import io.ktor.client.HttpClient
import io.ktor.client.HttpClientConfig
import io.ktor.client.engine.cio.CIO
import io.ktor.client.engine.cio.CIOEngineConfig
import io.ktor.client.engine.okhttp.OkHttp
import io.ktor.client.engine.okhttp.OkHttpConfig
import io.ktor.client.plugins.api.createClientPlugin
import okhttp3.Interceptor
import okhttp3.OkHttpClient

private val NetworkGatePlugin = createClientPlugin("NetworkGate") {
    onRequest { request, _ ->
        NetworkGate.requireOnline(request.url.host)
    }
}

private class NetworkGateInterceptor : Interceptor {

    override fun intercept(
        chain: Interceptor.Chain
    ): okhttp3.Response {
        val request = chain.request()

        NetworkGate.requireOnline(request.url.host)

        return chain.proceed(request)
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
