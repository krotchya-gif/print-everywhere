package com.printeverywhere.app

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat
import java.io.IOException
import java.io.OutputStream
import java.util.Timer
import java.util.UUID
import kotlin.concurrent.schedule

/**
 * Engine cetak Bluetooth murni-native — TIDAK bergantung pada Flutter engine.
 *
 * Dipakai [SystemAlertService] saat user menekan PRINT di overlay, sehingga
 * background print tetap berfungsi walau aplikasi sudah dibunuh total
 * (swipe-away). Pola koneksi mengikuti `bluetooth_service.dart`:
 * createRfcommSocketToServiceRecord + fallback reflection `createRfcommSocket`.
 */
object PrintNativeEngine {
    private const val TAG = "PrintNativeEngine"

    /** UUID standar Serial Port Profile (SPP) untuk printer thermal. */
    private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")

    private const val MAX_RETRIES = 3
    private const val CONNECT_TIMEOUT_MS = 12_000L
    private const val CHUNK_SIZE = 512
    private const val CHUNK_DELAY_MS = 15L
    private const val RETRY_BACKOFF_MS = 600L

    // ── Last print (untuk quick action "Cetak Ulang" di notifikasi) ────────────

    @Volatile
    var lastPrintAddress: String? = null
        private set

    @Volatile
    var lastPrintLabel: String? = null
        private set

    @Volatile
    private var lastPrintBytes: ByteArray? = null

    val hasLastPrint: Boolean get() = lastPrintBytes != null && lastPrintAddress != null

    private fun rememberLastPrint(address: String, label: String?, bytes: ByteArray) {
        lastPrintAddress = address
        lastPrintLabel = label
        lastPrintBytes = bytes
    }

    /** Payload cetak terakhir untuk quick action; null bila tidak ada. */
    fun takeLastPrint(): Pair<String, ByteArray>? {
        val addr = lastPrintAddress ?: return null
        val bytes = lastPrintBytes ?: return null
        return addr to bytes
    }

    interface Callback {
        /** progress terkirim (bytes) dari total. */
        fun onProgress(sentBytes: Int, totalBytes: Int)

        fun onSuccess()

        /** Dipanggil sekali di akhir bila gagal, berisi penyebab yang user-readable. */
        fun onFailure(message: String)
    }

    /**
     * Encode teks + charset menjadi paket ESC/POS lengkap (init, encoding,
     * feed, cut). Return null bila charset tidak didukung native — pemanggil
     * harus fallback ke jalur Flutter (event queue).
     *
     * Mirror ringan dari ReceiptBuilder.buildRawText (Dart):
     * - utf-8 : ESC @ + utf8 bytes            (printer modern)
     * - gbk   : ESC @ + FS & + ASCII passthrough
     */
    fun buildEscPosBytes(text: String, charset: String): ByteArray? {
        val out = ArrayList<Byte>(text.length + 16)
        fun addAll(bytes: ByteArray) = bytes.forEach { out.add(it) }

        out.add(0x1B); out.add(0x40) // ESC @ reset

        when (charset.trim().lowercase()) {
            "utf-8" -> addAll(text.toByteArray(Charsets.UTF_8))
            "gbk" -> {
                out.add(0x1C); out.add(0x26) // FS & — mode GBK double-byte
                text.forEach { c ->
                    when {
                        c.code == 0x0A -> out.add(0x0A)
                        c.code in 0x20..0x7E -> out.add(c.code.toByte())
                        else -> out.add(0x3F) // '?'
                    }
                }
            }
            else -> return null // cp437/cp850 dll → fallback jalur Flutter
        }

        repeat(3) { out.add(0x0A) }      // line feeds
        out.add(0x1D); out.add(0x56); out.add(0x00) // GS V 0 cut
        return out.toByteArray()
    }

    /**
     * Kirim teks ke printer Bluetooth. Blocking — panggil dari worker thread!
     * Callback dijalankan di thread yang sama (pemanggil yang harus post ke UI).
     */
    fun sendBluetooth(
        context: Context,
        address: String,
        deviceLabel: String?,
        text: String,
        charset: String,
        callback: Callback,
    ) {
        val bytes = buildEscPosBytes(text, charset)
        if (bytes == null) {
            callback.onFailure("CHARSET_UNSUPPORTED:$charset")
            return
        }
        sendBluetoothBytes(context, address, deviceLabel, bytes, callback)
    }

