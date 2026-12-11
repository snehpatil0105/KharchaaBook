import 'package:kharchaabook/features/dashboard/domain/finance_models.dart';

/// Production Indian Bank SMS & UPI Notification Parser.
///
/// Understands debit, credit, and refund alerts across all major Indian banks
/// (SBI, HDFC, ICICI, Axis, Kotak, Bank of Baroda, Bank of Maharashtra, Canara,
/// Union Bank, BOI, PNB, IDFC FIRST, Federal, IndusInd, YES Bank, Paytm/Airtel
/// Payments Bank) and UPI apps (GPay, PhonePe, Paytm, BHIM, Amazon Pay, CRED).
class PaymentMessageParser {
  // Rejects personal mobile numbers (10-13 digits) as bank SMS senders
  static final RegExp _personalPhoneRegex = RegExp(r'^\+?\d{10,13}$');

  // Complete RBI-licensed Indian Banks DLT SMS sender headers:
  // Public Sector (12), Private Sector (21), Small Finance (11), Payments (6),
  // Major Co-operative / Gramin RRBs, and Foreign Banks operating in India.
  static final RegExp _officialBankSenderRegex = RegExp(
    r'(?:sbi|sbiinb|sbiupi|sbipsg|sbicrd|sbisms|sbibnk|yonosb|state\s+bank|pnb|pnbsms|pnbupi|pnbbnk|punjab\s+national|bob|bobtx|bobtxn|bobcrd|bobupi|bobbnk|barodab|bank\s+of\s+baroda|canbnk|canara|canupi|cnrbnk|union|ubin|uboi|unionb|union\s+bank|boi|boiind|boiupi|bank\s+of\s+india|indbnk|ibsms|allbnk|indian\s+bank|centbk|cbisms|central\s+bank|iob|iobchn|iobbnk|indian\s+overseas|uco|ucobnk|ucoupi|mahabk|mahabank|mahupi|bank\s+of\s+maharashtra|psb|psbsms|psbbnk|punjab\s*(?:&|and)\s*sind|hdfc|hdfcbk|hdfccb|hdfcup|icici|icicib|icicic|iciciu|axis|axisbk|axiscc|axisup|kotak|kotakb|kotaku|kmbl|indus|indusb|indusind|indusu|yesb|yesbnk|yesupi|yes\s+bank|idfc|idfcfb|idfcfs|idbi|idbibk|idbiup|fedbnk|fedral|federal\s+bank|rblbnk|rblcrd|rbl\s+bank|bandhn|bandhan|bndhnb|sibsms|sibbnk|south\s+indian\s+bank|kvbank|kvbsms|karur\s+vysya|cubank|cubsms|city\s+union|karnbt|kblsms|kblbnk|karnataka\s+bank|tmbank|tmbsms|tamilnad\s+mercantile|jkbank|jksms|jkb|dcbank|dcbsms|csbbnk|csbsms|dlxbank|dlxsms|dhanlaxmi|ntblbk|nainital\s+bank|aubank|ausfb|equitb|equits|equitas|ujjivn|ujjvan|ujjivan|janabk|janasf|suryod|suryoday|esafbk|esafsf|utkrsh|utkarsh|shvlkb|shivalik|unityb|nesfb|capsfb|airbnk|apbl|ippb|ippbms|paytmb|ppbl|jiobnk|jpbl|finopb|finobk|nsdlpb|sarasw|srcbnk|saraswat|cosmos|cosbnk|abhyud|abhyudaya|svcbnk|svcb|tjsbbk|tjsb|nkgsb|jsbpun|kccbnk|kalupur|mucbnk|bharatbk|parsik|gppbnk|maheshb|gramin|sahakari|dccb|mscb|scbank|scbind|stanchart|hsbcin|hsbc|citibk|citibank|dbsbnk|dbsind|dbind|amexin|amex|barcly|barclays|(?:bk|bnk|bank)(?:-[a-z])?$)',
    caseSensitive: false,
  );

