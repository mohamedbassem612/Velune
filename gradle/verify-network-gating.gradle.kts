import org.gradle.api.GradleException

data class TemporaryNetworkException(
    val line: Int,
    val exactLine: String,
    val removalStep: String,
)

val temporaryNetworkExceptions = mapOf(
    "app/src/main/kotlin/com/nikhil/yt/ui/screens/LoginScreen.kt" to listOf(
        TemporaryNetworkException(
            line = 72,
            exactLine = "WebView(context).apply {",
            removalStep = "Step 3 - replace the login WebView with the gated login flow",
        ),
        TemporaryNetworkException(
            line = 126,
            exactLine = """loadUrl("https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmusic.youtube.com")""",
            removalStep = "Step 3 - replace the login WebView with the gated login flow",
        ),
    ),
    "app/src/main/kotlin/com/nikhil/yt/ui/screens/settings/PoTokenExtractionActivity.kt" to listOf(
        TemporaryNetworkException(
            line = 224,
            exactLine = "WebView(ctx).apply {",
            removalStep = "Step 3 - replace the PoToken extraction WebView with the gated flow",
        ),
    ),
    "app/src/main/kotlin/com/nikhil/yt/ui/screens/settings/DiscordLoginScreen.kt" to listOf(
        TemporaryNetworkException(
            line = 65,
            exactLine = "WebView(context).apply {",
            removalStep = "Step 3 - replace the Discord login WebView with the gated login flow",
        ),
        TemporaryNetworkException(
            line = 196,
            exactLine = """loadUrl("https://discord.com/login")""",
            removalStep = "Step 3 - replace the Discord login WebView with the gated login flow",
        ),
    ),
    "app/src/main/kotlin/com/nikhil/yt/utils/ResumableUpdateDownload.kt" to listOf(
        TemporaryNetworkException(
            line = 39,
            exactLine = "val connection = URL(url).openConnection() as HttpURLConnection",
            removalStep = "Step 4 - migrate resumable update downloads to the gated HTTP client",
        ),
    ),
    "app/src/main/kotlin/com/nikhil/yt/utils/DeltaUpdater.kt" to listOf(
        TemporaryNetworkException(
            line = 191,
            exactLine = "val connection = URL(url).openConnection() as HttpURLConnection",
            removalStep = "Step 4 - migrate DeltaUpdater downloads to the gated HTTP client",
        ),
        TemporaryNetworkException(
            line = 423,
            exactLine = "URL(manifestUrl).openConnection() as HttpURLConnection",
            removalStep = "Step 4 - migrate DeltaUpdater manifest requests to the gated HTTP client",
        ),
    ),
)

val allowedNetworkClientFile =
    "innertube/src/main/kotlin/com/nikhil/yt/innertube/net/GatedClients.kt"

val forbiddenNetworkPatterns = listOf(
    Regex("""\bHttpClient\s*\("""),
    Regex("""\bOkHttpClient\s*\("""),
    Regex("""\bOkHttpClient\s*\.\s*Builder\s*\("""),
    Regex("""\.openConnection\s*\("""),
    Regex("""\bWebView\s*\("""),
    Regex("""\bloadUrl\s*\(\s*"https?://"""),
)

val verifyNetworkClientGating =
    tasks.register("verifyNetworkClientGating") {
        group = "verification"
        description =
            "Rejects direct network-client construction outside GatedClients.kt."

        val kotlinSources = fileTree(rootDir) {
            include("**/*.kt")
            exclude(
                "**/build/**",
                "**/.gradle/**",
                "**/.git/**",
                ".codex-attachments/**",
            )
        }

        inputs.files(kotlinSources)

        doLast {
            val violations = mutableListOf<String>()
            val foundTemporaryExceptions = mutableSetOf<String>()

            kotlinSources.files
                .sortedBy { it.relativeTo(rootDir).invariantSeparatorsPath }
                .forEach { sourceFile ->
                    val relativePath =
                        sourceFile.relativeTo(rootDir).invariantSeparatorsPath

                    if (relativePath == allowedNetworkClientFile) {
                        return@forEach
                    }

                    sourceFile.useLines { lines ->
                        lines.forEachIndexed { index, line ->
                            if (forbiddenNetworkPatterns.none { it.containsMatchIn(line) }) {
                                return@forEachIndexed
                            }

                            val lineNumber = index + 1
                            val exceptionKey = "$relativePath:$lineNumber"
                            val exception =
                                temporaryNetworkExceptions[relativePath]
                                    ?.firstOrNull { it.line == lineNumber }

                            if (exception != null && line.trim() == exception.exactLine) {
                                foundTemporaryExceptions += exceptionKey
                            } else {
                                violations += "$exceptionKey: $line"
                            }
                        }
                    }
                }

            temporaryNetworkExceptions.forEach { (path, exceptions) ->
                exceptions.forEach { exception ->
                    val key = "$path:${exception.line}"
                    if (key !in foundTemporaryExceptions) {
                        violations +=
                            "$key: temporary exception no longer matches its expected source line. " +
                            "Remove this exception; intended removal: ${exception.removalStep}."
                    }
                }
            }

            if (violations.isNotEmpty()) {
                throw GradleException(
                    buildString {
                        appendLine("Network-gating verification failed.")
                        appendLine("Use the factories in GatedClients.kt.")
                        appendLine()
                        violations.forEach { appendLine(it) }
                    }
                )
            }
        }
    }

subprojects {
    tasks.matching { it.name == "check" }.configureEach {
        dependsOn(verifyNetworkClientGating)
    }
}
