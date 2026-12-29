package app.formsaathi.form_saathi

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Receives files from other apps: "Share → Form Saathi" (WhatsApp, Gallery,
 * Files) and "Open with → Form Saathi". Each file is copied into the app's
 * cache, because the content:// link another app gives is only readable for
 * a short time, and the local paths are handed to Flutter on the
 * "form_saathi/share" channel.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var restored = false
    private val main = Handler(Looper.getMainLooper())

    // Files from the intent that opened the app, until Flutter asks for them.
    private var initialFiles: List<String>? = null
    private var initialWaiting: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // After rotation or process restore the same intent comes back; it was
        // handled already.
        restored = savedInstanceState != null
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "form_saathi/share")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "initial" -> {
                    val ready = initialFiles
                    if (ready != null) {
                        result.success(ready)
                        initialFiles = emptyList()
                    } else {
                        initialWaiting = result
                    }
                }
                "open" -> result.success(openOutside(call.argument("path")!!, call.argument("type")!!))
                else -> result.notImplemented()
            }
        }
        val fromHistory = (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        if (restored || fromHistory) {
            initialFiles = emptyList()
        } else {
            copyInBackground(intent) { files ->
                val waiting = initialWaiting
                if (waiting != null) {
                    waiting.success(files)
                    initialWaiting = null
                    initialFiles = emptyList()
                } else {
                    initialFiles = files
                }
            }
        }
    }

    /** Opens a file of this app in another one, such as Word. False if none can. */
    private fun openOutside(path: String, type: String): Boolean = try {
        val uri = FileProvider.getUriForFile(this, "$packageName.files", File(path), File(path).name.replace(Regex("^(\\d+_)+"), ""))
        val view = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, type)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        // The chooser, without this app itself in it.
        val chooser = Intent.createChooser(view, null)
            .putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, arrayOf(componentName))
        val others = packageManager.queryIntentActivities(view, 0).any { it.activityInfo.packageName != packageName }
        if (others) startActivity(chooser)
        others
    } catch (e: Exception) {
        false
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        copyInBackground(intent) { files ->
            if (files.isNotEmpty()) channel?.invokeMethod("shared", files)
        }
    }

    private fun copyInBackground(intent: Intent?, done: (List<String>) -> Unit) {
        val uris = urisOf(intent)
        if (uris.isEmpty()) {
            done(emptyList())
            return
        }
        Thread {
            val files = uris.mapNotNull { copy(it) }
            main.post { done(files) }
        }.start()
    }

    @Suppress("DEPRECATION")
    private fun urisOf(intent: Intent?): List<Uri> {
        intent ?: return emptyList()
        return when (intent.action) {
            Intent.ACTION_SEND -> listOfNotNull(
                if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM),
            )
            Intent.ACTION_SEND_MULTIPLE ->
                (if (Build.VERSION.SDK_INT >= 33) intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                else intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)) ?: emptyList()
            Intent.ACTION_VIEW -> listOfNotNull(intent.data)
            else -> emptyList()
        }
    }

    private fun copy(uri: Uri): String? = try {
        val dir = File(cacheDir, "shared").apply { mkdirs() }
        val out = File(dir, "${System.nanoTime()}_${nameOf(uri)}")
        contentResolver.openInputStream(uri)?.use { input ->
            out.outputStream().use { input.copyTo(it) }
        } ?: return null
        out.absolutePath
    } catch (e: Exception) {
        null
    }

    private fun nameOf(uri: Uri): String {
        var name: String? = null
        if (uri.scheme == "content") {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) name = c.getString(0)
            }
        }
        if (name.isNullOrBlank()) name = uri.lastPathSegment?.substringAfterLast('/')
        if (name.isNullOrBlank()) name = "file"
        var safe = name!!.replace(Regex("[\\\\/:*?\"<>|]"), "_")
        // WhatsApp sometimes sends names without an extension; add one from the type.
        if (!safe.contains('.')) {
            when (contentResolver.getType(uri)) {
                "application/pdf" -> safe += ".pdf"
                "image/jpeg" -> safe += ".jpg"
                "image/png" -> safe += ".png"
                "image/webp" -> safe += ".webp"
                "application/vnd.openxmlformats-officedocument.wordprocessingml.document" -> safe += ".docx"
                "application/msword" -> safe += ".doc"
            }
        }
        return safe
    }
}
