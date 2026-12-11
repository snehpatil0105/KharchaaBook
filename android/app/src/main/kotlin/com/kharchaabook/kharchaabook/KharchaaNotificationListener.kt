package com.kharchaabook.kharchaabook

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Captures real-time credit/debit notifications strictly from OFFICIAL banking
 * apps (ignoring non-bank telecom, promo, or third-party ad notifications).
 */
class KharchaaNotificationListener : NotificationListenerService() {

    companion object {
        private val OFFICIAL_BANK_PACKAGES = mapOf(
            // Public Sector Banks
            "com.sbi.lotusintouch" to "SBI",
            "com.sbi.SBIFreedomPlus" to "SBI",
            "com.Version1" to "PNB",
            "com.bankofbaroda.mconnect" to "Bank of Baroda",
            "com.canarabank.mobility" to "Canara Bank",
            "com.infrasoft.uboi" to "Union Bank of India",
            "com.boi.ua.android" to "Bank of India",
            "com.IndianBank.IndOASIS" to "Indian Bank",
            "com.infrasofttech.CentralBank" to "Central Bank of India",
            "com.fss.iob6" to "Indian Overseas Bank",
            "com.lcode.ucobank" to "UCO Bank",
            "com.infra.bom" to "Bank of Maharashtra",
            "com.psb.psbunic" to "Punjab & Sind Bank",
            // Private Sector Banks
            "com.snapwork.hdfc" to "HDFC Bank",
            "com.csam.icici.bank.imobile" to "ICICI Bank",
            "com.axis.mobile" to "Axis Bank",
            "com.msf.kbank.mobile" to "Kotak Mahindra Bank",
            "com.indusind.indusmobile" to "IndusInd Bank",
            "in.co.yesbank.yesmobile" to "YES Bank",
            "com.idfcfirstbank.optimus" to "IDFC FIRST Bank",
            "com.snapwork.IDBI" to "IDBI Bank",
            "com.fedmobile" to "Federal Bank",
            "com.rblbank.mobank" to "RBL Bank",
            "com.bandhan.mbandhan" to "Bandhan Bank",
            "com.SIBMobile" to "South Indian Bank",
            "com.kvb.mobile" to "Karur Vysya Bank",
            "com.cub.plus.gui" to "City Union Bank",
            "com.lcode.kbl" to "Karnataka Bank",
            "com.tmb.tmbmbank" to "Tamilnad Mercantile Bank",
            "com.jkb.mPayDelight" to "J&K Bank",
            "com.dcb.mobile.banking" to "DCB Bank",
            "com.csb.csbmobile" to "CSB Bank",
            "com.dhanbank.dhanmobile" to "Dhanlaxmi Bank",
            // Small Finance & Payments Banks
            "com.aubank.aupay.bhimupi" to "AU Small Finance Bank",
            "com.equitas.mobilebanking" to "Equitas Small Finance Bank",
            "com.ujjivan.mobilebanking" to "Ujjivan Small Finance Bank",
            "com.suryoday.mobilebanking" to "Suryoday Small Finance Bank",
            "com.ippb.mobile" to "India Post Payments Bank",
            "com.myairtelapp" to "Airtel Payments Bank",
            "com.fino.bpay" to "Fino Payments Bank",
            // Co-operative & Foreign Banks
            "com.saraswat.mobilebanking" to "Saraswat Bank",
            "com.cosmosbank.cosmosmbanking" to "Cosmos Bank",
            "com.scb.breezemobile.in" to "Standard Chartered Bank",
            "com.hsbc.hsbcindia" to "HSBC India",
            "com.dbs.in.digitalbank" to "DBS Bank India"
        )
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val pkg = sbn.packageName ?: return
        val bankName = OFFICIAL_BANK_PACKAGES[pkg] ?: return

        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim()
        val shortText = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim()
        val body = if (!bigText.isNullOrBlank()) bigText else shortText.orEmpty()

        val effectiveSender = if (title.isNotBlank()) "$bankName $title" else bankName
        if (!KharchaaPaymentHub.isSafeFinancialMessage(effectiveSender, body)) return

        KharchaaPaymentHub.emit(
            mapOf(
                "captureMethod" to "notification_auto",
                "sender" to bankName,
                "title" to title.ifBlank { bankName },
                "body" to body,
                "timestamp" to sbn.postTime
            )
        )
    }
}
