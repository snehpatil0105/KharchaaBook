import 'package:flutter_test/flutter_test.dart';
import 'package:kharchaabook/features/dashboard/data/payment_message_parser.dart';

void main() {
  group('PaymentMessageParser (Indian Bank Debit, Credit & UPI Alerts)', () {
    final now = DateTime(2026, 12, 8, 13, 20);

    test('parses HDFC Bank UPI debit SMS with family transfer accurately', () {
      final tx = PaymentMessageParser.parse(
        captureMethod: 'sms_auto',
        sender: 'VM-HDFCBK',
        title: 'VM-HDFCBK',
        body:
            'Sent Rs.450.00 From HDFC Bank A/C *1234 To SWIGGY On 08/12/26 Ref 434298712345. Never share OTP/PIN.',
        timestamp: now,
      );
      expect(tx, isNotNull);
      expect(tx!.amount, 450.0);
      expect(tx.type, 'expense');
      expect(tx.category, 'Food & Dining');
      expect(tx.paymentSource, 'HDFC Bank');
      expect(tx.referenceId, '434298712345');
    });

    test('parses SBI UPI debit SMS WITHOUT Rs/INR and WITH security footer', () {
      final tx = PaymentMessageParser.parse(
        captureMethod: 'sms_auto',
        sender: 'JX-SBIUPI',
        title: 'JX-SBIUPI',
        body:
            'Dear UPI user A/C X5678 debited by 500.0 on date 08Dec26 trf to RAHUL PATIL Refno 654321987654. Never share OTP/PIN with anyone. -SBI',
        timestamp: now,
      );
      expect(tx, isNotNull);
      expect(tx!.amount, 500.0);
      expect(tx.type, 'expense');
      expect(tx.merchant, 'Rahul Patil');
      expect(tx.paymentSource, 'SBI');
      expect(tx.referenceId, '654321987654');
    });

    test('parses bank CREDIT SMS from family member and ignores Avl Bal', () {
      final tx = PaymentMessageParser.parse(
        captureMethod: 'sms_auto',
        sender: 'VM-HDFCBK',
        title: 'VM-HDFCBK',
        body:
            'Your A/c XX1234 is credited by Rs.1,500.00 on 08-12-26 by a/c linked to VPA dad@okaxis. Avl Bal Rs.18,450.00',
        timestamp: now,
      );
      expect(tx, isNotNull);
      expect(tx!.amount, 1500.0);
      expect(tx.type, 'income');
      expect(tx.isCredit, isTrue);
      expect(tx.category, 'Pocket Money');
    });

    test('parses Bank of Maharashtra / Axis UPI/DR and UPI/CR formats', () {
      final debit = PaymentMessageParser.parse(
        captureMethod: 'sms_auto',
        sender: 'VM-MAHABK',
        title: 'VM-MAHABK',
        body:
            'Dear Customer, Your Ac X1234 is debited with INR 250.00 on 08Dec26 Info: UPI/DR/432198765432/MOM PATIL. Avl Bal INR 5400.00',
        timestamp: now,
      );
      expect(debit, isNotNull);
      expect(debit!.amount, 250.0);
      expect(debit.type, 'expense');
      expect(debit.merchant, 'Mom Patil');
      expect(debit.paymentSource, 'Bank of Maharashtra');

      final credit = PaymentMessageParser.parse(
        captureMethod: 'sms_auto',
        sender: 'VM-AXISBK',
        title: 'VM-AXISBK',
        body:
            'INR 2,000.00 credited to A/c no. XX4321 on 08-12-26 Info: UPI/CR/998877665544/SNEHA. Avl Bal INR 9,200.00',
        timestamp: now,
      );
      expect(credit, isNotNull);
      expect(credit!.amount, 2000.0);
      expect(credit.type, 'income');
      expect(credit.merchant, 'Sneha');
    });

    test('parses ICICI debit SMS even when receiver credited appears in text', () {
      final tx = PaymentMessageParser.parse(
        captureMethod: 'sms_auto',
        sender: 'AD-ICICIB',
        title: 'AD-ICICIB',
        body:
            'ICICI Bank Acct XX901 debited for Rs 1,200.00 on 08-Dec-26; MYNTRA credited. UPI:432112345678.',
        timestamp: now,
      );
      expect(tx, isNotNull);
      expect(tx!.amount, 1200.0);
      expect(tx.type, 'expense');
      expect(tx.merchant, 'Myntra');
      expect(tx.category, 'Shopping');
    });

    test('parses refund/cashback credit alert from official bank accurately', () {
      final tx = PaymentMessageParser.parse(
        captureMethod: 'sms_auto',
        sender: 'VM-HDFCBK',
        title: 'VM-HDFCBK',
        body: 'Rs. 199.00 refunded from Zomato to your HDFC Bank A/C XX1234.',
        timestamp: now,
      );
      expect(tx, isNotNull);
      expect(tx!.type, 'refund');
      expect(tx.isCredit, isTrue);
      expect(tx.category, 'Refund & Cashback');
    });

    test('strictly drops genuine OTPs, PINs, failed payments, and promos', () {
      expect(
        PaymentMessageParser.parse(
          captureMethod: 'sms_auto',
          sender: 'VM-HDFCBK',
          title: 'VM-HDFCBK',
          body: 'Your OTP for Rs.4,500 transaction is 849201. Do not share.',
          timestamp: now,
        ),
        isNull,
      );

      expect(
        PaymentMessageParser.parse(
          captureMethod: 'sms_auto',
          sender: 'VM-SBIINB',
          title: 'VM-SBIINB',
          body: 'Transaction of Rs.900 to Flipkart failed due to bank timeout.',
          timestamp: now,
        ),
        isNull,
      );

      expect(
        PaymentMessageParser.parse(
          captureMethod: 'sms_auto',
          sender: 'AD-PROMO',
          title: 'AD-PROMO',
          body: 'Pre-approved loan upto Rs. 5,00,000! Apply now.',
          timestamp: now,
        ),
        isNull,
      );
    });

    test(
      'locks decoded Category for official bank Sneha Food Centre debit, ignores non-bank/personal SMS, and keeps unknown Others editable',
      () {
        final foodBankSms = PaymentMessageParser.parse(
          captureMethod: 'sms_auto',
          sender: 'AD-HDFCBK',
          title: 'AD-HDFCBK',
          body:
              'HDFC Bank A/c XX4512 debited by Rs.120.00 to Sneha Food Centre via Google Pay UPI Ref 8877665544',
          timestamp: now,
        );
        expect(foodBankSms, isNotNull);
        expect(foodBankSms!.category, 'Food & Dining');
        expect(foodBankSms.paymentSource, 'Google Pay');
        expect(foodBankSms.categoryLocked, isTrue);
        expect(foodBankSms.modeLocked, isTrue);

        // Personal mobile number SMS MUST be ignored even if it says debited/credited!
        expect(
          PaymentMessageParser.parse(
            captureMethod: 'sms_auto',
            sender: '+919876543210',
            title: '+919876543210',
            body: 'Your SBI A/c X1234 debited by Rs.500 to Test',
            timestamp: now,
          ),
          isNull,
        );

        // Non-bank third-party app promo notification MUST be ignored!
        expect(
          PaymentMessageParser.parse(
            captureMethod: 'notification_auto',
            sender: 'Swiggy',
            title: 'Swiggy Offer',
            body: 'Paid Rs.200? Get Rs.50 cashback on your next order!',
            timestamp: now,
          ),
          isNull,
        );

        final personBankSms = PaymentMessageParser.parse(
          captureMethod: 'sms_auto',
          sender: 'VM-SBIUPI',
          title: 'VM-SBIUPI',
          body:
              'Dear UPI user A/C X1234 debited by 10.0 on 09Dec26; Anita Deshmukh credited. Ref 999888777',
          timestamp: now,
        );
        expect(personBankSms, isNotNull);
        expect(personBankSms!.paymentSource, 'SBI'); // NOT falsely 'CRED'!
        expect(personBankSms.category, 'Others');
        expect(personBankSms.categoryLocked, isFalse);
        expect(personBankSms.modeLocked, isFalse);
      },
    );

    test(
      'ignores Jio/Airtel recharge reminders and promo cashback teasers, while still capturing real bank debit for Jio recharge',
      () {
        expect(
          PaymentMessageParser.parse(
            captureMethod: 'sms_auto',
            sender: 'JM-JIOINF',
            title: 'JM-JIOINF',
            body:
                'Recharge your Jio number 9876543210 with Rs.299 plan now & get Rs.50 cashback on MyJio app!',
            timestamp: now,
          ),
          isNull,
        );

        expect(
          PaymentMessageParser.parse(
            captureMethod: 'sms_auto',
            sender: 'AD-JIO',
            title: 'AD-JIO',
            body:
                'Your Jio plan is expiring soon! Recharge your number with Rs.299 to enjoy unlimited calls & data. Refund policy applies.',
            timestamp: now,
          ),
          isNull,
        );

        // Actual bank debit for a Jio recharge MUST still be captured as an Expense!
        final actualRechargeDebit = PaymentMessageParser.parse(
          captureMethod: 'sms_auto',
          sender: 'VK-HDFCBK',
          title: 'VK-HDFCBK',
          body:
              'Amt Sent Rs.299.00 From HDFC Bank A/C *4512 To JIO PREPAID On 10-12-26 Ref 9988776655',
          timestamp: now,
        );
        expect(actualRechargeDebit, isNotNull);
        expect(actualRechargeDebit!.type, 'expense');
        expect(actualRechargeDebit.amount, 299.0);
        expect(actualRechargeDebit.category, 'Bills & Recharge');
      },
    );

    test(
      'parses exact real-world BOI credit SMS (without sender name) and SBI debit SMS (with & without transfer name) while ignoring non-bank lookalikes',
      () {
        // Real BOI Credit SMS format (no sender name mentioned)
        final boiCredit = PaymentMessageParser.parse(
          captureMethod: 'sms_auto',
          sender: 'JD-BOIIND-S',
          title: 'JD-BOIIND-S',
          body:
              'BOI -  Rs.100.00 Credited to your Ac XX1234 on 10-12-26 by UPI ref No.123456789012.Avl Bal 183.68',
          timestamp: now,
        );
        expect(boiCredit, isNotNull);
        expect(boiCredit!.type, 'income');
        expect(boiCredit.amount, 100.0);
        expect(boiCredit.paymentSource, 'Bank of India');
        expect(boiCredit.merchant, 'Bank of India Credit');
        expect(boiCredit.referenceId, '123456789012');

        // Real SBI Debit SMS format (transfer name mentioned)
        final sbiDebit = PaymentMessageParser.parse(
          captureMethod: 'sms_auto',
          sender: 'JX-SBIUPI-S',
          title: 'JX-SBIUPI-S',
          body:
              'Dear UPI user A/C X9876 debited by 150.00 on date 10Dec26 trf to PRIYA SHARMA Refno 987654321098 If not u? call-1800111109 for other services-18001234-SBI',
          timestamp: now,
        );
        expect(sbiDebit, isNotNull);
        expect(sbiDebit!.type, 'expense');
        expect(sbiDebit.amount, 150.0);
        expect(sbiDebit.paymentSource, 'SBI');
        expect(sbiDebit.merchant, 'Priya Sharma');
        expect(sbiDebit.referenceId, '987654321098');

        // SBI Debit SMS format WITHOUT transfer name mentioned
        final sbiDebitNoName = PaymentMessageParser.parse(
          captureMethod: 'sms_auto',
          sender: 'JX-SBIUPI-S',
          title: 'JX-SBIUPI-S',
          body:
              'Dear UPI user A/C X9876 debited by 220.00 on date 10Dec26 Refno 987654399999 If not u? call-1800111109 for other services-18001234-SBI',
          timestamp: now,
        );
        expect(sbiDebitNoName, isNotNull);
        expect(sbiDebitNoName!.type, 'expense');
        expect(sbiDebitNoName.amount, 220.0);
        expect(sbiDebitNoName.paymentSource, 'SBI');
        expect(sbiDebitNoName.merchant, 'SBI UPI Debit');
        expect(sbiDebitNoName.referenceId, '987654399999');

        // Non-bank SMS mentioning generic "bank account" MUST be strictly ignored!
        expect(
          PaymentMessageParser.parse(
            captureMethod: 'sms_auto',
            sender: 'AD-MYAPP',
            title: 'AD-MYAPP',
            body:
                'Rs.500 credited to your bank account! Open app to claim reward.',
            timestamp: now,
          ),
          isNull,
        );

        // Bank Debit Card promo without actual debit/credit verb MUST be ignored!
        expect(
          PaymentMessageParser.parse(
            captureMethod: 'sms_auto',
            sender: 'AD-HDFCBK',
            title: 'AD-HDFCBK',
            body:
                'Upgrade your HDFC Debit Card XX1234 today and enjoy Rs.500 voucher.',
            timestamp: now,
          ),
          isNull,
        );
      },
    );

    test(
      'recognizes transfers across Public, Private, Small Finance, Payments, Co-op, and Foreign banks in India',
      () {
        final samples = <({String sender, String body, String expectedBank, String expectedType, double expectedAmount})>[
          (
            sender: 'VM-PNBSMS',
            body: 'Your A/c XX4321 is credited with Rs.2,500.00 on 10-12-26 by UPI Ref 112233445566. Avl Bal Rs.12,000.00 -PNB',
            expectedBank: 'PNB',
            expectedType: 'income',
            expectedAmount: 2500,
          ),
          (
            sender: 'AD-AUBANK',
            body: 'INR 350.00 debited from AU Small Finance Bank A/c XX8877 via UPI to ZOMATO Ref 998877665544.',
            expectedBank: 'AU Small Finance Bank',
            expectedType: 'expense',
            expectedAmount: 350,
          ),
          (
            sender: 'JD-IPPBMS',
            body: 'Your IPPB A/C XX9911 credited by Rs.750.00 on 10Dec26 UPI Refno 776655443322.',
            expectedBank: 'India Post Payments Bank',
            expectedType: 'income',
            expectedAmount: 750,
          ),
          (
            sender: 'VM-SARASW',
            body: 'Saraswat Bank A/c XX3344 debited by Rs.420.00 on 10-12-26 trf to DMART Ref 554433221100.',
            expectedBank: 'Saraswat Bank',
            expectedType: 'expense',
            expectedAmount: 420,
          ),
          (
            sender: 'AX-KOTAKB',
            body: 'Sent Rs.180.00 from Kotak Bank A/c X6677 to UBER on 10-12-26 Ref 443322110099.',
            expectedBank: 'Kotak Bank',
            expectedType: 'expense',
            expectedAmount: 180,
          ),
          (
            sender: 'VM-HSBCIN',
            body: 'HSBC A/C XX2211 credited for INR 5,000.00 via NEFT Ref 332211009988.',
            expectedBank: 'HSBC Bank',
            expectedType: 'income',
            expectedAmount: 5000,
          ),
        ];

        for (final s in samples) {
          final parsed = PaymentMessageParser.parse(
            captureMethod: 'sms_auto',
            sender: s.sender,
            title: s.sender,
            body: s.body,
            timestamp: now,
          );
          expect(parsed, isNotNull, reason: 'Failed to parse ${s.sender}');
          expect(parsed!.paymentSource, s.expectedBank);
          expect(parsed.type, s.expectedType);
          expect(parsed.amount, s.expectedAmount);
        }
      },
    );
  });
}
