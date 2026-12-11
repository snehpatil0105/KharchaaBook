import 'package:flutter_test/flutter_test.dart';
import 'package:kharchaabook/core/utils/validators.dart';

void main() {
  group('AuthValidators', () {
    test('validates email addresses accurately', () {
      expect(AuthValidators.validateEmail(''), isNotNull);
      expect(AuthValidators.validateEmail('invalid-email'), isNotNull);
      expect(AuthValidators.validateEmail('user@domain.com'), isNull);
    });

    test('validates full name', () {
      expect(AuthValidators.validateFullName(''), isNotNull);
      expect(AuthValidators.validateFullName('A'), isNotNull);
      expect(AuthValidators.validateFullName('Aarav Sharma'), isNull);
    });

    test('evaluates and validates strong passwords', () {
      expect(AuthValidators.validateStrongPassword('short'), isNotNull);
      expect(
        AuthValidators.validateStrongPassword('alllowercase1!'),
        isNotNull,
      );
      expect(AuthValidators.validateStrongPassword('NoNumber!'), isNotNull);
      expect(AuthValidators.validateStrongPassword('NoSpecial123'), isNotNull);
      expect(AuthValidators.validateStrongPassword('StrongPass@123'), isNull);

      final eval = AuthValidators.evaluatePassword('StrongPass@123');
      expect(eval.isValid, isTrue);
      expect(eval.score, 4);
      expect(eval.label, 'Strong');
    });

    test('checks confirm password equality', () {
      expect(
        AuthValidators.validateConfirmPassword('Diff@123', 'Strong@123'),
        isNotNull,
      );
      expect(
        AuthValidators.validateConfirmPassword('Strong@123', 'Strong@123'),
        isNull,
      );
    });

    test('masks email addresses cleanly', () {
      expect(
        AuthValidators.maskEmail('aarav.sharma@gmail.com'),
        'aa***a@gmail.com',
      );
      expect(AuthValidators.maskEmail('ab@kb.in'), 'a*@kb.in');
    });
  });
}