  // Named Indian banks in SMS body (strictly named banks; never matches generic "bank" alone in third-party spam)
  static final RegExp _officialBankBodyRegex = RegExp(
    r'\b(?:sbi|sbiinb|sbiupi|state\s+bank(?:\s+of\s+india)?|pnb|punjab\s+national\s*bank|bob|bank\s+of\s+baroda|canara\s*bank|union\s*bank(?:\s+of\s+india)?|boi|boiind|bank\s+of\s+india|indian\s*bank|central\s+bank(?:\s+of\s+india)?|iob|indian\s+overseas\s*bank|uco\s*bank|mahabank|bank\s+of\s+maharashtra|punjab\s*(?:&|and)\s*sind\s*bank|hdfc\s*bank|hdfc|icici\s*bank|icici|axis\s*bank|kotak(?:\s+mahindra)?\s*bank|indusind\s*bank|yes\s*bank|idfc\s+first(?:\s*bank)?|idbi\s*bank|federal\s*bank|rbl\s*bank|bandhan\s*bank|south\s+indian\s*bank|karur\s+vysya(?:\s*bank)?|city\s+union\s*bank|karnataka\s*bank|tamilnad\s+mercantile(?:\s*bank)?|j\s*&\s*k\s*bank|jammu\s*(?:&|and)\s*kashmir\s*bank|dcb\s*bank|csb\s*bank|dhanlaxmi\s*bank|nainital\s*bank|au\s+small\s+finance(?:\s*bank)?|equitas(?:\s+small\s+finance)?\s*bank|ujjivan(?:\s+small\s+finance)?\s*bank|jana\s+small\s+finance(?:\s*bank)?|suryoday(?:\s+small\s+finance)?\s*bank|esaf(?:\s+small\s+finance)?\s*bank|utkarsh(?:\s+small\s+finance)?\s*bank|shivalik(?:\s+small\s+finance)?\s*bank|unity\s+small\s+finance(?:\s*bank)?|north\s+east\s+small\s+finance|capital\s+small\s+finance|airtel\s+payments\s*bank|india\s+post\s+payments(?:\s*bank)?|ippb|paytm\s+payments\s*bank|jio\s+payments\s*bank|fino\s+payments\s*bank|nsdl\s+payments\s*bank|saraswat(?:\s+co-?op(?:erative)?)?\s*bank|cosmos(?:\s+co-?op(?:erative)?)?\s*bank|abhyudaya(?:\s+co-?op(?:erative)?)?\s*bank|svc(?:\s+co-?op(?:erative)?)?\s*bank|tjsb(?:\s+sahakari)?\s*bank|nkgsb(?:\s+co-?op(?:erative)?)?\s*bank|janata\s+sahakari\s*bank|kalupur(?:\s+commercial)?\s*bank|mehsana\s+urban|bharat\s+co-?op(?:erative)?\s*bank|parsik\s*bank|ap\s+mahesh|gramin\s*bank|sahakari\s*bank|co-?op(?:erative)?\s*bank|standard\s+chartered|hsbc(?:\s*bank)?|citibank|dbs\s*bank|deutsche\s*bank|american\s+express|barclays(?:\s*bank)?)\b',
    caseSensitive: false,
  );

  // Official bank account / masked A/C / card marker (required on every real bank SMS)
  static final RegExp _bankContextRegex = RegExp(
    r'(?:\ba/c\b|\bacct\b|\baccount\b|\bac\s*(?:no\.?|xx|x|\*|\d)|\bcard\b|\bx{1,4}\d{3,4}\b|\*\d{3,4}\b)',
    caseSensitive: false,
  );

  // Rejects genuine OTP / credential messages while allowing real bank debit/credit
  // alerts that include generic security footers ("Never share OTP/PIN").
  static final RegExp _actualOtpRegex = RegExp(
    r'(?:\b(?:your|the|use)\s+(?:one[- ]?time\s+password|otp|verification\s+code|login\s+code|auth\s+code|passcode|mpin|upi\s+pin)\b|\b\d{4,8}\s+is\s+(?:your|the)\s+(?:one[- ]?time\s+password|otp|verification\s+code|code)\b|\botp\s*(?:is|:|-)\s*\d{4,8}\b|\bverification\s+code\s*(?:is|:|-)\s*\d{4,8}\b|\bkharchaabook\b)',
    caseSensitive: false,
  );

  static const List<String> _failedKeywords = [
    'failed',
    'declined',
    'unsuccessful',
    'could not be processed',
    'not completed',
    'rejected',
    'expired',
    'insufficient balance',
    'cancelled',
    'canceled',
  ];

