class PasswordEvaluation {
  const PasswordEvaluation({
    required this.hasMinLength,
    required this.hasUppercase,
    required this.hasLowercase,
    required this.hasDigit,
    required this.hasSpecial,
  });

  final bool hasMinLength;
  final bool hasUppercase;
  final bool hasLowercase;
  final bool hasDigit;
  final bool hasSpecial;

  bool get isValid =>
      hasMinLength && hasUppercase && hasLowercase && hasDigit && hasSpecial;

  int get score {
    int passed = 0;
    if (hasMinLength) passed++;
    if (hasUppercase && hasLowercase) passed++;
    if (hasDigit) passed++;
    if (hasSpecial) passed++;
    return passed;
  }

  String get label => switch (score) {
    0 || 1 => 'Weak',
    2 => 'Fair',
    3 => 'Good',
    _ => 'Strong',
  };
}

abstract final class AuthValidators {
  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );

  static String? validateFullName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Please enter your full name.';
    if (trimmed.length < 2) return 'Full name must be at least 2 characters.';
    if (trimmed.length > 100) return 'Full name is too long.';
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Please enter your email address.';
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Please enter a valid email address.';
    }
    return null;
  }

  static String? validateLoginPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter your password.';
    }
    return null;
  }

  static PasswordEvaluation evaluatePassword(String password) {
    return PasswordEvaluation(
      hasMinLength: password.length >= 8,
      hasUppercase: RegExp(r'[A-Z]').hasMatch(password),
      hasLowercase: RegExp(r'[a-z]').hasMatch(password),
      hasDigit: RegExp(r'[0-9]').hasMatch(password),
      hasSpecial: RegExp(r'[^A-Za-z0-9]').hasMatch(password),
    );
  }

  static String? validateStrongPassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) return 'Please create a password.';
    final eval = evaluatePassword(password);
    if (!eval.hasMinLength) return 'Password must be at least 8 characters.';
    if (!eval.hasUppercase) return 'Include at least one uppercase letter.';
    if (!eval.hasLowercase) return 'Include at least one lowercase letter.';
    if (!eval.hasDigit) return 'Include at least one number.';
    if (!eval.hasSpecial) return 'Include at least one special character.';
    return null;
  }

  static String? validateConfirmPassword(String? value, String original) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password.';
    }
    if (value != original) {
      return 'Passwords do not match.';
    }
    return null;
  }

  static String maskEmail(String email) {
    final parts = email.split('@');
    if (parts.length != 2 || parts[0].isEmpty) return '***';
    final local = parts[0];
    final domain = parts[1];
    if (local.length <= 2) return '${local[0]}*@$domain';
    final start = local.substring(0, 2);
    final end = local.length > 4 ? local.substring(local.length - 1) : '';
    return '$start***$end@$domain';
  }
}
