import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import '../core/config/ai_config.dart';
import 'voice_ai_service.dart';

/// Bilingual Text-to-Speech service for English and Bangla.
///
/// Strategy for Bangla (`VoiceLang.bn`) — requires ZERO manual installation on the user's phone:
/// 1. Checks if the phone already has an installed offline Bangla voice (`bn-BD` / `bn-IN`)
///    under Google TTS (`com.google.android.tts`).
/// 2. If not (common on Android phones without Bangla TTS packs downloaded), automatically
///    streams natural Bangla audio online via `AudioPlayer` (~0.3s latency, zero Gemini quota),
///    with Gemini TTS and local device TTS as secondary fallbacks.
class VoiceTtsService {
  FlutterTts? _ttsInstance;
  AudioPlayer? _playerInstance;

  FlutterTts get _tts => _ttsInstance ??= FlutterTts();
  AudioPlayer get _player => _playerInstance ??= AudioPlayer();

  bool _initialized = false;
  bool _localVoicesChecked = false;
  String? _offlineBanglaLocale;
  Map<String, String>? _offlineBanglaVoice;
  String? _anyBanglaLocale;
  Map<String, String>? _anyBanglaVoice;
  String? _localEnglishLocale;

  /// Incremented on every new `speak()` or `stop()` to cancel stale async audio tasks.
  int _speakGeneration = 0;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      if (!kIsWeb && Platform.isAndroid) {
        final engines = await _tts.getEngines;
        if (engines is List) {
          final hasGoogleTts = engines.any(
            (e) => e.toString().toLowerCase() == 'com.google.android.tts',
          );
          if (hasGoogleTts) {
            await _tts.setEngine('com.google.android.tts');
          }
        }
      }