  static const List<String> _promoKeywords = [
    'pre-approved loan',
    'apply now',
    'win up to',
    'flat 50% off',
    'offer valid',
    'credit limit increase',
    'loan upto',
    'emi available',
    'instant loan',
    'rummy',
    'fantasy',
    'recharge your number',
    'recharge your jio',
    'recharge your airtel',
    'recharge your vi',
    'recharge your bsnl',
    'recharge now',
    'recharge today',
    'recharge with',
    'recharge before',
    'recharge due',
    'time to recharge',
    'due for recharge',
    'last day to recharge',
    'click here to recharge',
    'tap to recharge',
    'pay now',
    'bill is due',
    'bill due',
    'payment due',
    'expiring soon',
    'expires today',
    'expires tomorrow',
    'to continue enjoying',
    'enjoy unlimited',
    'plan is expiring',
    'plan expires',
    'plan will expire',
    'validity is expiring',
    'pack expires',
    'daily data',
    'data quota',
    'high speed data',
    'high-speed data',
    'get cashback',
    'earn cashback',
    'win cashback',
    'assured cashback',
    'extra cashback',
    'cashback offer',
    'cashback on your next',
    'cashback on recharge',
    'cashback voucher',
    'minimum due',
    'total due',
    'statement is generated',
    'statement generated',
    'update your kyc',
    'complete your kyc',
    'kyc is due',
    'debit card upgrade',
    'credit card upgrade',
  ];

  // Completed refund / cashback phrasing (prevents promo "get cashback" or recharge teasers)
  static final RegExp _completedRefundRegex = RegExp(
    r'(?:\brefunded\b|\breversed\s+to\b|\b(?:refund|cashback)\b.{0,45}\b(?:credited|processed|received|deposited|added|issued)\b|\b(?:credited|processed|received|deposited)\b.{0,45}\b(?:refund|cashback)\b)',
    caseSensitive: false,
  );

