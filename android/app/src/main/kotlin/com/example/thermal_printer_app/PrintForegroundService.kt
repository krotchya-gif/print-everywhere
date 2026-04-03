package com.example.thermal_printer_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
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
        
        const val ACTION_START = "com.example.thermal_printer_app.START_SERVICE"
        const val ACTION_STOP = "com.example.thermal_printer_app.STOP_SERVICE"
        const val ACTION_PRINT_REQUEST = "com.example.thermal_printer_app.PRINT_REQUEST"
        
        const val EXTRA_PRINTER_NAME = "printer_name"
        const val EXTRA_PRINTER_ADDRESS = "printer_address"
        const val EXTRA_PRINTER_TYPE = "printer_type"
        const val EXTRA_PRINT_DATA = "print_data"
        
        @Volatile
        var isRunning = false
            private set
    }
    
    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "Service created")
        createNotificationChannel()
    }
    
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "onStartCommand: ${intent?.action}")
        
        when (intent?.action) {
            ACTION_START -> {
                startForegroundService()
            }
            ACTION_STOP -> {
                stopForegroundService()
            }
            ACTION_PRINT_REQUEST -> {
                handlePrintRequest(intent)
            }
        }
        
        return START_STICKY
    }
    
    private fun startForegroundService() {
        Log.d(TAG, "Starting foreground service")
        
        val notification = buildNotification(
            title = "Print Service Aktif",
            content = "Printer siap menerima print request"
        )
        
        startForeground(NOTIFICATION_ID, notification)
        isRunning = true
    }
    
    private fun stopForegroundService() {
        Log.d(TAG, "Stopping foreground service")
        isRunning = false
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }
    
    private fun handlePrintRequest(intent: Intent) {
        val printerName = intent.getStringExtra(EXTRA_PRINTER_NAME) ?: "Unknown"
        val printerAddress = intent.getStringExtra(EXTRA_PRINTER_ADDRESS) ?: ""
        val printerType = intent.getStringExtra(EXTRA_PRINTER_TYPE) ?: "bluetooth"
        val printData = intent.getStringExtra(EXTRA_PRINT_DATA) ?: ""
        
        Log.d(TAG, "Print request: $printerName @ $printerAddress")
        
        // Update notification
        updateNotification(
            title = "Mencetak ke $printerName",
            content = "Mengirim data ke printer..."
        )
        
        // Launch System Alert Dialog
        val alertIntent = Intent(this, SystemAlertService::class.java).apply {
            action = SystemAlertService.ACTION_SHOW_DIALOG
            putExtra(SystemAlertService.EXTRA_PRINTER_NAME, printerName)
            putExtra(SystemAlertService.EXTRA_PRINTER_ADDRESS, printerAddress)
            putExtra(SystemAlertService.EXTRA_PRINTER_TYPE, printerType)
            putExtra(SystemAlertService.EXTRA_PRINT_DATA, printData)
        }
        startService(alertIntent)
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