      await _tts.setSpeechRate(0.48);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _discoverLocalVoices();
    } catch (_) {
      // Keep running; online Bangla TTS will still work seamlessly.
    }
  }

  Future<void> _discoverLocalVoices() async {
    if (_localVoicesChecked) return;
    _localVoicesChecked = true;

    try {
      final rawVoices = await _tts.getVoices;
      final banglaVoices = <Map<String, String>>[];
      if (rawVoices is List) {
        for (final v in rawVoices) {
          if (v is Map) {
            final name = (v['name'] ?? '').toString();
            final locale = (v['locale'] ?? '').toString();
            if (name.isEmpty || locale.isEmpty) continue;
            final lowerLoc = locale.toLowerCase().replaceAll('_', '-');
            if (lowerLoc == 'bn' || lowerLoc.startsWith('bn-')) {
              banglaVoices.add({'name': name, 'locale': locale});
            } else if (_localEnglishLocale == null && lowerLoc.startsWith('en-us')) {
              _localEnglishLocale = locale;
            }
          }
        }
      }

      banglaVoices.sort((a, b) => _scoreBanglaVoice(b).compareTo(_scoreBanglaVoice(a)));

      final isAndroid = !kIsWeb && Platform.isAndroid;
      for (final voice in banglaVoices) {
        final loc = voice['locale']!;
        final nameLower = voice['name']!.toLowerCase();
        if (!await _isLangAvailable(loc)) continue;

        _anyBanglaLocale ??= loc;
        _anyBanglaVoice ??= voice;

        // On Android, only trust voices explicitly marked "-local" as guaranteed offline Bangla.
        // Non-local/network entries often silently fall back to English when voice data isn't installed.
        final isVerifiedOffline = !isAndroid || nameLower.contains('local');
        if (isVerifiedOffline && _offlineBanglaLocale == null) {
          _offlineBanglaLocale = loc;
          _offlineBanglaVoice = voice;
          break;
        }
      }

      _localEnglishLocale ??= 'en-US';
    } catch (_) {
      _localEnglishLocale ??= 'en-US';
    }
  }

  int _scoreBanglaVoice(Map<String, String> v) {
    final loc = (v['locale'] ?? '').toLowerCase().replaceAll('_', '-');
    final name = (v['name'] ?? '').toLowerCase();
    int score = 0;
    if (loc == 'bn-bd') score += 40;
    if (loc == 'bn-in') score += 20;
    if (name.contains('local')) score += 15;
    if (name.contains('network')) score += 5;
    return score;
  }

  Future<bool> _isLangAvailable(String locale) async {
    try {
      final res = await _tts.isLanguageAvailable(locale);
      return res == true || res == 1;
    } catch (_) {
      return false;
    }
  }

  Future<void> setPreferredLanguage(VoiceLang lang) async {
    await init();
    try {
      if (lang == VoiceLang.en) {
        await _tts.setLanguage(_localEnglishLocale ?? 'en-US');
      } else if (_offlineBanglaLocale != null) {
        await _tts.setLanguage(_offlineBanglaLocale!);
        if (_offlineBanglaVoice != null) {
          await _tts.setVoice(_offlineBanglaVoice!);
        }
      }
    } catch (_) {}
  }

  Future<void> stop() async {
    _speakGeneration++;
    try {
      await _ttsInstance?.stop();
    } catch (_) {}
    try {
      await _playerInstance?.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
    try {
      await _playerInstance?.dispose();
    } catch (_) {}
  }

  Future<void> speak(String rawText, {required VoiceLang lang}) async {
    final cleaned = formatForSpeech(rawText, lang);
    if (cleaned.isEmpty) return;

    await init();
    final gen = ++_speakGeneration;

    // Stop any previous playback first
    try {
      await _ttsInstance?.stop();
    } catch (_) {}
    try {
      await _playerInstance?.stop();
    } catch (_) {}

    if (gen != _speakGeneration) return;

    if (lang == VoiceLang.en) {
      await _speakLocalEnglish(cleaned);
      return;
    }

    // Bangla path:
    // 1. If device has a verified installed offline Bangla voice, use it instantaneously.
    if (_offlineBanglaLocale != null) {
      final spokeLocally = await _trySpeakLocalBangla(
        cleaned,
        locale: _offlineBanglaLocale!,
        voice: _offlineBanglaVoice,
      );
      if (spokeLocally || gen != _speakGeneration) return;
    }

    // 2. Otherwise, play crisp natural Bangla audio online (zero installation on phone!).
    final spokeOnline = await _speakOnlineBangla(cleaned, generation: gen);
    if (spokeOnline || gen != _speakGeneration) return;

    // 3. Last-resort offline fallback if internet is unreachable.
    if (_anyBanglaLocale != null) {
      await _trySpeakLocalBangla(
        cleaned,
        locale: _anyBanglaLocale!,
        voice: _anyBanglaVoice,
      );
    }
  }

  Future<void> _speakLocalEnglish(String text) async {
    try {
      await _tts.setLanguage(_localEnglishLocale ?? 'en-US');
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<bool> _trySpeakLocalBangla(
    String text, {
    required String locale,
    Map<String, String>? voice,
  }) async {
    try {
      final setRes = await _tts.setLanguage(locale);
      final ok = setRes == 1 || setRes == true;
      if (!ok) return false;
      if (voice != null) {
        await _tts.setVoice(voice);
      }
      final speakRes = await _tts.speak(text);
      return speakRes == 1 || speakRes == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _speakOnlineBangla(String text, {required int generation}) async {
    // Primary online Bangla voice: fast Google Bangla MP3 chunks (~0.3s latency, zero Gemini quota)
    final chunks = splitIntoTtsChunks(text, maxLen: 170);
    bool playedAnyChunk = false;

    for (final chunk in chunks) {
      if (generation != _speakGeneration) return true;
      final mp3Bytes = await fetchGoogleTranslateBanglaTts(chunk);
      if (generation != _speakGeneration) return true;
      if (mp3Bytes == null || mp3Bytes.isEmpty) {
        if (!playedAnyChunk) break; // Try Gemini TTS fallback if first chunk failed
        continue;
      }

      try {
        final completer = Completer<void>();
        late final StreamSubscription<void> sub;
        sub = _player.onPlayerComplete.listen((_) {
          if (!completer.isCompleted) completer.complete();
        });
        await _player.play(BytesSource(mp3Bytes, mimeType: 'audio/mpeg'));
        playedAnyChunk = true;
        await completer.future.timeout(const Duration(seconds: 25), onTimeout: () {});
        await sub.cancel();
      } catch (_) {
        if (!playedAnyChunk) break;
      }
    }

    if (playedAnyChunk || generation != _speakGeneration) return true;

    // Secondary online Bangla voice fallback: Gemini TTS WAV
    if (AiConfig.hasGeminiKey) {
      final wavBytes = await synthesizeBanglaWithGemini(text);
      if (generation != _speakGeneration) return true;
      if (wavBytes != null && wavBytes.isNotEmpty) {
        try {
          await _player.play(BytesSource(wavBytes, mimeType: 'audio/wav'));
          return true;
        } catch (_) {}
      }
    }

    return false;
  }

  /// Generates Bangladeshi Bangla speech via Gemini TTS and wraps PCM into playable WAV bytes.
  Future<Uint8List?> synthesizeBanglaWithGemini(String text) async {
    if (!AiConfig.hasGeminiKey) return null;

    final endpoints = <Uri>[
      Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/${AiConfig.geminiTtsModel}:generateContent',
      ),
      if (AiConfig.geminiApiKey.startsWith('AQ.'))
        Uri.parse(
          'https://aiplatform.googleapis.com/v1/publishers/google/models/${AiConfig.geminiTtsModel}:generateContent',
        ),
    ];

    final body = {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {
              'text': 'Read the following Bengali text naturally and clearly in Bangladeshi Bangla, without adding extra words:\n$text',
            }
          ]
        }
      ],
      'generationConfig': {
        'responseModalities': ['AUDIO'],
        'speechConfig': {
          'voiceConfig': {
            'prebuiltVoiceConfig': {
              'voiceName': 'Aoede',
            }
          }
        }
      }
    };

    for (final uri in endpoints) {
      try {
        final resp = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': AiConfig.geminiApiKey,
              },
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 8));

        if (resp.statusCode != 200) continue;

        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final candidates = decoded['candidates'] as List<dynamic>?;
        if (candidates == null || candidates.isEmpty) continue;

        final parts = candidates.first['content']?['parts'] as List<dynamic>?;
        if (parts == null || parts.isEmpty) continue;

        for (final part in parts) {
          final inlineData = part['inlineData'] as Map<String, dynamic>?;
          if (inlineData == null) continue;
          final base64Audio = inlineData['data']?.toString();
          final mimeType = (inlineData['mimeType'] ?? '').toString().toLowerCase();
          if (base64Audio == null || base64Audio.isEmpty) continue;

          final rawBytes = base64Decode(base64Audio);
          if (mimeType.contains('wav') || mimeType.contains('mpeg') || mimeType.contains('mp3')) {
            return rawBytes;
          }

          final rateMatch = RegExp(r'rate=(\d+)').firstMatch(mimeType);
          final sampleRate = int.tryParse(rateMatch?.group(1) ?? '') ?? 24000;
          return wrapPcm16MonoAsWav(rawBytes, sampleRate: sampleRate);
        }
      } catch (_) {}
    }
    return null;
  }

  /// Fetches lightweight Bangla MP3 speech from Google Translate TTS endpoint.
  Future<Uint8List?> fetchGoogleTranslateBanglaTts(String text) async {
    try {
      final uri = Uri.https('translate.google.com', '/translate_tts', {
        'ie': 'UTF-8',
        'q': text,
        'tl': 'bn',
        'client': 'tw-ob',
      });
      final resp = await http.get(
        uri,
        headers: const {
          'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36',
          'Referer': 'https://translate.google.com/',
        },
      ).timeout(const Duration(seconds: 8));

      if (resp.statusCode == 200 && resp.bodyBytes.length > 200) {
        return resp.bodyBytes;
      }
    } catch (_) {}
    return null;
  }

  /// Cleans currency symbols, bullet points, and distance units for natural speech.
  static String formatForSpeech(String rawText, VoiceLang lang) {
    var t = rawText.trim();
    if (t.isEmpty) return '';

    t = t.replaceAll('•', '');
    if (lang == VoiceLang.bn) {
      t = t.replaceAll('৳', 'টাকা ');
      t = t.replaceAllMapped(
        RegExp(r'(\d+(?:\.\d+)?)\s*km\b', caseSensitive: false),
        (m) => '${m.group(1)} কিলোমিটার',
      );
      t = t.replaceAllMapped(
        RegExp(r'(\d+(?:\.\d+)?)\s*m\b', caseSensitive: false),
        (m) => '${m.group(1)} মিটার',
      );
      t = t.replaceAll(RegExp(r'\s*\n+\s*'), '। ');
    } else {
      t = t.replaceAll('৳', 'Taka ');
      t = t.replaceAll(RegExp(r'\s*\n+\s*'), '. ');
    }

    t = t.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    return t;
  }

  /// Splits long text cleanly on sentence/word boundaries for chunked TTS requests.
  static List<String> splitIntoTtsChunks(String text, {int maxLen = 170}) {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return const [];
    if (cleaned.length <= maxLen) return [cleaned];

    final chunks = <String>[];
    final sentences = cleaned.split(RegExp(r'(?<=[।.!?])\s+'));
    var current = '';

    for (final sentence in sentences) {
      if (sentence.isEmpty) continue;
      if (current.isEmpty && sentence.length <= maxLen) {
        current = sentence;
      } else if (current.isNotEmpty && current.length + 1 + sentence.length <= maxLen) {
        current = '$current $sentence';
      } else {
        if (current.isNotEmpty) {
          chunks.add(current);
          current = '';
        }
        if (sentence.length <= maxLen) {
          current = sentence;
        } else {
          for (final word in sentence.split(' ')) {
            if (current.isEmpty) {
              current = word;
            } else if (current.length + 1 + word.length <= maxLen) {
              current = '$current $word';
            } else {
              chunks.add(current);
              current = word;
            }
          }
        }
      }
    }
    if (current.isNotEmpty) chunks.add(current);
    return chunks;
  }

  /// Wraps raw 16-bit signed little-endian mono PCM bytes with a standard 44-byte WAV header.
  static Uint8List wrapPcm16MonoAsWav(Uint8List pcmBytes, {int sampleRate = 24000}) {
    const numChannels = 1;
    const bitsPerSample = 16;
    final byteRate = sampleRate * numChannels * (bitsPerSample ~/ 8);
    final blockAlign = numChannels * (bitsPerSample ~/ 8);
    final dataSize = pcmBytes.length;
    final totalSize = 36 + dataSize;

    final header = ByteData(44);
    header.setUint32(0, 0x52494646, Endian.big); // "RIFF"
    header.setUint32(4, totalSize, Endian.little);
    header.setUint32(8, 0x57415645, Endian.big); // "WAVE"
    header.setUint32(12, 0x666d7420, Endian.big); // "fmt "
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little); // PCM
    header.setUint16(22, numChannels, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    header.setUint32(36, 0x64617461, Endian.big); // "data"
    header.setUint32(40, dataSize, Endian.little);

    final out = Uint8List(44 + dataSize);
    out.setRange(0, 44, header.buffer.asUint8List());
    out.setRange(44, 44 + dataSize, pcmBytes);
    return out;
  }
}