    /** Versi bytes mentah (dipakai quick action "Cetak Ulang"). */
    fun sendBluetoothBytes(
        context: Context,
        address: String,
        deviceLabel: String?,
        bytes: ByteArray,
        callback: Callback,
    ) {
        if (!hasBluetoothConnectPermission(context)) {
            callback.onFailure(
                "Izin Bluetooth belum diberikan. Buka aplikasi sekali untuk grant izin."
            )
            return
        }

        val adapter = bluetoothAdapter(context)
        if (adapter == null || !adapter.isEnabled) {
            callback.onFailure("Bluetooth tidak aktif. Nyalakan Bluetooth lalu coba lagi.")
            return
        }

        rememberLastPrint(address, deviceLabel, bytes)

        var lastError: String = "unknown"
        for (attempt in 1..MAX_RETRIES) {
            try {
                Log.d(TAG, "Send attempt $attempt/$MAX_RETRIES to $address (${bytes.size} bytes)")
                transmit(adapter, address, bytes) { sent, total ->
                    callback.onProgress(sent, total)
                }
                Log.i(TAG, "Print OK to $address")
                callback.onSuccess()
                return
            } catch (e: Exception) {
                lastError = humanize(e)
                Log.w(TAG, "Attempt $attempt failed: $lastError")
                if (attempt < MAX_RETRIES) {
                    try {
                        Thread.sleep(RETRY_BACKOFF_MS * attempt)
                    } catch (_: InterruptedException) {
                    }
                }
            }
        }
        callback.onFailure(lastError)
    }

    // ── Low-level ───────────────────────────────────────────────────────────────

    @SuppressLint("MissingPermission") // sudah diguard hasBluetoothConnectPermission
    private fun transmit(
        adapter: BluetoothAdapter,
        address: String,
        bytes: ByteArray,
        progress: (Int, Int) -> Unit,
    ) {
        val device = try {
            adapter.getRemoteDevice(address)
        } catch (e: IllegalArgumentException) {
            throw IOException("Alamat Bluetooth tidak valid: $address")
        }

        adapter.cancelDiscovery()
        val socket = openSocket(device)
        var out: OutputStream? = null

        // Watchdog: paksa tutup socket agar connect() yang macet melempar IOException.
        val watchdog = Timer(true)
        try {
            watchdog.schedule(CONNECT_TIMEOUT_MS) {
                try {
                    socket.close()
                } catch (_: IOException) {
                }
            }
            socket.connect()

            out = socket.outputStream
            var sent = 0
            var index = 0
            while (index < bytes.size) {
                val len = minOf(CHUNK_SIZE, bytes.size - index)
                out.write(bytes, index, len)
                out.flush()
                index += len
                sent += len
                progress(sent, bytes.size)
                if (index < bytes.size) Thread.sleep(CHUNK_DELAY_MS)
            }

            // Beri printer waktu memproses buffer sebelum koneksi ditutup.
            Thread.sleep(250)
        } finally {
            watchdog.cancel()
            try {
                out?.close()
            } catch (_: IOException) {
            }
            try {
                socket.close()
            } catch (_: IOException) {
            }
        }
    }

    private fun openSocket(device: BluetoothDevice): BluetoothSocket {
        return try {
            device.createRfcommSocketToServiceRecord(SPP_UUID)
        } catch (e: SecurityException) {
            throw IOException("Izin Bluetooth ditolak: ${e.message}")
        } catch (e: IOException) {
            // Fallback reflection (beberapa chipset/ROM lama butuh channel 1)
            try {
                Log.w(TAG, "createRfcommSocketToServiceRecord gagal, coba reflection")
                val method = device.javaClass.getMethod(
                    "createRfcommSocket", Int::class.javaPrimitiveType
                )
                method.invoke(device, 1) as BluetoothSocket
            } catch (e2: Exception) {
                throw IOException("Gagal membuat socket BT: ${e2.message}")
            }
        }
    }

    private fun humanize(e: Exception): String = when {
        e.message?.contains("read failed", true) == true ||
            e.message?.contains("socket might closed", true) == true ->
            "Printer menolak koneksi. Pastikan printer menyala dan masih ter-pair."
        e.message?.contains("timeout", true) == true ->
            "Koneksi timeout (${CONNECT_TIMEOUT_MS / 1000}s). Printer mungkin di luar jangkauan."
        e is SecurityException -> "Izin Bluetooth belum diberikan."
        else -> e.message ?: e.javaClass.simpleName
    }

    // ── Helpers ─────────────────────────────────────────────────────────────────

    private fun bluetoothAdapter(context: Context): BluetoothAdapter? {
        val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter ?: BluetoothAdapter.getDefaultAdapter()
    }

    fun hasBluetoothConnectPermission(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return ContextCompat.checkSelfPermission(
            context, Manifest.permission.BLUETOOTH_CONNECT
        ) == PackageManager.PERMISSION_GRANTED
    }
}
