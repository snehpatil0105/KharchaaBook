package com.kharchaabook.kharchaabook

import android.os.Handler
import android.os.Looper
import java.util.concurrent.CopyOnWriteArrayList

/**
 * Shared native Privacy Shield & event hub for official Indian bank messages.
 *
 * Strict Filtering Rules:
 * 1. ONLY official bank messages (SMS sender IDs & official bank apps) are accepted;
 *    personal phone numbers, telecoms (Jio/Airtel/Vi), merchant promos, and third-party
 *    ad notifications are strictly ignored.
 * 2. Focuses strictly on completed bank CREDIT and DEBIT messages with an amount
 *    and account/UPI/card context.
 * 3. Strictly drops OTP / PIN / CVV / password delivery & failed/promo/recharge alerts.
 */
object KharchaaPaymentHub {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val listeners = CopyOnWriteArrayList<(Map<String, Any?>) -> Unit>()

    // Reject personal mobile numbers (10-13 digits) as bank SMS senders
    private val PERSONAL_PHONE_REGEX = Regex("""^\+?\d{10,13}$""")

    // Complete RBI-licensed Indian Banks DLT SMS sender headers:
    // Public Sector (12), Private Sector (21), Small Finance (11), Payments (6),
    // Major Co-operative / Gramin RRBs, and Foreign Banks in India.
    private val OFFICIAL_BANK_SENDER_REGEX = Regex(
        """(?:sbi|sbiinb|sbiupi|sbipsg|sbicrd|sbisms|sbibnk|yonosb|state\s+bank|pnb|pnbsms|pnbupi|pnbbnk|punjab\s+national|bob|bobtx|bobtxn|bobcrd|bobupi|bobbnk|barodab|bank\s+of\s+baroda|canbnk|canara|canupi|cnrbnk|union|ubin|uboi|unionb|union\s+bank|boi|boiind|boiupi|bank\s+of\s+india|indbnk|ibsms|allbnk|indian\s+bank|centbk|cbisms|central\s+bank|iob|iobchn|iobbnk|indian\s+overseas|uco|ucobnk|ucoupi|mahabk|mahabank|mahupi|bank\s+of\s+maharashtra|psb|psbsms|psbbnk|punjab\s*(?:&|and)\s*sind|hdfc|hdfcbk|hdfccb|hdfcup|icici|icicib|icicic|iciciu|axis|axisbk|axiscc|axisup|kotak|kotakb|kotaku|kmbl|indus|indusb|indusind|indusu|yesb|yesbnk|yesupi|yes\s+bank|idfc|idfcfb|idfcfs|idbi|idbibk|idbiup|fedbnk|fedral|federal\s+bank|rblbnk|rblcrd|rbl\s+bank|bandhn|bandhan|bndhnb|sibsms|sibbnk|south\s+indian\s+bank|kvbank|kvbsms|karur\s+vysya|cubank|cubsms|city\s+union|karnbt|kblsms|kblbnk|karnataka\s+bank|tmbank|tmbsms|tamilnad\s+mercantile|jkbank|jksms|jkb|dcbank|dcbsms|csbbnk|csbsms|dlxbank|dlxsms|dhanlaxmi|ntblbk|nainital\s+bank|aubank|ausfb|equitb|equits|equitas|ujjivn|ujjvan|ujjivan|janabk|janasf|suryod|suryoday|esafbk|esafsf|utkrsh|utkarsh|shvlkb|shivalik|unityb|nesfb|capsfb|airbnk|apbl|ippb|ippbms|paytmb|ppbl|jiobnk|jpbl|finopb|finobk|nsdlpb|sarasw|srcbnk|saraswat|cosmos|cosbnk|abhyud|abhyudaya|svcbnk|svcb|tjsbbk|tjsb|nkgsb|jsbpun|kccbnk|kalupur|mucbnk|bharatbk|parsik|gppbnk|maheshb|gramin|sahakari|dccb|mscb|scbank|scbind|stanchart|hsbcin|hsbc|citibk|citibank|dbsbnk|dbsind|dbind|amexin|amex|barcly|barclays|(?:bk|bnk|bank)(?:-[a-z])?$)""",
        RegexOption.IGNORE_CASE
    )

