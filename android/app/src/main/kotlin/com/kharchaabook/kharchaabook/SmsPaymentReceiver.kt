package com.kharchaabook.kharchaabook

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import android.telephony.SmsMessage

/**
 * Listens for real-time incoming official bank credit/debit SMS messages.
 *
 * Groups multi-part PDU segments by (sender, timestamp) so:
 * - Long multi-part bank SMS are reassembled intact, AND
 * - When more than one SMS arrives back-to-back or in the same broadcast,
 *   EVERY distinct bank message is read and emitted individually.
 */
class SmsPaymentReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        if (intent?.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        if (messages.isEmpty()) return

        // Group PDU segments into individual SMS messages cleanly
        val grouped = LinkedHashMap<String, MutableList<SmsMessage>>()
        for (msg in messages) {
            val sender = msg.displayOriginatingAddress.orEmpty()
            val key = "$sender|${msg.timestampMillis}"
            grouped.getOrPut(key) { mutableListOf() }.add(msg)
        }

        for ((_, parts) in grouped) {
            val sender = parts.firstOrNull()?.displayOriginatingAddress.orEmpty()
            val body = parts.joinToString(separator = "") { it.messageBody.orEmpty() }.trim()
            val timestamp = parts.firstOrNull()?.timestampMillis ?: System.currentTimeMillis()

            if (!KharchaaPaymentHub.isSafeFinancialMessage(sender, body)) continue

            KharchaaPaymentHub.emit(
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
