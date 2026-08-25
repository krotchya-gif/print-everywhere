package com.printeverywhere.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat

/**
 * Foreground Service untuk background printing.
 * Service ini berjalan terus meski aplikasi ditutup,
 * memungkinkan print tanpa harus membuka aplikasi.
 */
class PrintForegroundService : Service() {
    companion object {
        const val TAG = "PrintForegroundService"
        const val CHANNEL_ID = "print_service_channel"
        const val CHANNEL_NAME = "Print Service"
        const val NOTIFICATION_ID = 1001
        
        const val ACTION_START = "com.printeverywhere.app.START_SERVICE"
        const val ACTION_STOP = "com.printeverywhere.app.STOP_SERVICE"
        const val ACTION_PRINT_REQUEST = "com.printeverywhere.app.PRINT_REQUEST"
        const val ACTION_REPRINT_LAST = "com.printeverywhere.app.REPRINT_LAST"
        
        const val EXTRA_PRINTER_NAME = "printer_name"
        const val EXTRA_PRINTER_ADDRESS = "printer_address"
        const val EXTRA_PRINTER_TYPE = "printer_type"
        const val EXTRA_PRINT_DATA = "print_data"

        // Payload deep link (dari DeepLinkTrampolineActivity)
        const val EXTRA_PRINT_TEXT = "print_text"
        const val EXTRA_PRINT_CHARSET = "print_charset"

        @Volatile
        var isRunning = false
            private set

        // Konfigurasi printer default yang disimpan saat service di-start
        // dari Flutter (Settings toggle). Dipakai untuk print request yang
        // tidak membawa info printer eksplisit (mis. deep link trampoline).
        @Volatile
        var configuredPrinterName: String? = null
            private set

        @Volatile
        var configuredPrinterAddress: String? = null
            private set

        @Volatile
        var configuredPrinterType: String? = null
            private set
    }
    
    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "Service created")
        createNotificationChannel()
    }
    
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action
        Log.d(TAG, "onStartCommand: $action")

        when (action) {
            ACTION_STOP -> {
                // startForeground WAJIB dipanggil dulu (aturan
                // startForegroundService berlaku untuk setiap start,
                // termasuk stop dari background), baru boleh stop.
                startForegroundWithType()
                stopForegroundService()
            }
            ACTION_PRINT_REQUEST -> intent?.let {
                // Sama seperti di atas: pastikan state foreground valid
                // untuk start ini sebelum proses apapun.
                startForegroundWithType()
                handlePrintRequest(it)
            }
            ACTION_REPRINT_LAST -> {
                // Quick action dari notifikasi: cetak ulang payload terakhir.
                startForegroundWithType()
                reprintLast()
            }
            else -> {
                // ACTION_START, ATAU restart START_STICKY dengan intent null:
                // startForeground WAJIB dipanggil secepatnya agar tidak kena
                // ForegroundServiceDidNotStartInTimeException.
                startForegroundWithType()
                if (intent?.hasExtra(EXTRA_PRINTER_ADDRESS) == true) {
                    savePrinterConfig(intent)
                }
            }
        }

        return START_STICKY
    }

    private fun savePrinterConfig(intent: Intent) {
        configuredPrinterName = intent.getStringExtra(EXTRA_PRINTER_NAME) ?: "Unknown"
        configuredPrinterAddress = intent.getStringExtra(EXTRA_PRINTER_ADDRESS) ?: ""
        configuredPrinterType = intent.getStringExtra(EXTRA_PRINTER_TYPE) ?: "bluetooth"
        Log.d(TAG, "Printer config saved: $configuredPrinterName @ $configuredPrinterAddress")
    }

    private fun startForegroundWithType() {
        Log.d(TAG, "Starting foreground service (connectedDevice)")

        val notification = buildNotification(
            title = "Print Service Aktif",
            content = "Printer siap menerima print request"
        )

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            // API 29+: wajib deklarasikan FGS type yang sama dengan manifest.
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        isRunning = true
    }
    
    private fun stopForegroundService() {
        Log.d(TAG, "Stopping foreground service")
        isRunning = false
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }
    
    private fun handlePrintRequest(intent: Intent) {
        // Info printer: dari intent eksplisit, fallback ke printer tersimpan
        // saat service di-start (dipakai alur deep link trampoline).
        val printerName = intent.getStringExtra(EXTRA_PRINTER_NAME)
            ?: configuredPrinterName ?: "Unknown"
        val printerAddress = intent.getStringExtra(EXTRA_PRINTER_ADDRESS)
            ?: configuredPrinterAddress ?: ""
        val printerType = intent.getStringExtra(EXTRA_PRINTER_TYPE)
            ?: configuredPrinterType ?: "bluetooth"

        // Payload: EXTRA_PRINT_TEXT (deep link) atau EXTRA_PRINT_DATA (legacy)
        val printData = intent.getStringExtra(EXTRA_PRINT_TEXT)
            ?: intent.getStringExtra(EXTRA_PRINT_DATA) ?: ""
        val printCharset = intent.getStringExtra(EXTRA_PRINT_CHARSET) ?: "utf-8"

        Log.d(TAG, "Print request: $printerName @ $printerAddress ($printCharset, ${printData.length} chars)")

        if (printerAddress.isEmpty() || printData.isEmpty()) {
            Log.w(TAG, "Print request ignored: address/data kosong")
            return
        }

        // Update notification
        updateNotification(
            title = "Mencetak ke $printerName",
            content = "Mengirim data ke printer..."
        )

        // Launch System Alert Dialog
        // startForegroundService: app bisa berada di background saat ini,
        // startService biasa akan crash IllegalStateException di API 26+.
        val alertIntent = Intent(this, SystemAlertService::class.java).apply {
            action = SystemAlertService.ACTION_SHOW_DIALOG
            putExtra(SystemAlertService.EXTRA_PRINTER_NAME, printerName)
            putExtra(SystemAlertService.EXTRA_PRINTER_ADDRESS, printerAddress)
            putExtra(SystemAlertService.EXTRA_PRINTER_TYPE, printerType)
            putExtra(SystemAlertService.EXTRA_PRINT_DATA, printData)
            putExtra(SystemAlertService.EXTRA_PRINT_CHARSET, printCharset)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(alertIntent)
        } else {
            startService(alertIntent)
        }
    }
    
    /** Quick action "Cetak ulang": kirim ulang payload terakhir (native BT). */
    private fun reprintLast() {
        val last = PrintNativeEngine.takeLastPrint()
        if (last == null) {
            Log.w(TAG, "Reprint: tidak ada payload cache")
            updateNotification(
                title = "Tidak ada data cetak",
                content = "Belum pernah cetak via service ini"
            )
            return
        }
        val (address, bytes) = last
        Log.d(TAG, "Reprint ${bytes.size} bytes to $address")
        updateNotification(title = "Cetak ulang...", content = "Mengirim ke printer...")

        Thread {
            PrintNativeEngine.sendBluetoothBytes(
                applicationContext,
                address = address,
                deviceLabel = "Cetak ulang",
                bytes = bytes,
                callback = object : PrintNativeEngine.Callback {
                    override fun onProgress(sentBytes: Int, totalBytes: Int) {
                        val pct = if (totalBytes > 0) sentBytes * 100 / totalBytes else 0
                        updateNotification(
                            title = "Cetak ulang ($pct%)",
                            content = "Mengirim $sentBytes/$totalBytes byte"
                        )
                    }

                    override fun onSuccess() {
                        updateNotification(
                            title = "✅ Cetak ulang selesai",
                            content = "Printer: siap menerima print request"
                        )
                    }

                    override fun onFailure(message: String) {
                        updateNotification(
                            title = "❌ Cetak ulang gagal",
                            content = message
                        )
                    }
                }
            )
        }.start()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Print Everywhere background service"
                setShowBadge(false)
            }
            
            val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.createNotificationChannel(channel)
        }
    }
    
    private fun buildNotification(title: String, content: String): Notification {
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(content)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setOngoing(true)
            .setSilent(true)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            builder.setContentIntent(pendingIntent)

            // Quick action: Cetak ulang terakhir (hanya bila ada payload cache).
            if (PrintNativeEngine.hasLastPrint) {
                val reprintIntent = PendingIntent.getService(
                    this, 1,
                    Intent(this, PrintForegroundService::class.java).setAction(ACTION_REPRINT_LAST),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
                builder.addAction(0, "Cetak ulang", reprintIntent)
            }

            // Quick action: Matikan service.
            val stopIntent = PendingIntent.getService(
                this, 2,
                Intent(this, PrintForegroundService::class.java).setAction(ACTION_STOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            builder.addAction(0, "Matikan", stopIntent)
        }

        return builder.build()
    }

    private fun updateNotification(title: String, content: String) {
        val notification = buildNotification(title, content)
        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        notificationManager.notify(NOTIFICATION_ID, notification)
    }
    
    override fun onBind(intent: Intent?): IBinder? = null
    
    override fun onDestroy() {
        super.onDestroy()
        Log.d(TAG, "Service destroyed")
        isRunning = false
    }
}