    // Named Indian banks in SMS body (strictly named banks; never matches generic "bank" alone in third-party spam)
    private val OFFICIAL_BANK_BODY_REGEX = Regex(
        """\b(?:sbi|sbiinb|sbiupi|state\s+bank(?:\s+of\s+india)?|pnb|punjab\s+national\s*bank|bob|bank\s+of\s+baroda|canara\s*bank|union\s*bank(?:\s+of\s+india)?|boi|boiind|bank\s+of\s+india|indian\s*bank|central\s+bank(?:\s+of\s+india)?|iob|indian\s+overseas\s*bank|uco\s*bank|mahabank|bank\s+of\s+maharashtra|punjab\s*(?:&|and)\s*sind\s*bank|hdfc\s*bank|hdfc|icici\s*bank|icici|axis\s*bank|kotak(?:\s+mahindra)?\s*bank|indusind\s*bank|yes\s*bank|idfc\s+first(?:\s*bank)?|idbi\s*bank|federal\s*bank|rbl\s*bank|bandhan\s*bank|south\s+indian\s*bank|karur\s+vysya(?:\s*bank)?|city\s+union\s*bank|karnataka\s*bank|tamilnad\s+mercantile(?:\s*bank)?|j\s*&\s*k\s*bank|jammu\s*(?:&|and)\s*kashmir\s*bank|dcb\s*bank|csb\s*bank|dhanlaxmi\s*bank|nainital\s*bank|au\s+small\s+finance(?:\s*bank)?|equitas(?:\s+small\s+finance)?\s*bank|ujjivan(?:\s+small\s+finance)?\s*bank|jana\s+small\s+finance(?:\s*bank)?|suryoday(?:\s+small\s+finance)?\s*bank|esaf(?:\s+small\s+finance)?\s*bank|utkarsh(?:\s+small\s+finance)?\s*bank|shivalik(?:\s+small\s+finance)?\s*bank|unity\s+small\s+finance(?:\s*bank)?|north\s+east\s+small\s+finance|capital\s+small\s+finance|airtel\s+payments\s*bank|india\s+post\s+payments(?:\s*bank)?|ippb|paytm\s+payments\s*bank|jio\s+payments\s*bank|fino\s+payments\s*bank|nsdl\s+payments\s*bank|saraswat(?:\s+co-?op(?:erative)?)?\s*bank|cosmos(?:\s+co-?op(?:erative)?)?\s*bank|abhyudaya(?:\s+co-?op(?:erative)?)?\s*bank|svc(?:\s+co-?op(?:erative)?)?\s*bank|tjsb(?:\s+sahakari)?\s*bank|nkgsb(?:\s+co-?op(?:erative)?)?\s*bank|janata\s+sahakari\s*bank|kalupur(?:\s+commercial)?\s*bank|mehsana\s+urban|bharat\s+co-?op(?:erative)?\s*bank|parsik\s*bank|ap\s+mahesh|gramin\s*bank|sahakari\s*bank|co-?op(?:erative)?\s*bank|standard\s+chartered|hsbc(?:\s*bank)?|citibank|dbs\s*bank|deutsche\s*bank|american\s+express|barclays(?:\s*bank)?)\b""",
        RegexOption.IGNORE_CASE
    )

    // Strict bank credit / debit accounting keywords across all Indian banks
    // (excludes bare "Debit Card" / "Credit Card" promotional offers)
    private val CREDIT_DEBIT_REGEX = Regex(
        """\b(debited|auto-?debited|credited|debit\s+(?:of|for|rs\.?|inr|₹|by|txn|transaction|alert)|credit\s+(?:of|for|rs\.?|inr|₹|by|txn|transaction|alert)|dr\s+from|cr\s+to|upi/dr|upi/cr|imps/dr|imps/cr|neft/dr|neft/cr|trf\s+to|trf\s+from|transferred\s+(?:to|from)|withdrawn|deducted|deposited|sent\s+(?:rs\.?|inr|₹)|received\s+(?:rs\.?|inr|₹)|paid\s+(?:rs\.?|inr|₹)|spent\s+(?:rs\.?|inr|₹|on)|amt\s+sent|amt\s+received|amount\s+(?:sent|received)|ecs\s+debit|nach\s+debit|refunded|reversed\s+to)\b""",
        RegexOption.IGNORE_CASE
    )

    // Official bank account / masked A/C / card marker (e.g. "Ac XX1234", "A/C X9876", "Acct XX901")
    private val BANK_ACCOUNT_CONTEXT_REGEX = Regex(
        """(?:\ba/c\b|\bacct\b|\baccount\b|\bac\s*(?:no\.?|xx|x|\*|\d)|\bcard\b|\bx{1,4}\d{3,4}\b|\*\d{3,4}\b)""",
        RegexOption.IGNORE_CASE
    )