  // 1. Explicit currency marker: ₹500, Rs.500.00, Rs 1,250, INR 450.50
  static final RegExp _currencyAmountRegex = RegExp(
    r'(?:₹|rs\.?|inr)\s*([0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );

  // 2. Bank verb + amount without Rs./INR (e.g. SBI "debited by 150.00", "credited by 1200")
  static final RegExp _verbAmountRegex = RegExp(
    r'\b(?:debited|auto-?debited|credited|paid|spent|sent|received|withdrawn|deducted|deposited)\s+(?:by|for|with|of|amount)?\s*(?:₹|rs\.?|inr)?\s*([0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );

  // Strip "Avl Bal Rs. 15,400" / "Balance: Rs 12000" so balance is NEVER parsed as txn amount
  static final RegExp _balanceStripRegex = RegExp(
    r'(?:avl\.?\s*bal(?:ance)?|available\s+bal(?:ance)?|clear\s+bal(?:ance)?|closing\s+bal(?:ance)?|bal(?:ance)?\s*(?:is|:)?)\s*(?:₹|rs\.?|inr)?\s*[0-9,]+(?:\.[0-9]{1,2})?',
    caseSensitive: false,
  );

  static final RegExp _refRegex = RegExp(
    r'(?:utr|upi\s*ref(?:\s*no\.?|erence(?:\s*no\.?)?|\s*id)?|ref(?:\s*no\.?|no|\s*id)?|txn\s*id|rrn|upi\s*[:/])[:\s.#/-]*([0-9]{8,22}|[A-Za-z0-9]{10,22})',
    caseSensitive: false,
  );

  static final RegExp _debitRegex = RegExp(
    r'\b(?:debited|auto-?debited|debit\s+(?:of|for|rs\.?|inr|₹|by|txn|transaction|alert)|dr\s+from|upi/dr|imps/dr|neft/dr|sent\s+(?:rs\.?|inr|₹)|amt\s+sent|amount\s+sent|paid\s+(?:rs\.?|inr|₹)|spent\s+(?:rs\.?|inr|₹|on)|withdrawn|deducted|ecs\s+debit|nach\s+debit|trf\s+to|transferred\s+to)\b',
    caseSensitive: false,
  );

  static final RegExp _creditRegex = RegExp(
    r'\b(?:credited|credit\s+(?:of|for|rs\.?|inr|₹|by|txn|transaction|alert)|cr\s+to|upi/cr|imps/cr|neft/cr|received\s+(?:rs\.?|inr|₹)|amt\s+received|amount\s+received|deposited|trf\s+from|transferred\s+from)\b',
    caseSensitive: false,
  );

  static final RegExp _iciciDebitWithReceiverCreditedRegex = RegExp(
    r'\bdebited\b.*\bcredited\b',
    caseSensitive: false,
  );

  static FinanceTransaction? parse({
    required String captureMethod, // sms_auto | notification_auto
    required String sender,
    required String title,
    required String body,
    required DateTime timestamp,
  }) {
    final combined = '$title $body'.trim();
    if (combined.length < 10) return null;
    final lower = combined.toLowerCase();

    // 1. Privacy Shield, Official Bank Verification & Noise Filter
    if (_actualOtpRegex.hasMatch(combined)) return null;
    if (_failedKeywords.any(lower.contains)) return null;
    if (_promoKeywords.any(lower.contains)) return null;

    // STRICTLY accept ONLY official bank messages with account/A/C context
    final cleanSender = sender.trim();
    if (_personalPhoneRegex.hasMatch(cleanSender)) return null;
    final isOfficialBank =
        _officialBankSenderRegex.hasMatch(cleanSender) ||
        _officialBankBodyRegex.hasMatch(body);
    if (!isOfficialBank) return null;
    if (!_bankContextRegex.hasMatch(combined)) return null;

    // 2. Remove trailing account balance so we extract the actual transaction amount
    final bodyNoBal = body.replaceAll(_balanceStripRegex, ' ');
    final cleanCombined = '$title $bodyNoBal'.trim();

    final amountMatch =
        _currencyAmountRegex.firstMatch(cleanCombined) ??
        _verbAmountRegex.firstMatch(cleanCombined);
    if (amountMatch == null) return null;

    final amount = double.tryParse(amountMatch.group(1)!.replaceAll(',', ''));
    if (amount == null || amount <= 0 || amount > 10000000) return null;

    // 3. Accurate Debit vs Credit vs Refund classification
    final String type;
    if (_completedRefundRegex.hasMatch(bodyNoBal) ||
        _completedRefundRegex.hasMatch(title)) {
      type = 'refund';
    } else if (_iciciDebitWithReceiverCreditedRegex.hasMatch(bodyNoBal)) {
      // e.g. "ICICI Bank Acct XX901 debited for Rs 500; RAHUL credited." -> DEBIT
      type = 'expense';
    } else {
      final hasDebit = _debitRegex.hasMatch(bodyNoBal) ||
          _debitRegex.hasMatch(title);
      final hasCredit = _creditRegex.hasMatch(bodyNoBal) ||
          _creditRegex.hasMatch(title);

      if (hasDebit && !hasCredit) {
        type = 'expense';
      } else if (hasCredit && !hasDebit) {
        type = 'income';
      } else if (hasDebit && hasCredit) {
        // Decide by which verb appears first in the body
        final dIdx = _debitRegex.firstMatch(bodyNoBal)?.start ?? 9999;
        final cIdx = _creditRegex.firstMatch(bodyNoBal)?.start ?? 9999;
        type = dIdx <= cIdx ? 'expense' : 'income';
      } else {
        return null;
      }
    }

    // 4. Identify payment source (Indian Bank or UPI App)
    final paymentSource = _detectPaymentSource(sender, lower);

    // 5. Extract counterparty (Merchant or Family Member Name)
    final merchant = _extractCounterparty(
      title: title,
      body: bodyNoBal,
      type: type,
      fallbackBank: paymentSource,
    );

    // 6. Extract UTR / UPI Reference ID (or generate deterministic SMS fingerprint
    // so multiple back-to-back bank SMS are ALL saved without dropping the 2nd message)
    final extractedRef = _refRegex.firstMatch(combined)?.group(1)?.trim();
    final refId = (extractedRef != null && extractedRef.isNotEmpty)
        ? extractedRef
        : 'SMS-${timestamp.millisecondsSinceEpoch}-${body.trim().hashCode.abs().toRadixString(36)}';

    // 7. Auto-categorize
    final category = _categorize(
      merchant: merchant,
      fullText: lower,
      type: type,
    );

    const explicitApps = {
      'google pay',
      'phonepe',
      'paytm',
      'bhim upi',
      'amazon pay',
      'cred',
    };
    final categoryLocked =
        category != 'Others' && category != 'Transfer Received';
    final modeLocked =
        captureMethod == 'notification_auto' ||
        explicitApps.contains(paymentSource.toLowerCase());

    return FinanceTransaction(
      id: '',
      amount: amount,
      type: type,
      category: category,
      merchant: merchant,
      paymentSource: paymentSource,
      captureMethod: captureMethod,
      occurredAt: timestamp,
      referenceId: refId,
      note:
          'Auto ${type == 'expense' ? 'Debit' : (type == 'refund' ? 'Refund' : 'Credit')} • $paymentSource',
      categoryLocked: categoryLocked,
      modeLocked: modeLocked,
    );
  }

  /// Complete Indian Bank detection table (all PSBs, Private, Small Finance,
  /// Payments, Co-operative / Gramin RRBs, and Foreign Banks in India).
  static String _detectPaymentSource(String sender, String lower) {
    final s = '${sender.toLowerCase()} $lower';
    // Explicit UPI App tags inside bank SMS (when mentioned)
    if (s.contains('google pay') || s.contains('gpay')) return 'Google Pay';
    if (s.contains('phonepe')) return 'PhonePe';
    if (s.contains('paytm payments') || s.contains('paytmb') || s.contains('ppbl')) {
      return 'Paytm Payments Bank';
    }
    if (s.contains('paytm')) return 'Paytm';
    if (s.contains('bhim')) return 'BHIM UPI';
    if (s.contains('amazon pay')) return 'Amazon Pay';
    if (RegExp(r'\bcred\b|cred\.club|dreamplug').hasMatch(s)) return 'CRED';

    // Public Sector Banks (12)
    if (RegExp(r'\bsbi\b|sbiinb|sbiupi|sbipsg|sbicrd|sbisms|sbibnk|yonosb|state bank').hasMatch(s)) {
      return 'SBI';
    }
    if (RegExp(r'\bpnb\b|pnbsms|pnbupi|pnbbnk|punjab national').hasMatch(s)) {
      return 'PNB';
    }
    if (RegExp(r'\bbob\b|bobtx|bobcrd|bobupi|bobbnk|baroda').hasMatch(s)) {
      return 'Bank of Baroda';
    }
    if (s.contains('canbnk') || s.contains('canara') || s.contains('cnrbnk')) {
      return 'Canara Bank';
    }
    if (s.contains('union') || s.contains('ubin') || s.contains('uboi')) {
      return 'Union Bank';
    }
    if (RegExp(r'\bboi\b|boiind|boiupi|bank of india').hasMatch(s)) {
      return 'Bank of India';
    }
    if (s.contains('indbnk') || s.contains('indian bank') || s.contains('ibsms') || s.contains('allbnk')) {
      return 'Indian Bank';
    }
    if (s.contains('centbk') || s.contains('cbisms') || s.contains('central bank')) {
      return 'Central Bank of India';
    }
    if (RegExp(r'\biob\b|iobchn|iobbnk|indian overseas').hasMatch(s)) {
      return 'Indian Overseas Bank';
    }
    if (RegExp(r'\buco\b|ucobnk|ucoupi').hasMatch(s)) return 'UCO Bank';
    if (s.contains('mahabk') || s.contains('mahabank') || s.contains('mahupi') || s.contains('bank of maharashtra') || RegExp(r'\bbom\b').hasMatch(s)) {
      return 'Bank of Maharashtra';
    }
    if (s.contains('psbsms') || s.contains('psbbnk') || s.contains('punjab & sind') || s.contains('punjab and sind')) {
      return 'Punjab & Sind Bank';
    }

    // Private Sector Banks (21)
    if (s.contains('hdfc')) return 'HDFC Bank';
    if (s.contains('icici')) return 'ICICI Bank';
    if (s.contains('axis')) return 'Axis Bank';
    if (s.contains('kotak') || s.contains('kmbl')) return 'Kotak Bank';
    if (s.contains('indusind') || s.contains('indusb')) return 'IndusInd Bank';
    if (s.contains('yesb') || s.contains('yes bank') || s.contains('yesupi')) {
      return 'YES Bank';
    }
    if (s.contains('idfc')) return 'IDFC FIRST';
    if (s.contains('idbi')) return 'IDBI Bank';
    if (s.contains('fedbnk') || s.contains('fedral') || s.contains('federal')) {
      return 'Federal Bank';
    }
    if (s.contains('rblbnk') || s.contains('rblcrd') || s.contains('rbl bank')) {
      return 'RBL Bank';
    }
    if (s.contains('bandhn') || s.contains('bandhan') || s.contains('bndhnb')) {
      return 'Bandhan Bank';
    }
    if (s.contains('sibsms') || s.contains('sibbnk') || s.contains('south indian bank')) {
      return 'South Indian Bank';
    }
    if (s.contains('kvbank') || s.contains('kvbsms') || s.contains('karur vysya')) {
      return 'Karur Vysya Bank';
    }
    if (s.contains('cubank') || s.contains('cubsms') || s.contains('city union')) {
      return 'City Union Bank';
    }
    if (s.contains('karnbt') || s.contains('kblsms') || s.contains('kblbnk') || s.contains('karnataka bank')) {
      return 'Karnataka Bank';
    }
    if (s.contains('tmbank') || s.contains('tmbsms') || s.contains('tamilnad mercantile')) {
      return 'Tamilnad Mercantile Bank';
    }
    if (s.contains('jkbank') || s.contains('jksms') || s.contains('j&k bank') || s.contains('jammu')) {
      return 'J&K Bank';
    }
    if (s.contains('dcbank') || s.contains('dcbsms') || s.contains('dcb bank')) {
      return 'DCB Bank';
    }
    if (s.contains('csbbnk') || s.contains('csbsms') || s.contains('csb bank')) {
      return 'CSB Bank';
    }
    if (s.contains('dlxbank') || s.contains('dlxsms') || s.contains('dhanlaxmi')) {
      return 'Dhanlaxmi Bank';
    }
    if (s.contains('ntblbk') || s.contains('nainital bank')) {
      return 'Nainital Bank';
    }

    // Small Finance Banks (11)
    if (s.contains('aubank') || s.contains('ausfb') || s.contains('au small')) {
      return 'AU Small Finance Bank';
    }
    if (s.contains('equitb') || s.contains('equits') || s.contains('equitas')) {
      return 'Equitas Small Finance Bank';
    }
    if (s.contains('ujjivn') || s.contains('ujjvan') || s.contains('ujjivan')) {
      return 'Ujjivan Small Finance Bank';
    }
    if (s.contains('janabk') || s.contains('janasf') || s.contains('jana small')) {
      return 'Jana Small Finance Bank';
    }
    if (s.contains('suryod') || s.contains('suryoday')) {
      return 'Suryoday Small Finance Bank';
    }
    if (s.contains('esafbk') || s.contains('esafsf') || s.contains('esaf')) {
      return 'ESAF Small Finance Bank';
    }
    if (s.contains('utkrsh') || s.contains('utkarsh')) {
      return 'Utkarsh Small Finance Bank';
    }
    if (s.contains('shvlkb') || s.contains('shivalik')) {
      return 'Shivalik Small Finance Bank';
    }
    if (s.contains('unityb') || s.contains('unity small')) {
      return 'Unity Small Finance Bank';
    }
    if (s.contains('nesfb') || s.contains('north east small')) {
      return 'North East Small Finance Bank';
    }
    if (s.contains('capsfb') || s.contains('capital small')) {
      return 'Capital Small Finance Bank';
    }

    // Payments Banks (6)
    if (s.contains('airbnk') || s.contains('apbl') || s.contains('airtel payments')) {
      return 'Airtel Payments Bank';
    }
    if (s.contains('ippb') || s.contains('india post payments')) {
      return 'India Post Payments Bank';
    }
    if (s.contains('jiobnk') || s.contains('jpbl') || s.contains('jio payments')) {
      return 'Jio Payments Bank';
    }
    if (s.contains('finopb') || s.contains('finobk') || s.contains('fino payments')) {
      return 'Fino Payments Bank';
    }
    if (s.contains('nsdlpb') || s.contains('nsdl payments')) {
      return 'NSDL Payments Bank';
    }

    // Co-operative & Gramin / Regional Rural Banks
    if (s.contains('sarasw') || s.contains('srcbnk')) return 'Saraswat Bank';
    if (s.contains('cosmos') || s.contains('cosbnk')) return 'Cosmos Bank';
    if (s.contains('abhyud')) return 'Abhyudaya Bank';
    if (s.contains('svcbnk') || s.contains('svcb') || s.contains('svc bank')) {
      return 'SVC Bank';
    }
    if (s.contains('tjsb')) return 'TJSB Sahakari Bank';
    if (s.contains('nkgsb')) return 'NKGSB Bank';
    if (s.contains('jsbpun') || s.contains('janata sahakari')) {
      return 'Janata Sahakari Bank';
    }
    if (s.contains('kccbnk') || s.contains('kalupur')) return 'Kalupur Bank';
    if (s.contains('mucbnk') || s.contains('mehsana')) {
      return 'Mehsana Urban Bank';
    }
    if (s.contains('bharatbk') || s.contains('bharat co-op') || s.contains('bharat cooperative')) {
      return 'Bharat Co-op Bank';
    }
    if (s.contains('parsik') || s.contains('gppbnk')) return 'GP Parsik Bank';
    if (s.contains('maheshb') || s.contains('ap mahesh')) {
      return 'AP Mahesh Bank';
    }
    if (s.contains('gramin')) return 'Gramin Bank';
    if (s.contains('sahakari') || s.contains('co-op') || s.contains('cooperative') || s.contains('dccb') || s.contains('mscb')) {
      return 'Co-operative Bank';
    }

    // Foreign Banks Operating in India
    if (s.contains('scbank') || s.contains('scbind') || s.contains('stanchart') || s.contains('standard chartered')) {
      return 'Standard Chartered';
    }
    if (s.contains('hsbc')) return 'HSBC Bank';
    if (s.contains('citibk') || s.contains('citibank')) return 'Citibank';
    if (s.contains('dbsbnk') || s.contains('dbsind') || s.contains('dbs bank')) {
      return 'DBS Bank';
    }
    if (s.contains('dbind') || s.contains('deutsche')) return 'Deutsche Bank';
    if (s.contains('amex') || s.contains('american express')) return 'Amex';
    if (s.contains('barcly') || s.contains('barclays')) return 'Barclays';

    if (s.contains('upi')) return 'UPI';
    return sender.isNotEmpty ? sender : 'Bank';
  }

  static String _extractCounterparty({
    required String title,
    required String body,
    required String type,
    required String fallbackBank,
  }) {
    // 1. ICICI pattern: "; SNEHA PATIL credited"
    final icici = RegExp(
      r';\s*([A-Za-z][A-Za-z0-9\s&._\-]{1,32}?)\s+credited',
      caseSensitive: false,
    ).firstMatch(body);
    if (icici != null) return _cleanName(icici.group(1)!);

    // 2. UPI slash info pattern: "UPI/DR/123456789/RAHUL PATIL" or "UPI/P2P/1234/MOM"
    final upiSlash = RegExp(
      r'upi/(?:dr|cr|p2p|p2m)/[0-9]+/([A-Za-z][A-Za-z0-9\s._\-]{1,30}?)(?:/|\s+ref|\s+on|[.,;]|$)',
      caseSensitive: false,
    ).firstMatch(body);
    if (upiSlash != null) return _cleanName(upiSlash.group(1)!);

    // 3. Explicit preposition patterns: "trf to PRIYA SHARMA", "paid to SWIGGY", "from PAPA"
    // Iterate all matches so "Credited to your Ac XX1234 ... from RIYA" skips "to your Ac" and finds "RIYA".
    final prepRegex = RegExp(
      r'\b(?:trf\s+to|trf\s+from|transfer(?:red)?\s+(?:to|from)|paid\s+to|sent\s+to|to\s+vpa|credited\s+by\s+(?:vpa\s+)?|received\s+from|from\s+vpa|to|at|from)\s+([A-Za-z][A-Za-z0-9\s&._\-]{1,34}?)(?=\s+(?:on\b|via\b|using\b|ref\b|refno\b|utr\b|upi\b|from\b|a/c\b|ac\b|acct\b|for\b|is\b|has\b|successfully\b|with\b|txn\b|credited\b|debited\b|if\s+not\b|call\b|bal\b|avl\b|date\b)|[.,!;@]|$)',
      caseSensitive: false,
    );
    const rejectedPrefixes = [
      'rs',
      'inr',
      'your',
      'a/c',
      'ac ',
      'acct',
      'upi',
      'ref',
      'date',
      'call',
      'other',
      'if ',
    ];
    for (final prep in prepRegex.allMatches(body)) {
      final candidate = prep.group(1)!.trim();
      final lower = candidate.toLowerCase();
      if (candidate.length >= 2 &&
          lower != 'ac' &&
          lower != 'upi' &&
          lower != 'bank' &&
          lower != 'account' &&
          !rejectedPrefixes.any(lower.startsWith) &&
          !lower.contains('bank a/c') &&
          !lower.contains('account') &&
          !RegExp(r'^x{1,4}\d{3,4}$', caseSensitive: false).hasMatch(lower)) {
        return _cleanName(candidate);
      }
    }

    // 4. VPA handle: "rahulpatil@okicici" -> "Rahulpatil"
    final vpa = RegExp(
      r'([A-Za-z][A-Za-z0-9._-]{2,26})@[A-Za-z]+',
    ).firstMatch(body);
    if (vpa != null) {
      final handle = vpa.group(1)!.replaceAll(RegExp(r'[._-]+'), ' ').trim();
      if (handle.length >= 2) return _cleanName(handle);
    }

    // 5. Fallback clear label
    return type == 'income'
        ? '$fallbackBank Credit'
        : (type == 'refund' ? '$fallbackBank Refund' : '$fallbackBank UPI Debit');
  }

  static String _categorize({
    required String merchant,
    required String fullText,
    required String type,
  }) {
    if (type == 'refund') return 'Refund & Cashback';
    if (type == 'income') {
      if (fullText.contains('salary') || fullText.contains('stipend')) {
        return 'Salary & Income';
      }
      if (fullText.contains('pocket') ||
          fullText.contains('allowance') ||
          fullText.contains('dad') ||
          fullText.contains('mom') ||
          fullText.contains('papa')) {
        return 'Pocket Money';
      }
      return 'Transfer Received';
    }

    final text = '${merchant.toLowerCase()} $fullText';
    const rules = <String, List<String>>{
      'Food & Dining': [
        'swiggy', 'zomato', 'domino', 'pizza', 'kfc', 'mcdonald', 'burger',
        'starbucks', 'cafe', 'chai', 'tea', 'coffee', 'canteen', 'bakery',
        'bakers', 'restaurant', 'biryani', 'dhaba', 'food', 'haldiram',
        'subway', 'eats', 'snacks', 'hotel', 'tiffin', 'mess', 'sweets',
        'sweet mart', 'mithai', 'juice', 'ice cream', 'kitchen', 'bistro',
        'diner', 'paratha', 'vada pav', 'pav bhaji', 'chinese', 'fast food',
      ],
      'Groceries': [
        'blinkit', 'zepto', 'instamart', 'bigbasket', 'dmart', 'd-mart',
        'reliance fresh', 'jiomart', 'kirana', 'supermarket', 'super market',
        'grocery', 'groceries', 'milk', 'dairy', 'fresh', 'vegetables',
        'veggies', 'fruits', 'provision', 'bazaar', 'bazar', 'general store',
        'hypermarket', 'mart',
      ],
      'Transport': [
        'uber', 'ola', 'rapido', 'metro', 'dmrc', 'irctc', 'redbus', 'auto',
        'rickshaw', 'petrol', 'diesel', 'fuel', 'hpcl', 'bpcl', 'indian oil',
        'iocl', 'fastag', 'cab', 'bus', 'train', 'indigo', 'makemytrip',
        'parking', 'travels', 'toll',
      ],
      'Shopping': [
        'amazon', 'flipkart', 'myntra', 'ajio', 'nykaa', 'meesho', 'croma',
        'reliance digital', 'decathlon', 'zudio', 'westside', 'mall',
        'garments', 'fashion', 'footwear', 'boutique', 'clothes', 'apparel',
        'electronics', 'collection', 'emporium', 'shoppers stop', 'lifestyle',
        'trends', 'store',
      ],
      'Bills & Recharge': [
        'jio', 'airtel', 'vodafone', 'vi ', 'bsnl', 'recharge', 'broadband',
        'wifi', 'electricity', 'tata power', 'bescom', 'msedcl', 'gas',
        'postpaid', 'dth', 'tata play', 'bill', 'rent',
      ],
      'Entertainment': [
        'bookmyshow', 'pvr', 'inox', 'netflix', 'spotify', 'youtube', 'prime',
        'hotstar', 'disney', 'sony liv', 'movie', 'cinema', 'steam', 'gaming',
      ],
      'Health': [
        'apollo', 'pharmeasy', '1mg', 'netmeds', 'pharmacy', 'medical',
        'medicine', 'chemist', 'hospital', 'clinic', 'doctor', 'diagnostic',
        'pathology', 'lab', 'health', 'medplus', 'gym', 'cult',
      ],
      'Education': [
        'school', 'college', 'university', 'tuition', 'coaching', 'classes',
        'academy', 'book', 'books', 'book depot', 'stationery', 'xerox',
        'udemy', 'coursera', 'unacademy', 'byju', 'physicswallah', 'exam',
        'fee', 'fees', 'library',
      ],
    };

    for (final entry in rules.entries) {
      for (final kw in entry.value) {
        if (text.contains(kw)) return entry.key;
      }
    }
    return 'Others';
  }

  static String _cleanName(String input) {
    return input
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w.length == 1
            ? w.toUpperCase()
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }
}
