package com.printeverywhere.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        const val CHANNEL = "com.printeverywhere.app/print_service"
        const val EVENT_CHANNEL = "com.printeverywhere.app/print_events"
        const val TAG = "MainActivity"
    }
    
    private var printEventSink: EventChannel.EventSink? = null
    private lateinit var printReceiver: BroadcastReceiver

    // Queue event print ketika Flutter belum listen (sink null).
    // Di-flush saat Flutter mulai listen — mencegah command hilang.
    private val pendingEvents = mutableListOf<Map<String, Any?>>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Register broadcast receiver for print commands from SystemAlertService
        printReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action == "com.printeverywhere.app.PRINT_COMMAND") {
                    val address = intent.getStringExtra("address") ?: ""
                    val type = intent.getStringExtra("type") ?: ""
                    val data = intent.getStringExtra("data") ?: ""
                    val charset = intent.getStringExtra("charset") ?: "utf-8"

                    Log.d(TAG, "Received print command for $address")

                    dispatchPrintEvent(mapOf(
                        "type" to "print_command",
                        "address" to address,
                        "printerType" to type,
                        "data" to data,
                        "charset" to charset
                    ))
                }
            }
        }
        
        val filter = IntentFilter("com.printeverywhere.app.PRINT_COMMAND")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // NOT_EXPORTED: hanya broadcast dari app ini sendiri yang diterima.
            registerReceiver(printReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(printReceiver, filter)
        }
    }
    
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // Method Channel for service control
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startService" -> {
                    val printerName = call.argument<String>("printerName") ?: "Unknown"
                    val printerAddress = call.argument<String>("printerAddress") ?: ""
                    val printerType = call.argument<String>("printerType") ?: "bluetooth"
                    
                    startPrintService(printerName, printerAddress, printerType)
                    result.success(true)
                }
                "stopService" -> {
                    stopPrintService()
                    result.success(true)
                }
                "isServiceRunning" -> {
                    result.success(PrintForegroundService.isRunning)
                }
                "getAndroidSdkInt" -> {
                    result.success(Build.VERSION.SDK_INT)
                }
                "getFilesDir" -> {
                    // Untuk file logger rotatif (tanpa dependency path_provider).
                    result.success(filesDir.absolutePath)
                }
                "openUrl" -> {
                    // Buka URL eksternal (mis. unduh APK update) tanpa plugin.
                    val url = call.argument<String>("url") ?: ""
                    try {
                        val intent = Intent(
                            Intent.ACTION_VIEW,
                            android.net.Uri.parse(url)
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        Log.w(TAG, "openUrl gagal: ${e.message}")
                        result.success(false)
                    }
                }
                "canDrawOverlays" -> {
                    result.success(canDrawOverlays())
                }
                "requestOverlayPermission" -> {
                    requestOverlayPermission()
                    result.success(true)
                }
                "showPrintDialog" -> {
                    val printerName = call.argument<String>("printerName") ?: "Unknown"
                    val printerAddress = call.argument<String>("printerAddress") ?: ""
                    val printerType = call.argument<String>("printerType") ?: "bluetooth"
                    val printData = call.argument<String>("printData") ?: ""
                    
                    showPrintDialog(printerName, printerAddress, printerType, printData)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        
        // Event Channel for receiving print commands
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EVENT_CHANNEL
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                printEventSink = events

                // Flush event yang sempat masuk sebelum Flutter siap
                val queued = synchronized(pendingEvents) {
                    val copy = pendingEvents.toList()
                    pendingEvents.clear()
                    copy
                }
                queued.forEach { events?.success(it) }
                if (queued.isNotEmpty()) Log.d(TAG, "Flushed ${queued.size} pending print events")
            }

            override fun onCancel(arguments: Any?) {
                printEventSink = null
            }
        })
    }

    /** Kirim event ke Flutter, atau simpan di queue bila sink belum siap. */
    private fun dispatchPrintEvent(event: Map<String, Any?>) {
        val sink = printEventSink
        if (sink != null) {
            sink.success(event)
        } else {
            synchronized(pendingEvents) { pendingEvents.add(event) }
            Log.w(TAG, "Event sink null — event queued (${pendingEvents.size} total)")
        }
    }
    
    private fun startPrintService(printerName: String, printerAddress: String, printerType: String) {
        val intent = Intent(this, PrintForegroundService::class.java).apply {
            action = PrintForegroundService.ACTION_START
            putExtra(PrintForegroundService.EXTRA_PRINTER_NAME, printerName)
            putExtra(PrintForegroundService.EXTRA_PRINTER_ADDRESS, printerAddress)
            putExtra(PrintForegroundService.EXTRA_PRINTER_TYPE, printerType)
        }
        
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
        
        Log.d(TAG, "Print service started")
    }
    
    private fun stopPrintService() {
        val intent = Intent(this, PrintForegroundService::class.java).apply {
            action = PrintForegroundService.ACTION_STOP
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
        Log.d(TAG, "Print service stopped")
    }

    private fun showPrintDialog(printerName: String, printerAddress: String, printerType: String, printData: String) {
        val intent = Intent(this, SystemAlertService::class.java).apply {
            action = SystemAlertService.ACTION_SHOW_DIALOG
            putExtra(SystemAlertService.EXTRA_PRINTER_NAME, printerName)
            putExtra(SystemAlertService.EXTRA_PRINTER_ADDRESS, printerAddress)
            putExtra(SystemAlertService.EXTRA_PRINTER_TYPE, printerType)
            putExtra(SystemAlertService.EXTRA_PRINT_DATA, printData)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
        Log.d(TAG, "Print dialog shown")
    }
    
    private fun canDrawOverlays(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
    }
    
    private fun requestOverlayPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
            val intent = Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                android.net.Uri.parse("package:$packageName")
            )
            startActivity(intent)
        }
    }
    
    override fun onDestroy() {
        super.onDestroy()
        unregisterReceiver(printReceiver)
    }
}
