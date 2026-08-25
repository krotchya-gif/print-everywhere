package com.printeverywhere.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.LayoutInflater
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.core.app.NotificationCompat

/**
 * Service untuk menampilkan System Alert Window (dialog popup di atas aplikasi lain).
 * Mirip seperti RawBT - dialog print muncul tanpa harus buka aplikasi penuh.
 *
 * Service ini berjalan sebagai foreground service (dengan notifikasi minim)
 * karena bisa di-start dari background via startForegroundService().
 */
class SystemAlertService : Service() {
    companion object {
        const val TAG = "SystemAlertService"

        const val ACTION_SHOW_DIALOG = "com.printeverywhere.app.SHOW_DIALOG"
        const val ACTION_HIDE_DIALOG = "com.printeverywhere.app.HIDE_DIALOG"

        const val EXTRA_PRINTER_NAME = "printer_name"
        const val EXTRA_PRINTER_ADDRESS = "printer_address"
        const val EXTRA_PRINTER_TYPE = "printer_type"
        const val EXTRA_PRINT_DATA = "print_data"
        const val EXTRA_PRINT_CHARSET = "print_charset"

        private const val NOTIFICATION_ID = 1002
        private const val CHANNEL_ID = "print_overlay_channel"
        private const val CHANNEL_NAME = "Print Dialog"
    }

