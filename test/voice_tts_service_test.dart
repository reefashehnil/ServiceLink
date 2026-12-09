import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:servicelink/services/voice_ai_service.dart';
import 'package:servicelink/services/voice_tts_service.dart';

void main() {
  group('VoiceTtsService', () {
    test('formats Bangla currency, bullets, and distance units cleanly', () {
      const raw = '• চার্জ: ৳1500\n• দূরত্ব: 1.5 km';
      final formatted = VoiceTtsService.formatForSpeech(raw, VoiceLang.bn);
      expect(formatted.contains('টাকা 1500'), isTrue);
      expect(formatted.contains('1.5 কিলোমিটার'), isTrue);
      expect(formatted.contains('•'), isFalse);
    });

    test('splits long Bangla text cleanly into <= 170-char chunks', () {
      const longText =
          'অনুগ্রহ করে আপনার বুকিংটি নিশ্চিত করুন। সার্ভিস: AC Repair। '
          'প্রোভাইডার: রহিম টেকনিশিয়ান, ১.২ কিলোমিটার দূরে। '
          'ঠিকানা: ধানমন্ডি ২৭, ঢাকা। চার্জ: টাকা ১৫০০। '
          'অ্যাসাইন করতে হ্যাঁ বলুন অথবা কনফার্ম বাটনে ট্যাপ করুন।';
      final chunks = VoiceTtsService.splitIntoTtsChunks(longText, maxLen: 100);
      expect(chunks.length, greaterThan(1));
      for (final c in chunks) {
        expect(c.length, lessThanOrEqualTo(100));
      }
    });

    test('wraps PCM16 mono bytes in valid RIFF/WAVE header', () {
      final pcm = Uint8List.fromList([0, 1, 2, 3, 4, 5, 6, 7]);
      final wav = VoiceTtsService.wrapPcm16MonoAsWav(pcm, sampleRate: 24000);
      expect(wav.length, 44 + pcm.length);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
    });

    test('online Bangla TTS returns playable MP3 audio bytes', () async {
      final service = VoiceTtsService();
      const sample = 'হ্যালো! আপনার এসি সার্ভিসিং বুকিং নিশ্চিত করুন।';

      final translateMp3 = await service.fetchGoogleTranslateBanglaTts(sample);
      expect(translateMp3, isNotNull);
      expect(translateMp3!.length, greaterThan(1000));
    });
  });
}
