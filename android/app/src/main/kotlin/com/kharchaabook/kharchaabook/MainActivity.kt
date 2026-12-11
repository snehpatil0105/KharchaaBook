package com.kharchaabook.kharchaabook

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.kharchaabook.app/payment_messages"
        private const val EVENT_CHANNEL = "com.kharchaabook.app/live_payment_stream"
        private const val SMS_PERMISSION_REQUEST_CODE = 4201
        private const val NOTIF_PERMISSION_REQUEST_CODE = 4202
        private const val ALERT_CHANNEL_ID = "kharchaabook_budget_alerts"
    }

    private var pendingSmsPermissionResult: MethodChannel.Result? = null
    private var pendingNotifPermissionResult: MethodChannel.Result? = null
    private var liveListener: ((Map<String, Any?>) -> Unit)? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPermissionStatus" -> {
                        result.success(
                            mapOf(
                                "smsGranted" to isSmsPermissionGranted(),
                                "notificationAccessGranted" to isNotificationListenerEnabled()
                            )
                        )
                    }
                    "requestSmsPermission" -> {
                        if (isSmsPermissionGranted()) {
                            result.success(true)
                        } else {
                            pendingSmsPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(
                                    Manifest.permission.READ_SMS,
                                    Manifest.permission.RECEIVE_SMS
                                ),
                                SMS_PERMISSION_REQUEST_CODE
                            )
                        }
                    }
                    "openNotificationSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS_ERROR", e.localizedMessage, null)
                        }
                    }
                    "scanRecentPaymentSms" -> {
                        if (!isSmsPermissionGranted()) {
                            result.error("SMS_PERMISSION_DENIED", "SMS permission not granted", null)
                            return@setMethodCallHandler
                        }
                        val days = (call.argument<Int>("days") ?: 7).coerceIn(1, 7)
                        try {
                            val messages = readFinancialSmsInbox(days)
                            result.success(messages)
                        } catch (e: Exception) {
                            result.error("SMS_READ_ERROR", e.localizedMessage, null)
                        }
                    }
                    "requestPostNotificationPermission" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                            result.success(true)
                        } else if (ContextCompat.checkSelfPermission(
                                this,
                                Manifest.permission.POST_NOTIFICATIONS
                            ) == PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success(true)
                        } else {
                            pendingNotifPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                NOTIF_PERMISSION_REQUEST_CODE
                            )
                        }
                    }
                    "showBudgetAlertNotification" -> {
                        val title = call.argument<String>("title") ?: "KharchaaBook Budget Alert"
                        val body = call.argument<String>("body") ?: "A spending limit was crossed."
                        val id = call.argument<Int>("id") ?: (System.currentTimeMillis() % 100000).toInt()
                        try {
                            showHeadsUpBudgetNotification(title, body, id)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    val cb: (Map<String, Any?>) -> Unit = { payload ->
                        events?.success(payload)
                    }
                    liveListener = cb
                    KharchaaPaymentHub.addListener(cb)
                }

                override fun onCancel(arguments: Any?) {
                    liveListener?.let { KharchaaPaymentHub.removeListener(it) }
                    liveListener = null
                }
            })
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SMS_PERMISSION_REQUEST_CODE) {
            val granted = isSmsPermissionGranted()
            pendingSmsPermissionResult?.success(granted)
            pendingSmsPermissionResult = null
        } else if (requestCode == NOTIF_PERMISSION_REQUEST_CODE) {
            val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.POST_NOTIFICATIONS
                ) == PackageManager.PERMISSION_GRANTED
            } else {
                true
            }
            pendingNotifPermissionResult?.success(granted)
            pendingNotifPermissionResult = null
        }
    }

    private fun isSmsPermissionGranted(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_SMS
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun isNotificationListenerEnabled(): Boolean {
        val enabled = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners"
        ) ?: return false
        val expected = ComponentName(
            this,
            KharchaaNotificationListener::class.java
        ).flattenToString()
        return enabled.split(":").any { it.equals(expected, ignoreCase = true) }
    }

    private fun readFinancialSmsInbox(days: Int): List<Map<String, Any?>> {
        val cutoffMillis = System.currentTimeMillis() - (days.toLong() * 24L * 60L * 60L * 1000L)
        val uri = Uri.parse("content://sms/inbox")
        val projection = arrayOf("address", "body", "date")
        val selection = "date >= ?"
        val selectionArgs = arrayOf(cutoffMillis.toString())
        val sortOrder = "date DESC"

        val results = mutableListOf<Map<String, Any?>>()
        val cursor = contentResolver.query(uri, projection, selection, selectionArgs, sortOrder)
        cursor?.use { c ->
            val addressIdx = c.getColumnIndex("address")
            val bodyIdx = c.getColumnIndex("body")
            val dateIdx = c.getColumnIndex("date")
            var scanned = 0
            while (c.moveToNext() && scanned < 1500 && results.size < 200) {
                scanned++
                val sender = if (addressIdx >= 0) c.getString(addressIdx).orEmpty() else ""
                val body = if (bodyIdx >= 0) c.getString(bodyIdx).orEmpty() else ""
                val timestamp = if (dateIdx >= 0) c.getLong(dateIdx) else System.currentTimeMillis()

                if (KharchaaPaymentHub.isSafeFinancialMessage(sender, body)) {
                    results.add(
                        mapOf(
                            "captureMethod" to "sms_auto",
                            "sender" to sender,
                            "title" to sender,
                            "body" to body,
                            "timestamp" to timestamp
                        )
                    )
                }
            }
        }
        return results
    }

    private fun showHeadsUpBudgetNotification(title: String, body: String, notificationId: Int) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                ALERT_CHANNEL_ID,
                "Budget & Parental Alerts",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Immediate pop-up notifications when a monthly or divided sub-budget limit is crossed."
                enableVibration(true)
                enableLights(true)
            }
            manager.createNotificationChannel(channel)
        }

        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getActivity(this, notificationId, launchIntent, pendingFlags)

        val notification = NotificationCompat.Builder(this, ALERT_CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()

        manager.notify(notificationId, notification)
    }
}