    private var windowManager: WindowManager? = null
    private var alertView: View? = null
    private val handler = Handler(Looper.getMainLooper())

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "onStartCommand: ${intent?.action}")

        when (intent?.action) {
            ACTION_SHOW_DIALOG -> {
                // Wajib segera setelah startForegroundService (< 5 detik).
                startForegroundWithType()
                showAlertDialog(intent)
            }
            ACTION_HIDE_DIALOG -> hideDialogAndStop()
            else -> hideDialogAndStop()
        }

        return START_NOT_STICKY
    }
    
    private fun showAlertDialog(intent: Intent) {
        // Remove existing view if any
        removeAlertView()
        
        val printerName = intent.getStringExtra(EXTRA_PRINTER_NAME) ?: "Unknown Printer"
        val printerAddress = intent.getStringExtra(EXTRA_PRINTER_ADDRESS) ?: ""
        val printerType = intent.getStringExtra(EXTRA_PRINTER_TYPE) ?: "bluetooth"
        val printData = intent.getStringExtra(EXTRA_PRINT_DATA) ?: ""
        val printCharset = intent.getStringExtra(EXTRA_PRINT_CHARSET) ?: "utf-8"

        // Create the alert view using built-in layouts
        alertView = createAlertView(printerName, printerAddress, printerType, printData, printCharset)
        
        // Window layout parameters
        val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_SYSTEM_ALERT
        }
        
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            layoutType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
            WindowManager.LayoutParams.FLAG_DIM_BEHIND,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.CENTER
            dimAmount = 0.6f
        }
        
        try {
            windowManager?.addView(alertView, params)
            Log.d(TAG, "Alert dialog shown")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to show alert dialog", e)
        }
    }
    
    private fun createAlertView(
        printerName: String,
        printerAddress: String,
        printerType: String,
        printData: String,
        printCharset: String
    ): View {
        // Create a simple custom view programmatically
        val context = this
        
        // Main container
        val container = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(0xFF2D2D2D.toInt()) // Dark background
            setPadding(48, 48, 48, 48)
        }
        
        // Title
        val titleView = TextView(context).apply {
            text = "Print Everywhere"
            textSize = 20f
            setTextColor(0xFFFFFFFF.toInt())
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, 24)
        }
        container.addView(titleView)
        
        // Printer info
        val printerInfoView = TextView(context).apply {
            text = "Printer: $printerName"
            textSize = 16f
            setTextColor(0xFFAAAAAA.toInt())
            setPadding(0, 0, 0, 16)
        }
        container.addView(printerInfoView)
        
        // Status
        val statusView = TextView(context).apply {
            text = "Status: Siap mencetak"
            textSize = 14f
            setTextColor(0xFF4CAF50.toInt())
            setPadding(0, 0, 0, 24)
        }
        container.addView(statusView)
        
        // Progress bar (initially hidden)
        val progressBar = ProgressBar(context, null, android.R.attr.progressBarStyleHorizontal).apply {
            visibility = View.GONE
            isIndeterminate = true
            setPadding(0, 0, 0, 24)
        }
        container.addView(progressBar)
        
        // Button container
        val buttonContainer = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        
        // Cancel button
        val cancelButton = Button(context).apply {
            text = "CANCEL"
            setOnClickListener {
                hideDialogAndStop()
            }
        }
        buttonContainer.addView(cancelButton)

        // Print button
        val printButton = Button(context).apply {
            text = "PRINT"
            setOnClickListener {
                // Show progress
                progressBar.visibility = View.VISIBLE
                progressBar.isIndeterminate = true
                statusView.text = "Status: Mengirim ke printer..."
                statusView.setTextColor(0xFFFF9800.toInt())

                val onMainThread = Handler(Looper.getMainLooper())
                fun setStatus(text: String, color: Int) {
                    onMainThread.post {
                        statusView.text = text
                        statusView.setTextColor(color)
                    }
                }

                if (printerType.equals("bluetooth", ignoreCase = true)) {
                    // ── Jalur NATIVE: tidak bergantung Flutter engine ──
                    Thread {
                        PrintNativeEngine.sendBluetooth(
                            applicationContext,
                            address = printerAddress,
                            deviceLabel = printerName,
                            text = printData,
                            charset = printCharset,
                            callback = object : PrintNativeEngine.Callback {
                                override fun onProgress(sentBytes: Int, totalBytes: Int) {
                                    onMainThread.post {
                                        progressBar.isIndeterminate = false
                                        progressBar.max = totalBytes
                                        progressBar.progress = sentBytes
                                    }
                                    setStatus(
                                        "Status: Mengirim $sentBytes/$totalBytes byte...",
                                        0xFFFF9800.toInt()
                                    )
                                }

                                override fun onSuccess() {
                                    setStatus("Status: ✅ Terkirim ke printer", 0xFF4CAF50.toInt())
                                    onMainThread.postDelayed({ hideDialogAndStop() }, 1200)
                                }

                                override fun onFailure(message: String) {
                                    if (message.startsWith("CHARSET_UNSUPPORTED")) {
                                        // Charset non-native (cp437/cp850) → jalur Flutter lama.
                                        Log.w(TAG, "$message — fallback ke jalur Flutter")
                                        sendPrintCommand(printerAddress, printerType, printData, printCharset)
                                        onMainThread.postDelayed({ hideDialogAndStop() }, 3000)
                                        return
                                    }
                                    setStatus("Status: ❌ $message", 0xFFF44336.toInt())
                                    onMainThread.postDelayed({ hideDialogAndStop() }, 5000)
                                }
                            },
                        )
                    }.start()
                } else {
                    // ── Jalur WiFi/USB: tetap via broadcast ke Flutter ──
                    sendPrintCommand(printerAddress, printerType, printData, printCharset)

                    // Auto close after 3 seconds
                    handler.postDelayed({
                        hideDialogAndStop()
                    }, 3000)
                }
            }
        }
        buttonContainer.addView(printButton)
        
        container.addView(buttonContainer)
        
        return container
    }
    
    private fun sendPrintCommand(address: String, type: String, data: String, charset: String) {
        // Broadcast ke sisi Flutter.
        // setPackage wajib agar hanya receiver app ini yang menerima
        // (kompatibel dengan RECEIVER_NOT_EXPORTED di MainActivity).
        val intent = Intent("com.printeverywhere.app.PRINT_COMMAND").apply {
            setPackage(packageName)
            putExtra("address", address)
            putExtra("type", type)
            putExtra("data", data)
            putExtra("charset", charset)
        }
        sendBroadcast(intent)
        Log.d(TAG, "Print command broadcast sent ($charset)")
    }

    private fun hideDialogAndStop() {
        removeAlertView()
        stopSelf()
    }

    private fun removeAlertView() {
        alertView?.let { view ->
            try {
                windowManager?.removeView(view)
                Log.d(TAG, "Alert dialog hidden")
            } catch (e: Exception) {
                Log.e(TAG, "Failed to hide alert dialog", e)
            }
            alertView = null
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_MIN
            ).apply {
                description = "Print Everywhere overlay dialog"
                setShowBadge(false)
            }
            val notificationManager =
                getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.createNotificationChannel(channel)
        }
    }

    private fun startForegroundWithType() {
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun buildNotification(): Notification {
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Print Everywhere")
            .setContentText("Dialog print ditampilkan")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setOngoing(true)
            .setSilent(true)
            .build()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        super.onDestroy()
        removeAlertView()
    }
}
