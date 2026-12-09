import 'package:flutter_test/flutter_test.dart';
import 'package:servicelink/services/voice_ai_service.dart';

void main() {
  final ai = VoiceAiService();
  const categories = ['AC Repair', 'Plumbing', 'Electrical', 'Cleaning'];

  group('VoiceAiService bilingual parsing', () {
    test('parses messy English request with service, location, and budget', () async {
      final res = await ai.processUtterance(
        transcript: 'uh hey I need ac servicing in mirpur 10 my budget is 800 taka',
        lang: VoiceLang.en,
        stage: VoiceFlowStage.gathering,
        currentDraft: const VoiceBookingDraft(),
        availableCategories: categories,
      );

      expect(res.needsClarification, isFalse);
      expect(res.draft.category, 'AC Repair');
      expect(res.draft.area, 'Mirpur 10');
      expect(res.draft.budget, 800);
    });

    test('parses Bangla request with Bangla numerals', () async {
      final res = await ai.processUtterance(
        transcript: 'মিরপুর ১০ এ এসি সার্ভিসিং লাগবে, বাজেট ৫০০ টাকা',
        lang: VoiceLang.bn,
        stage: VoiceFlowStage.gathering,
        currentDraft: const VoiceBookingDraft(),
        availableCategories: categories,
      );

      expect(res.needsClarification, isFalse);
      expect(res.draft.category, 'AC Repair');
      expect(res.draft.area, 'Mirpur 10');
      expect(res.draft.budget, 500);
    });

    test('asks for clarification when fields are missing and merges multi-turn replies', () async {
      final turn1 = await ai.processUtterance(
        transcript: 'My bathroom pipe is leaking',
        lang: VoiceLang.en,
        stage: VoiceFlowStage.gathering,
        currentDraft: const VoiceBookingDraft(),
        availableCategories: categories,
      );

      expect(turn1.needsClarification, isTrue);
      expect(turn1.draft.category, 'Plumbing');
      expect(turn1.draft.hasLocation, isFalse);
      expect(turn1.draft.hasBudget, isFalse);

      final turn2 = await ai.processUtterance(
        transcript: 'Use my current location and budget 1000 taka',
        lang: VoiceLang.en,
        stage: VoiceFlowStage.gathering,
        currentDraft: turn1.draft,
        availableCategories: categories,
      );

      expect(turn2.needsClarification, isFalse);
      expect(turn2.draft.category, 'Plumbing');
      expect(turn2.draft.useCurrentLocation, isTrue);
      expect(turn2.draft.budget, 1000);
    });

    test('asks to repeat on unclear input', () async {
      final res = await ai.processUtterance(
        transcript: 'blah blah hello there',
        lang: VoiceLang.bn,
        stage: VoiceFlowStage.gathering,
        currentDraft: const VoiceBookingDraft(),
        availableCategories: categories,
      );

      expect(res.intent, 'unclear');
      expect(res.needsClarification, isTrue);
    });

    test('understands English and Bangla confirmation / rejection', () async {
      final yesBn = await ai.processUtterance(
        transcript: 'হ্যাঁ কনফার্ম করুন',
        lang: VoiceLang.bn,
        stage: VoiceFlowStage.budgetMismatch,
        currentDraft: const VoiceBookingDraft(category: 'AC Repair', locationText: 'Mirpur', budget: 500),
        availableCategories: categories,
      );
      expect(yesBn.intent, 'confirm');

      final noEn = await ai.processUtterance(
        transcript: 'no cancel it',
        lang: VoiceLang.en,
        stage: VoiceFlowStage.confirming,
        currentDraft: const VoiceBookingDraft(category: 'AC Repair', locationText: 'Mirpur', budget: 500),
        availableCategories: categories,
      );
      expect(noEn.intent, 'reject');
    });
  });
}
