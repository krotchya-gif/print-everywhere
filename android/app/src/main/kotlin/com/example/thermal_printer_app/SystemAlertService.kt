package com.example.thermal_printer_app

import android.app.Service
import android.content.Context
import android.content.Intent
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

/**
 * Service untuk menampilkan System Alert Window (dialog popup di atas aplikasi lain).
 * Mirip seperti RawBT - dialog print muncul tanpa harus buka aplikasi penuh.
 */
class SystemAlertService : Service() {
    companion object {
        const val TAG = "SystemAlertService"
        
        const val ACTION_SHOW_DIALOG = "com.example.thermal_printer_app.SHOW_DIALOG"
        const val ACTION_HIDE_DIALOG = "com.example.thermal_printer_app.HIDE_DIALOG"
        
        const val EXTRA_PRINTER_NAME = "printer_name"
        const val EXTRA_PRINTER_ADDRESS = "printer_address"
        const val EXTRA_PRINTER_TYPE = "printer_type"
        const val EXTRA_PRINT_DATA = "print_data"
    }
    
    private var windowManager: WindowManager? = null
    private var alertView: View? = null
    private val handler = Handler(Looper.getMainLooper())
    
    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
    }
    
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "onStartCommand: ${intent?.action}")
        
        when (intent?.action) {
            ACTION_SHOW_DIALOG -> showAlertDialog(intent)
            ACTION_HIDE_DIALOG -> hideAlertDialog()
        }
        
        return START_NOT_STICKY
    }
    
    private fun showAlertDialog(intent: Intent) {
        // Remove existing view if any
        hideAlertDialog()
        
        val printerName = intent.getStringExtra(EXTRA_PRINTER_NAME) ?: "Unknown Printer"
        val printerAddress = intent.getStringExtra(EXTRA_PRINTER_ADDRESS) ?: ""
        val printerType = intent.getStringExtra(EXTRA_PRINTER_TYPE) ?: "bluetooth"
        val printData = intent.getStringExtra(EXTRA_PRINT_DATA) ?: ""
        
        // Create the alert view using built-in layouts
        alertView = createAlertView(printerName, printerAddress, printerType, printData)
        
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
        printData: String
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
                hideAlertDialog()
            }
        }
        buttonContainer.addView(cancelButton)
        
        // Print button
        val printButton = Button(context).apply {
            text = "PRINT"
            setOnClickListener {
                // Show progress
                progressBar.visibility = View.VISIBLE
                statusView.text = "Status: Mengirim ke printer..."
                statusView.setTextColor(0xFFFF9800.toInt())
                
                // Send print command to Flutter via broadcast
                sendPrintCommand(printerAddress, printerType, printData)
                
                // Auto close after 3 seconds
                handler.postDelayed({
                    hideAlertDialog()
                }, 3000)
            }
        }
        buttonContainer.addView(printButton)
        
        container.addView(buttonContainer)
        
        return container
    }
    
    private fun sendPrintCommand(address: String, type: String, data: String) {
        // Broadcast to Flutter side
        val intent = Intent("com.example.thermal_printer_app.PRINT_COMMAND").apply {
            putExtra("address", address)
            putExtra("type", type)
            putExtra("data", data)
        }
        sendBroadcast(intent)
        Log.d(TAG, "Print command broadcast sent")
    }
    
    private fun hideAlertDialog() {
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
    
    override fun onBind(intent: Intent?): IBinder? = null
    
    override fun onDestroy() {
        super.onDestroy()
        hideAlertDialog()
    }
}