    // Matches explicit currency amounts OR "debited/credited by 150.00" (SBI/BOI/PSB formats)
    private val AMOUNT_REGEX = Regex(
        """(?:(?:₹|rs\.?|inr)\s*\d[\d,]*(?:\.\d{1,2})?|\b(?:debited|auto-?debited|credited|withdrawn|deducted|deposited|paid|spent)\s+(?:by|for|with|of)?\s*(?:₹|rs\.?|inr)?\s*\d[\d,]*(?:\.\d{1,2})?)""",
        RegexOption.IGNORE_CASE
    )

    // Matches actual OTP / PIN / verification-code delivery messages
    private val ACTUAL_OTP_MESSAGE_REGEX = Regex(
        """(?:\b(?:your|the|use)\s+(?:one[- ]?time\s+password|otp|verification\s+code|login\s+code|auth\s+code|passcode|mpin|upi\s+pin)\b|\b\d{4,8}\s+is\s+(?:your|the)\s+(?:one[- ]?time\s+password|otp|verification\s+code|code)\b|\botp\s*(?:is|:|-)\s*\d{4,8}\b|\bverification\s+code\s*(?:is|:|-)\s*\d{4,8}\b|\bkharchaabook\b)""",
        RegexOption.IGNORE_CASE
    )

    // Telecom recharge reminders, failed attempts, card statements/KYC, loan promos, & cashback teasers
    private val NON_PAYMENT_NOISE_REGEX = Regex(
        """(?:\brecharge\s+(?:your|now|today|with|before|soon|on|due|to\s+continue|your\s+number|your\s+jio|your\s+airtel|your\s+vi|your\s+bsnl)\b|\b(?:time\s+to\s+recharge|due\s+for\s+recharge|last\s+day\s+to\s+recharge|pay\s+now|bill\s+is\s+due|bill\s+due|payment\s+due|minimum\s+due|total\s+due|statement\s+is\s+generated|statement\s+generated|update\s+your\s+kyc|complete\s+your\s+kyc|debit\s+card\s+upgrade|credit\s+card\s+upgrade|expiring\s+soon|expires\s+today|expires\s+tomorrow|credit\s+limit|credit\s+score|pre[- ]?approved\s+loan|apply\s+now|loan\s+upto|instant\s+loan|emi\s+available|failed|declined|unsuccessful|rejected|insufficient\s+balance)\b|\b(?:plan|pack|validity)\s+(?:is\s+expiring|expires|will\s+expire|has\s+expired)\b|\b(?:daily\s+data|data\s+quota|high[- ]?speed\s+data|enjoy\s+unlimited)\b|\b(?:get|earn|win|avail|assured|extra)\s+(?:upto|up\s+to|flat)?\s*(?:₹|rs\.?|inr)?\s*\d*[\s%]*cashback\b)""",
        RegexOption.IGNORE_CASE
    )

    fun isOfficialBankSender(sender: String, body: String): Boolean {
        val cleanSender = sender.trim()
        // Never treat a personal 10-digit mobile number as an official bank SMS
        if (PERSONAL_PHONE_REGEX.matches(cleanSender)) return false
        return OFFICIAL_BANK_SENDER_REGEX.containsMatchIn(cleanSender) ||
            OFFICIAL_BANK_BODY_REGEX.containsMatchIn(body)
    }

    fun isSafeFinancialMessage(title: String, body: String): Boolean {
        val combined = "$title $body".trim()
        if (combined.length < 12) return false

        // 1. Privacy Shield: Drop genuine OTP / verification code / KharchaaBook auth SMS
        if (ACTUAL_OTP_MESSAGE_REGEX.containsMatchIn(combined)) return false

        // 2. Drop recharge reminders, promos, credit-limit offers, and failed attempts
        if (NON_PAYMENT_NOISE_REGEX.containsMatchIn(combined)) return false

        // 3. STRICTLY official bank messages ONLY
        if (!isOfficialBankSender(title, body)) return false

        // 4. Must contain explicit bank debit/credit keyword + account/UPI context + amount
        return CREDIT_DEBIT_REGEX.containsMatchIn(combined) &&
            BANK_ACCOUNT_CONTEXT_REGEX.containsMatchIn(combined) &&
            AMOUNT_REGEX.containsMatchIn(combined)
    }

    fun addListener(listener: (Map<String, Any?>) -> Unit) {
        listeners.addIfAbsent(listener)
    }

    fun removeListener(listener: (Map<String, Any?>) -> Unit) {
        listeners.remove(listener)
    }

    fun emit(payload: Map<String, Any?>) {
        mainHandler.post {
            for (listener in listeners) {
                listener(payload)
            }
        }
    }
}
