package at.kuechenzauber.kuechenzauber

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.ArrayDeque
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private data class IncomingFile(val uri: Uri?)
    private val pending = ArrayDeque<IncomingFile>()
    private val reader = Executors.newSingleThreadExecutor()
    private var recipeChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        recipeChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "at.kuechenzauber.kuechenzauber/recipe_files"
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method != "takeNext") {
                    result.notImplemented()
                } else {
                    val file = pending.pollFirst()
                    if (file == null) {
                        result.success(null)
                    } else {
                        // Never block the Android UI thread on a content provider.
                        reader.execute {
                            val response: Map<String, Any> = try {
                                mapOf("bytes" to readRecipe(file.uri))
                            } catch (_: Exception) {
                                mapOf("error" to "Rezeptdatei nicht lesbar oder größer als 2 MB.")
                            }
                            runOnUiThread { result.success(response) }
                        }
                    }
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) receiveFile(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receiveFile(intent)
    }

    @Suppress("DEPRECATION")
    private fun receiveFile(intent: Intent?) {
        if (intent == null) return
        val uri = try {
            when (intent.action) {
                Intent.ACTION_VIEW -> intent.data
                Intent.ACTION_SEND -> intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                    ?: intent.clipData?.takeIf { it.itemCount == 1 }?.getItemAt(0)?.uri
                else -> return
            }
        } catch (_: Exception) {
            null
        }
        // Keep the content URI only in memory; no storage permission or network fetch.
        if (pending.size < 8) pending.addLast(IncomingFile(uri))
        recipeChannel?.invokeMethod("filesAvailable", null)
    }

    private fun readRecipe(uri: Uri?): ByteArray {
        require(uri?.scheme == "content") { "Unsupported URI" }
        val stream = contentResolver.openInputStream(requireNotNull(uri))
            ?: throw IllegalArgumentException("No stream")
        return stream.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            var total = 0
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                total += n
                require(total <= 2 * 1024 * 1024) { "File too large" }
                output.write(buffer, 0, n)
            }
            output.toByteArray()
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        recipeChannel?.setMethodCallHandler(null)
        recipeChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        reader.shutdownNow()
        super.onDestroy()
    }
}
