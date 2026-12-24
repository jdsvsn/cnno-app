/// App-wide settings that the client still has to confirm.
/// Change them here only; the rest of the app reads these values.
class AppConfig {
  AppConfig._();

  /// Minimum days between today and the earliest preorder date (BR-03).
  /// TODO(Jude): confirm with the client. Proposed: 1 day.
  static const int preorderLeadDays = 1;

  /// Payment is made outside the app; the app only records the method (BR-08).
  /// TODO(Jude): confirm the accepted methods with the client.
  static const List<String> paymentMethods = [
    'Cash',
    'Bank transfer',
    'DuitNow QR',
  ];

  /// Gemini model used through Firebase AI Logic (free tier).
  static const String aiModel = 'gemini-3.5-flash-lite';

  /// AI questions and recommendations per customer per day (NFR-AI-03).
  static const int maxDailyAiCalls = 50;

  /// Shown when a customer reaches the daily AI limit.
  static const String aiLimitMessage =
      'You have reached today\'s limit for the assistant. Please try again tomorrow or contact CNNO directly.';

  /// EmailJS settings for the email receipt (FR-10). They are passed at build
  /// time, never stored in the repository:
  ///   flutter build apk --dart-define-from-file=emailjs.json
  /// The receipt is skipped (and the customer told) when they are missing.
  static const String emailJsServiceId = String.fromEnvironment('EMAILJS_SERVICE_ID');
  static const String emailJsTemplateId = String.fromEnvironment('EMAILJS_TEMPLATE_ID');
  static const String emailJsPublicKey = String.fromEnvironment('EMAILJS_PUBLIC_KEY');

  static bool get emailConfigured =>
      emailJsServiceId.isNotEmpty && emailJsTemplateId.isNotEmpty && emailJsPublicKey.isNotEmpty;

  /// Shown when the AI is unsure or unavailable (BR-09).
  static const String contactCnnoMessage =
      'I am not sure about that one. Please contact CNNO directly and they will help you.';

  /// Shown when the Order Assistant cannot be reached (FR-AI-03).
  static const String assistantUnavailableMessage =
      'The assistant is not available right now. Please contact CNNO directly and they will help you.';

  static const String brandText = "cnno's bakes";
}
