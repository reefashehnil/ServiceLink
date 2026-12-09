/// Configuration for the Voice AI Booking Assistant.
///
/// Recommended: store your Gemini API key in a gitignored `secrets.json` file
/// at the project root:
///   { "GEMINI_API_KEY": "your_api_key_here" }
/// and run with:
///   flutter run --dart-define-from-file=secrets.json
///
/// (Or pass `--dart-define=GEMINI_API_KEY=your_api_key_here`.)
class AiConfig {
  static const String _envKey = String.fromEnvironment('GEMINI_API_KEY', defaultValue: '');

  /// Optional local development fallback key (keep empty before committing to Git).
  static const String _localDevKey = '';

  static String get geminiApiKey => _envKey.isNotEmpty ? _envKey : _localDevKey;

  static bool get hasGeminiKey => geminiApiKey.trim().isNotEmpty;

  /// Fast, low-latency multilingual model with strong English & Bangla support.
  static const String geminiModel = 'gemini-2.5-flash';

  /// Gemini TTS model used as automatic online Bangla speech fallback when
  /// a phone does not have a local Bangla TTS voice pack installed.
  static const String geminiTtsModel = 'gemini-2.5-flash-preview-tts';
}
