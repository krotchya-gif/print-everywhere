package com.printeverywhere.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log

/**
 * Activity transparan (trampoline) untuk deep link `myprinter://print?...`.
 *
 * Alur target (mirip RawBT):
 * - Service aktif  → forward payload print ke [PrintForegroundService]
 *                    (overlay popup muncul di atas aplikasi lain, app TIDAK dibuka).
 * - Service mati   → lanjutkan ke [MainActivity] (popup dialog in-app via Flutter).
 */
class DeepLinkTrampolineActivity : Activity() {
    companion object {
        private const val TAG = "DeepLinkTrampoline"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val uri = intent?.data
        Log.d(TAG, "Deep link received: $uri")

        val payload = parsePayload(uri)

        if (payload != null && PrintForegroundService.isRunning) {
            forwardToService(payload.first, payload.second)
        } else {
            // Alur in-app: buka MainActivity, Flutter yang tampilkan popup.
            val main = Intent(this, MainActivity::class.java).apply {
                action = Intent.ACTION_VIEW
                data = uri
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
            startActivity(main)
        }

        finish()
    }

    /**
     * Parse `myprinter://print?charset=utf-8&text=...`.
     * getQueryParameter() sudah decode %XX dan '+' sebagai spasi.
     */
    private fun parsePayload(uri: Uri?): Pair<String, String>? {
        if (uri == null || uri.scheme != "myprinter") return null

        val host = uri.host
        val path = host?.takeIf { it.isNotEmpty() } ?: uri.path
        if (path != null && path != "print" && path.isNotEmpty()) return null

        val text = uri.getQueryParameter("text")
        if (text.isNullOrEmpty()) return null

        val charset = uri.getQueryParameter("charset") ?: "utf-8"
        return text to charset
    }

    private fun forwardToService(text: String, charset: String) {
        val svc = Intent(this, PrintForegroundService::class.java).apply {
            action = PrintForegroundService.ACTION_PRINT_REQUEST
            putExtra(PrintForegroundService.EXTRA_PRINT_TEXT, text)
            putExtra(PrintForegroundService.EXTRA_PRINT_CHARSET, charset)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(svc)
        } else {
            startService(svc)
        }
        Log.d(TAG, "Print request forwarded to background service ($charset)")
    }
}
