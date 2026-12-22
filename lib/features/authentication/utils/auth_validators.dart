/// Shared form field validators for authentication screens.
class AuthValidators {
  AuthValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  // Supports Latin and non-Latin Unicode letters (e.g. Ethiopic/Amharic)
  // along with spaces, hyphens, apostrophes, and periods.
  static final RegExp _nameRegex = RegExp(r"^[\p{L}\s\-'.]+$", unicode: true);

  static String? validateName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your full name';
    }
    final trimmed = value.trim();
    if (trimmed.length < 2) {
      return 'Name must be at least 2 characters';
    }
    if (trimmed.length > 50) {
      return 'Name must be 50 characters or fewer';
    }
    if (!_nameRegex.hasMatch(trimmed)) {
      return 'Name should only contain letters and spaces';
    }
    return null;
  }

  static String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your email';
    }
    if (!_emailRegex.hasMatch(value.trim())) {
      return 'Please enter a valid email address';
    }
    return null;
  }

  /// Password strength rule used on Registration and Reset Password screens.
  static String? validateStrongPassword(
    String? value, {
    String emptyMessage = 'Please enter a password',
  }) {
    if (value == null || value.isEmpty) {
      return emptyMessage;
    }
    if (value.length < 8) {
      return 'Password must be at least 8 characters';
    }
    if (!RegExp(r'[a-zA-Z]').hasMatch(value)) {
      return 'Password must contain at least one letter';
    }
    if (!RegExp(r'[0-9]').hasMatch(value)) {
      return 'Password must contain at least one number';
    }
    return null;
  }

  static String? validateLoginPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter your password';
    }
    if (value.length < 8) {
      return 'Password must be at least 8 characters';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String expected) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your new password';
    }
    if (value != expected) {
      return 'Passwords do not match';
    }
    return null;
  }
}
