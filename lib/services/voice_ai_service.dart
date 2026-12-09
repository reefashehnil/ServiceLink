import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/config/ai_config.dart';

/// Supported languages for the Voice Booking Assistant.
enum VoiceLang { en, bn }

extension VoiceLangExt on VoiceLang {
  String get speechLocale => this == VoiceLang.en ? 'en_US' : 'bn_BD';
  String get ttsLocale => this == VoiceLang.en ? 'en-US' : 'bn-BD';
  String get displayName => this == VoiceLang.en ? 'English' : 'Bangla';
  String get shortLabel => this == VoiceLang.en ? 'EN' : 'বাং';
}

/// Conversation state machine stages.
enum VoiceFlowStage {
  gathering,
  budgetMismatch,
  confirming,
  completed,
}

/// Extracted structured booking data accumulated across voice turns.
class VoiceBookingDraft {
  final String? category;
  final String? locationText;
  final String? city;
  final String? area;
  final bool useCurrentLocation;
  final double? budget;
  final String? problemSummary;
  final bool isEmergency;

  const VoiceBookingDraft({
    this.category,
    this.locationText,
    this.city,
    this.area,
    this.useCurrentLocation = false,
    this.budget,
    this.problemSummary,
    this.isEmergency = false,
  });

  bool get hasCategory => category != null && category!.trim().isNotEmpty;
  bool get hasLocation =>
      useCurrentLocation || (locationText != null && locationText!.trim().isNotEmpty);
  bool get hasBudget => budget != null && budget! > 0;
  bool get isComplete => hasCategory && hasLocation && hasBudget;

  VoiceBookingDraft copyWith({
    String? category,
    String? locationText,
    String? city,
    String? area,
    bool? useCurrentLocation,
    double? budget,
    String? problemSummary,
    bool? isEmergency,
  }) {
    return VoiceBookingDraft(
      category: category ?? this.category,
      locationText: locationText ?? this.locationText,
      city: city ?? this.city,
      area: area ?? this.area,
      useCurrentLocation: useCurrentLocation ?? this.useCurrentLocation,
      budget: budget ?? this.budget,
      problemSummary: problemSummary ?? this.problemSummary,
      isEmergency: isEmergency ?? this.isEmergency,
    );
  }

  Map<String, dynamic> toJson() => {
        'category': category,
        'locationText': locationText,
        'city': city,
        'area': area,
        'useCurrentLocation': useCurrentLocation,
        'budget': budget,
        'problemSummary': problemSummary,
        'isEmergency': isEmergency,
      };
}

/// Parsed intent + merged draft returned by the AI layer.
class VoiceAiParseResult {
  /// 'provide_info' | 'confirm' | 'reject' | 'unclear'
  final String intent;
  final VoiceBookingDraft draft;
  final bool needsClarification;
  final String replyMessage;
  final bool usedGemini;

  const VoiceAiParseResult({
    required this.intent,
    required this.draft,
    required this.needsClarification,
    required this.replyMessage,
    required this.usedGemini,
  });
}

/// Parses natural, messy English / Bangla / Banglish speech into structured booking data.
/// Uses Gemini REST API when [AiConfig.hasGeminiKey] is configured, and falls back
/// seamlessly to a built-in bilingual Bangladesh NLP parser otherwise.
class VoiceAiService {
  Future<VoiceAiParseResult> processUtterance({
    required String transcript,
    required VoiceLang lang,
    required VoiceFlowStage stage,
    required VoiceBookingDraft currentDraft,
    required List<String> availableCategories,
  }) async {
    final cleaned = transcript.trim();
    if (cleaned.isEmpty) {
      return VoiceAiParseResult(
        intent: 'unclear',
        draft: currentDraft,
        needsClarification: true,
        replyMessage: lang == VoiceLang.en
            ? "I didn't catch that. Could you please repeat your request?"
            : 'আমি ঠিক শুনতে পাইনি। দয়া করে আবার একটু পরিষ্কার করে বলবেন?',
        usedGemini: false,
      );
    }

    if (AiConfig.hasGeminiKey) {
      try {
        final geminiResult = await _parseWithGemini(
          transcript: cleaned,
          lang: lang,
          stage: stage,
          currentDraft: currentDraft,
          availableCategories: availableCategories,
        );
        if (geminiResult != null) return geminiResult;
      } catch (_) {
        // Fall back gracefully so the customer is never blocked by network/quota errors.
      }
    }

    return _fallbackParse(
      transcript: cleaned,
      lang: lang,
      stage: stage,
      currentDraft: currentDraft,
      availableCategories: availableCategories,
    );
  }

  // -------------------- GEMINI STRUCTURED JSON PARSING --------------------

  Future<VoiceAiParseResult?> _parseWithGemini({
    required String transcript,
    required VoiceLang lang,
    required VoiceFlowStage stage,
    required VoiceBookingDraft currentDraft,
    required List<String> availableCategories,
  }) async {
    final endpoints = <Uri>[
      Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/${AiConfig.geminiModel}:generateContent',
      ),
      if (AiConfig.geminiApiKey.startsWith('AQ.'))
        Uri.parse(
          'https://aiplatform.googleapis.com/v1/publishers/google/models/${AiConfig.geminiModel}:generateContent',
        ),
    ];

    final catsList = availableCategories.isEmpty
        ? 'AC Repair, Plumbing, Electrician, Cleaning, Appliance Repair, Painting, Carpentry'
        : availableCategories.join(', ');

    final targetLangName = lang == VoiceLang.en ? 'English' : 'Bangla (বাংলা)';

    final systemInstruction = '''
You are the Voice Booking AI Assistant for "ServiceLink", a local home-service booking app in Bangladesh.
Customers speak naturally in English, Bangla (বাংলা), or Banglish (Bengali written in English letters). Speech may be messy, incomplete, or casual.

Available service categories in the database: [$catsList]

Current stage: "${stage.name}"
Already collected details: ${jsonEncode(currentDraft.toJson())}

Your job:
1. Understand the user's utterance and classify "intent":
   - If current stage is "budgetMismatch" or "confirming":
     * Return "confirm" if the user agrees (e.g., yes, ok, sure, proceed, confirm, book it, হ্যাঁ, জি, ঠিক আছে, কনফার্ম করুন, বুক করুন, রাজি).
     * Return "reject" if the user declines (e.g., no, cancel, stop, না, বাতিল, দরকার নেই).
     * Return "provide_info" if they give a new budget, location, or service instead.
     * Return "unclear" if you cannot tell what they meant.
   - If current stage is "gathering":
     * Extract any newly mentioned fields and MERGE with already collected details:
       - "category": MUST match one exact name from Available service categories if relevant (e.g. "AC servicing", "এসি ঠিক", "air conditioner" -> closest AC category; "কল নষ্ট"/"পানির লাইন" -> Plumbing; "ফ্যান/লাইট/কারেন্ট" -> Electrician). Keep existing value if not mentioned again.
       - "useCurrentLocation": true if user says "current location", "here", "my location", "আমার বর্তমান লোকেশন", "আমার লোকেশন", "এখানে".
       - "locationText": specific address/area/city mentioned (e.g., "Mirpur 10, Dhaka", "Dhanmondi 27", "মিরপুর ১০"). Keep existing if not mentioned.
       - "city": city name in English (default "Dhaka" if a Dhaka neighborhood like Mirpur/Gulshan/Dhanmondi/Uttara/Banani/Mohammadpur/Badda/Bashundhara is mentioned).
       - "area": neighborhood/area name if detected.
       - "budget": positive number in BDT (convert Bangla numerals like ৫০০ -> 500, হাজার -> 1000). Keep existing if not mentioned.
       - "problemSummary": short clean summary of the problem/work requested.
       - "isEmergency": true if user says urgent, emergency, right now, আজকেই, জরুরি, এখনই.
     * If speech is gibberish/off-topic and no new info was found, return intent "unclear".
2. Set "needsClarification" = true if intent == "unclear" OR (stage == "gathering" and any of category, location, or budget is still missing).
3. Write a short, polite, friendly "replyMessage" strictly in $targetLangName (max 2 sentences):
   - If unclear, politely ask them to repeat.
   - If missing 1-2 fields, acknowledge what you understood and ask only for the missing fields (service, location, or budget in Taka).
   - If all fields are ready, say you are searching for the best nearby provider.

Return ONLY valid JSON matching this schema:
{
  "intent": "provide_info" | "confirm" | "reject" | "unclear",
  "category": string | null,
  "locationText": string | null,
  "city": string | null,
  "area": string | null,
  "useCurrentLocation": boolean,
  "budget": number | null,
  "problemSummary": string | null,
  "isEmergency": boolean,
  "needsClarification": boolean,
  "replyMessage": string
}
''';

    final body = {
      'system_instruction': {
        'parts': [
          {'text': systemInstruction}
        ]
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': 'User said: "$transcript"'}
          ]
        }
      ],
      'generationConfig': {
        'temperature': 0.2,
        'responseMimeType': 'application/json',
      },
    };

    http.Response? response;
    for (final uri in endpoints) {
      final resp = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': AiConfig.geminiApiKey,
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        response = resp;
        break;
      }
    }

    if (response == null) return null;

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = decoded['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) return null;

    final rawText = candidates.first['content']?['parts']?.first?['text']?.toString();
    if (rawText == null || rawText.trim().isEmpty) return null;

    final jsonText = _stripMarkdownJson(rawText);
    final parsed = jsonDecode(jsonText) as Map<String, dynamic>;

    final merged = VoiceBookingDraft(
      category: _nonEmptyOrNull(parsed['category']) ?? currentDraft.category,
      locationText: _nonEmptyOrNull(parsed['locationText']) ?? currentDraft.locationText,
      city: _nonEmptyOrNull(parsed['city']) ?? currentDraft.city,
      area: _nonEmptyOrNull(parsed['area']) ?? currentDraft.area,
      useCurrentLocation: (parsed['useCurrentLocation'] == true) ||
          (currentDraft.useCurrentLocation && _nonEmptyOrNull(parsed['locationText']) == null),
      budget: _parsePositiveNum(parsed['budget']) ?? currentDraft.budget,
      problemSummary: _nonEmptyOrNull(parsed['problemSummary']) ?? currentDraft.problemSummary,
      isEmergency: (parsed['isEmergency'] == true) || currentDraft.isEmergency,
    );

    final intent = (parsed['intent'] ?? 'provide_info').toString();
    final needsClarification = intent == 'unclear' ||
        (stage == VoiceFlowStage.gathering
            ? !merged.isComplete
            : parsed['needsClarification'] == true);

    final reply = _nonEmptyOrNull(parsed['replyMessage']) ??
        _buildClarificationReply(lang, merged, intent == 'unclear');

    return VoiceAiParseResult(
      intent: intent,
      draft: merged,
      needsClarification: needsClarification,
      replyMessage: reply,
      usedGemini: true,
    );
  }

  // -------------------- SMART BILINGUAL FALLBACK NLP --------------------

  VoiceAiParseResult _fallbackParse({
    required String transcript,
    required VoiceLang lang,
    required VoiceFlowStage stage,
    required VoiceBookingDraft currentDraft,
    required List<String> availableCategories,
  }) {
    final normalized = _normalizeBanglaDigits(transcript).toLowerCase().trim();

    // 1. Handle yes/no confirmation during budgetMismatch or confirming stages
    if (stage == VoiceFlowStage.budgetMismatch || stage == VoiceFlowStage.confirming) {
      if (_isAffirmative(normalized)) {
        return VoiceAiParseResult(
          intent: 'confirm',
          draft: currentDraft,
          needsClarification: false,
          replyMessage: lang == VoiceLang.en
              ? 'Great! Proceeding with your request.'
              : 'ধন্যবাদ! আপনার অনুরোধটি সম্পন্ন করা হচ্ছে।',
          usedGemini: false,
        );
      }
      if (_isNegative(normalized)) {
        return VoiceAiParseResult(
          intent: 'reject',
          draft: currentDraft,
          needsClarification: false,
          replyMessage: lang == VoiceLang.en
              ? 'Okay, cancelled. You can tell me a new service or budget anytime.'
              : 'ঠিক আছে, বাতিল করা হয়েছে। আপনি চাইলে নতুন করে সার্ভিস বা বাজেট বলতে পারেন।',
          usedGemini: false,
        );
      }

      // Check if user gave a revised budget in budgetMismatch stage
      final newBudget = _extractBudget(normalized);
      if (stage == VoiceFlowStage.budgetMismatch && newBudget != null) {
        final updated = currentDraft.copyWith(budget: newBudget);
        return VoiceAiParseResult(
          intent: 'provide_info',
          draft: updated,
          needsClarification: false,
          replyMessage: lang == VoiceLang.en
              ? 'Got it, updating your budget to ৳${newBudget.toInt()} and searching again...'
              : 'বুঝেছি, আপনার বাজেট ৳${newBudget.toInt()} ধরে আবার খুঁজছি...',
          usedGemini: false,
        );
      }

      return VoiceAiParseResult(
        intent: 'unclear',
        draft: currentDraft,
        needsClarification: true,
        replyMessage: lang == VoiceLang.en
            ? 'Sorry, I did not understand. Please say "Yes" to confirm or "No" to cancel.'
            : 'দুঃখিত, বুঝতে পারিনি। কনফার্ম করতে "হ্যাঁ" অথবা বাতিল করতে "না" বলুন।',
        usedGemini: false,
      );
    }

    // 2. Gathering stage — extract category, location, budget, emergency
    final detectedCategory = _extractCategory(normalized, availableCategories);
    final detectedUseCurrent = _wantsCurrentLocation(normalized);
    final locationInfo = _extractLocation(transcript, normalized);
    final detectedBudget = _extractBudget(normalized);
    final detectedEmergency = _isEmergencyText(normalized);

    final foundAnything = detectedCategory != null ||
        detectedUseCurrent ||
        locationInfo != null ||
        detectedBudget != null;

    if (!foundAnything) {
      return VoiceAiParseResult(
        intent: 'unclear',
        draft: currentDraft,
        needsClarification: true,
        replyMessage: _buildClarificationReply(lang, currentDraft, true),
        usedGemini: false,
      );
    }

    final merged = VoiceBookingDraft(
      category: detectedCategory ?? currentDraft.category,
      locationText: locationInfo?.$1 ?? (detectedUseCurrent ? null : currentDraft.locationText),
      city: locationInfo?.$2 ?? currentDraft.city,
      area: locationInfo?.$3 ?? currentDraft.area,
      useCurrentLocation:
          detectedUseCurrent ? true : (locationInfo != null ? false : currentDraft.useCurrentLocation),
      budget: detectedBudget ?? currentDraft.budget,
      problemSummary: _mergeProblemSummary(currentDraft.problemSummary, transcript),
      isEmergency: detectedEmergency || currentDraft.isEmergency,
    );

    final missingAny = !merged.isComplete;
    return VoiceAiParseResult(
      intent: 'provide_info',
      draft: merged,
      needsClarification: missingAny,
      replyMessage: missingAny
          ? _buildClarificationReply(lang, merged, false)
          : (lang == VoiceLang.en
              ? 'Got it! Searching for nearby ${merged.category} providers...'
              : 'বুঝেছি! আপনার কাছাকাছি ${merged.category} সার্ভিস প্রোভাইডার খুঁজছি...'),
      usedGemini: false,
    );
  }

  // -------------------- HELPER EXTRACTORS --------------------

  String _buildClarificationReply(VoiceLang lang, VoiceBookingDraft draft, bool completelyUnclear) {
    final missingEn = <String>[];
    final missingBn = <String>[];
    if (!draft.hasCategory) {
      missingEn.add('which service you need (e.g., AC repair, plumbing)');
      missingBn.add('কোন সার্ভিসটি প্রয়োজন (যেমন: এসি রিপেয়ার, প্লাম্বিং)');
    }
    if (!draft.hasLocation) {
      missingEn.add('your location or address');
      missingBn.add('আপনার লোকেশন বা ঠিকানা');
    }
    if (!draft.hasBudget) {
      missingEn.add('your budget in Taka');
      missingBn.add('আপনার বাজেট (টাকায়)');
    }

    if (completelyUnclear) {
      if (lang == VoiceLang.en) {
        return "Sorry, I couldn't understand clearly. Could you please repeat and mention ${missingEn.join(', ')}?";
      }
      return 'দুঃখিত, আমি পরিষ্কারভাবে বুঝতে পারিনি। দয়া করে আবার বলুন — ${missingBn.join(', ')} উল্লেখ করবেন।';
    }

    if (lang == VoiceLang.en) {
      return 'Thanks! Could you also tell me ${missingEn.join(' and ')}?';
    }
    return 'ধন্যবাদ! অনুগ্রহ করে আরও জানাবেন: ${missingBn.join(' এবং ')}।';
  }

  static String _normalizeBanglaDigits(String input) {
    const bn = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
    var out = input;
    for (int i = 0; i < bn.length; i++) {
      out = out.replaceAll(bn[i], i.toString());
    }
    return out;
  }

  static bool _matchesKeyword(String text, String keyword) {
    final isAscii = RegExp(r'^[\x00-\x7F]+$').hasMatch(keyword);
    if (isAscii && keyword.length <= 5) {
      return RegExp('(^|[^a-z0-9])${RegExp.escape(keyword)}([^a-z0-9]|\$)').hasMatch(text);
    }
    return text.contains(keyword);
  }

  static bool _isAffirmative(String text) {
    const words = [
      'yes', 'yeah', 'yep', 'ok', 'okay', 'sure', 'confirm', 'proceed', 'book',
      'go ahead', 'do it', 'fine', 'agree', 'assign',
      'হ্যাঁ', 'হ্যা', 'জি', 'জ্বি', 'জ্বী', 'ঠিক আছে', 'কনফার্ম', 'নিশ্চিত',
      'বুক', 'করুন', 'রাজি', 'হবে', 'চলবে', 'ওকে', 'hae', 'ha', 'ji', 'thik ase',
    ];
    return words.any((w) => _matchesKeyword(text, w));
  }

  static bool _isNegative(String text) {
    const words = [
      'no', 'nope', 'cancel', 'stop', 'never mind', "don't", 'decline', 'reject',
      'না', 'বাতিল', 'দরকার নেই', 'লাগবে না', 'করবো না', 'বাদ দিন', 'na', 'batil',
    ];
    return words.any((w) => _matchesKeyword(text, w));
  }

  static bool _wantsCurrentLocation(String text) {
    const phrases = [
      'current location', 'my location', 'right here', 'near me', 'nearby', 'gps',
      'বর্তমান লোকেশন', 'বর্তমান ঠিকানা', 'আমার লোকেশন', 'আমার অবস্থান',
      'আমার ঠিকানা', 'এখানে', 'কাছাকাছি', 'amar location', 'ekhane',
    ];
    return phrases.any((p) => _matchesKeyword(text, p));
  }

  static bool _isEmergencyText(String text) {
    const words = [
      'urgent', 'emergency', 'asap', 'right now', 'immediately',
      'জরুরি', 'জরুরী', 'এখনই', 'তাড়াতাড়ি', 'আজকেই', 'joruri', 'ekhoni',
    ];
    return words.any(text.contains);
  }

  static double? _extractBudget(String text) {
    // Handle common Bangla spoken words for numbers
    if (text.contains('পাঁচশ') || text.contains('পাচশ') || text.contains('five hundred')) return 500;
    if (text.contains('ছয়শ') || text.contains('six hundred')) return 600;
    if (text.contains('সাতশ') || text.contains('seven hundred')) return 700;
    if (text.contains('আটশ') || text.contains('eight hundred')) return 800;
    if (text.contains('নয়শ') || text.contains('nine hundred')) return 900;
    if (text.contains('দেড় হাজার') || text.contains('fifteen hundred')) return 1500;
    if (text.contains('দুই হাজার') || text.contains('two thousand')) return 2000;
    if (text.contains('এক হাজার') || text.contains('one thousand') || text.contains('হাজার')) {
      final thousandMatch = RegExp(r'(\d+(?:\.\d+)?)\s*(?:হাজার|thousand|k\b)').firstMatch(text);
      if (thousandMatch != null) {
        final mult = double.tryParse(thousandMatch.group(1)!) ?? 1;
        return mult * 1000;
      }
      return 1000;
    }

    // Match explicit k notation e.g. 1k, 1.5k
    final kMatch = RegExp(r'(\d+(?:\.\d+)?)\s*k\b').firstMatch(text);
    if (kMatch != null) {
      final v = double.tryParse(kMatch.group(1)!);
      if (v != null && v > 0 && v < 100) return v * 1000;
    }

    // Match explicit currency/budget expressions first: "500 taka", "tk 1000", "budget 800", "৳600"
    final currencyRegex = RegExp(
      r'(?:budget|বাজেট|tk|taka|bdt|৳|টাকা)\s*[:=]?\s*(\d[\d,]*)|(\d[\d,]*)\s*(?:tk|taka|bdt|৳|টাকা)',
    );
    final currMatch = currencyRegex.firstMatch(text);
    if (currMatch != null) {
      final raw = (currMatch.group(1) ?? currMatch.group(2) ?? '').replaceAll(',', '');
      final val = double.tryParse(raw);
      if (val != null && val >= 50) return val;
    }

    // Otherwise look for a reasonable BDT amount (>= 100, avoiding street/sector numbers like "Mirpur 10", "Road 27")
    final strippedAddresses = text.replaceAll(
      RegExp(r'(?:road|rd|house|block|sector|mirpur|dhanmondi|uttara|রোড|হাউস|সেক্টর|মিরপুর|ধানমন্ডি|উত্তরা)\s*\d+'),
      '',
    );
    final nums = RegExp(r'\b(\d[\d,]*)\b').allMatches(strippedAddresses);
    for (final m in nums) {
      final val = double.tryParse((m.group(1) ?? '').replaceAll(',', ''));
      if (val != null && val >= 100 && val <= 100000) {
        return val;
      }
    }
    return null;
  }

  static String? _extractCategory(String text, List<String> availableCategories) {
    // 1. Direct match against live categories in Firestore
    for (final cat in availableCategories) {
      final lowerCat = cat.toLowerCase();
      if (text.contains(lowerCat)) return cat;
      final firstWord = lowerCat.split(RegExp(r'\s+')).first;
      if (firstWord.length >= 3 && text.contains(firstWord)) return cat;
    }

    // 2. Bilingual English + Bangla + Banglish synonym table
    const synonymMap = <String, List<String>>{
      'ac': [
        'ac', 'a/c', 'air condition', 'aircon', 'cooling', 'cooler', 'split ac',
        'এসি', 'এয়ার কন্ডিশন', 'কুলিং', 'এসি সার্ভিস', 'এসি রিপেয়ার', 'এসি ঠিক',
      ],
      'plumb': [
        'plumb', 'pipe', 'tap', 'leak', 'water', 'sink', 'toilet', 'commode', 'basin', 'bathroom',
        'প্লাম্ব', 'পানির কল', 'পাইপ', 'বেসিন', 'টয়লেট', 'কল নষ্ট', 'পানি লিক', 'মিস্ত্রি', 'kol nosto',
      ],
      'electr': [
        'electric', 'wiring', 'fan', 'light', 'switch', 'socket', 'ips', 'short circuit', 'no current', 'power cut', 'voltage',
        'ইলেকট্র', 'বিদ্যুৎ', 'ফ্যান', 'লাইট', 'সুইচ', 'আইপিএস', 'কারেন্ট', 'ওয়্যারিং', 'fan nosto',
      ],
      'clean': [
        'clean', 'maid', 'wash', 'sofa', 'carpet', 'housekeep', 'deep clean', 'tank clean',
        'ক্লিন', 'পরিষ্কার', 'সাফ', 'ধোয়া', 'বাসা পরিষ্কার', 'সোফা', 'ট্যাংক', 'porishkar',
      ],
      'appliance': [
        'fridge', 'refrigerator', 'washing machine', 'oven', 'microwave', 'tv', 'geyser', 'appliance',
        'ফ্রিজ', 'ওয়াশিং মেশিন', 'ওভেন', 'টিভি', 'গিজার', 'অ্যাপ্লায়েন্স',
      ],
      'paint': [
        'paint', 'wall', 'color', 'colour', 'রং', 'পেইন্ট', 'দেয়াল', 'রঙ',
      ],
      'carpent': [
        'carpent', 'wood', 'furniture', 'door', 'lock', 'cabinet', 'table', 'bed',
        'কাঠ', 'ফার্নিচার', 'দরজা', 'তালা', 'কার্পেন্ট', 'মিস্ত্রি',
      ],
      'pest': [
        'pest', 'cockroach', 'termite', 'bug', 'mosquito', 'তেলাপোকা', 'ছারপোকা', 'পোকা', 'পেস্ট',
      ],
      'shift': [
        'shift', 'moving', 'mover', 'pack', 'truck', 'বাসা বদল', 'শিফটিং', 'মুভিং',
      ],
      'cctv': [
        'cctv', 'camera', 'security', 'সিসিটিভি', 'ক্যামেরা',
      ],
    };

    for (final entry in synonymMap.entries) {
      if (entry.value.any((kw) => _matchesKeyword(text, kw))) {
        // Match back to an actual category name in Firestore if available
        for (final cat in availableCategories) {
          if (cat.toLowerCase().contains(entry.key)) return cat;
        }
        // Nice readable fallback name if Firestore categories list is empty
        switch (entry.key) {
          case 'ac':
            return 'AC Repair';
          case 'plumb':
            return 'Plumbing';
          case 'electr':
            return 'Electrical';
          case 'clean':
            return 'Cleaning';
          case 'appliance':
            return 'Appliance Repair';
          case 'paint':
            return 'Painting';
          case 'carpent':
            return 'Carpentry';
          case 'pest':
            return 'Pest Control';
          case 'shift':
            return 'Home Shifting';
          case 'cctv':
            return 'CCTV & Security';
        }
      }
    }
    return null;
  }

  /// Returns (locationText, city, area) if a Bangladesh place/address is detected.
  static (String, String, String)? _extractLocation(String raw, String lower) {
    const bdAreas = <String, (String area, String city)>{
      // Dhaka areas (EN + BN)
      'mirpur': ('Mirpur', 'Dhaka'),
      'মিরপুর': ('Mirpur', 'Dhaka'),
      'dhanmondi': ('Dhanmondi', 'Dhaka'),
      'ধানমন্ডি': ('Dhanmondi', 'Dhaka'),
      'gulshan': ('Gulshan', 'Dhaka'),
      'গুলশান': ('Gulshan', 'Dhaka'),
      'banani': ('Banani', 'Dhaka'),
      'বনানী': ('Banani', 'Dhaka'),
      'uttara': ('Uttara', 'Dhaka'),
      'উত্তরা': ('Uttara', 'Dhaka'),
      'mohammadpur': ('Mohammadpur', 'Dhaka'),
      'মোহাম্মদপুর': ('Mohammadpur', 'Dhaka'),
      'badda': ('Badda', 'Dhaka'),
      'বাড্ডা': ('Badda', 'Dhaka'),
      'bashundhara': ('Bashundhara', 'Dhaka'),
      'বসুন্ধরা': ('Bashundhara', 'Dhaka'),
      'motijheel': ('Motijheel', 'Dhaka'),
      'মতিঝিল': ('Motijheel', 'Dhaka'),
      'farmgate': ('Farmgate', 'Dhaka'),
      'ফার্মগেট': ('Farmgate', 'Dhaka'),
      'rampura': ('Rampura', 'Dhaka'),
      'রামপুরা': ('Rampura', 'Dhaka'),
      'khilgaon': ('Khilgaon', 'Dhaka'),
      'খিলগাঁও': ('Khilgaon', 'Dhaka'),
      'banasree': ('Banasree', 'Dhaka'),
      'বনশ্রী': ('Banasree', 'Dhaka'),
      'jatrabari': ('Jatrabari', 'Dhaka'),
      'যাত্রাবাড়ী': ('Jatrabari', 'Dhaka'),
      'lalmatia': ('Lalmatia', 'Dhaka'),
      'লালমাটিয়া': ('Lalmatia', 'Dhaka'),
      'shyamoli': ('Shyamoli', 'Dhaka'),
      'শ্যামলী': ('Shyamoli', 'Dhaka'),
      'tejgaon': ('Tejgaon', 'Dhaka'),
      'তেজগাঁও': ('Tejgaon', 'Dhaka'),
      'baridhara': ('Baridhara', 'Dhaka'),
      'বারিধারা': ('Baridhara', 'Dhaka'),
      'niketan': ('Niketan', 'Dhaka'),
      'নিকেতন': ('Niketan', 'Dhaka'),
      'moghbazar': ('Moghbazar', 'Dhaka'),
      'মগবাজার': ('Moghbazar', 'Dhaka'),
      'malibagh': ('Malibagh', 'Dhaka'),
      'মালিবাগ': ('Malibagh', 'Dhaka'),
      'wari': ('Wari', 'Dhaka'),
      'ওয়ারী': ('Wari', 'Dhaka'),
      'old dhaka': ('Old Dhaka', 'Dhaka'),
      'পুরান ঢাকা': ('Old Dhaka', 'Dhaka'),
      'savar': ('Savar', 'Dhaka'),
      'সাভার': ('Savar', 'Dhaka'),
      'gazipur': ('Gazipur', 'Gazipur'),
      'গাজীপুর': ('Gazipur', 'Gazipur'),
      'narayanganj': ('Narayanganj', 'Narayanganj'),
      'নারায়ণগঞ্জ': ('Narayanganj', 'Narayanganj'),
      // Major cities
      'dhaka': ('Dhaka', 'Dhaka'),
      'ঢাকা': ('Dhaka', 'Dhaka'),
      'chittagong': ('Chattogram', 'Chattogram'),
      'chattogram': ('Chattogram', 'Chattogram'),
      'চট্টগ্রাম': ('Chattogram', 'Chattogram'),
      'sylhet': ('Sylhet', 'Sylhet'),
      'সিলেট': ('Sylhet', 'Sylhet'),
      'rajshahi': ('Rajshahi', 'Rajshahi'),
      'রাজশাহী': ('Rajshahi', 'Rajshahi'),
      'khulna': ('Khulna', 'Khulna'),
      'খুলনা': ('Khulna', 'Khulna'),
      'barishal': ('Barishal', 'Barishal'),
      'বরিশাল': ('Barishal', 'Barishal'),
      'rangpur': ('Rangpur', 'Rangpur'),
      'রংপুর': ('Rangpur', 'Rangpur'),
      'comilla': ('Cumilla', 'Cumilla'),
      'cumilla': ('Cumilla', 'Cumilla'),
      'কুমিল্লা': ('Cumilla', 'Cumilla'),
    };

    for (final entry in bdAreas.entries) {
      if (lower.contains(entry.key)) {
        // Capture optional sector/number right after the area name (e.g. "Mirpur 10", "Dhanmondi 27", "Uttara sector 7")
        final detailMatch = RegExp(
          '${RegExp.escape(entry.key)}(?:\\s+(?:sector|road|block|সেক্টর|রোড|ব্লক)?\\s*\\d+[a-z]?)?',
          caseSensitive: false,
        ).firstMatch(lower);
        final numSuffix = detailMatch == null
            ? ''
            : RegExp(r'\d+[a-z]?').firstMatch(detailMatch.group(0)!)?.group(0) ?? '';
        final areaLabel = numSuffix.isNotEmpty
            ? '${entry.value.$1} $numSuffix'
            : entry.value.$1;
        final fullLabel = areaLabel == entry.value.$2
            ? areaLabel
            : '$areaLabel, ${entry.value.$2}';
        return (fullLabel, entry.value.$2, areaLabel);
      }
    }

    // Generic address pattern: "in <place>", "at <place>", "house/road ..."
    final enLocMatch = RegExp(r'(?:in|at|near|address is|location is)\s+([a-z0-9,\s-]{3,40})').firstMatch(lower);
    if (enLocMatch != null) {
      var place = enLocMatch.group(1)!.trim();
      place = place.split(RegExp(r'\b(?:budget|for|taka|tk|my|need|want|price|under)\b')).first.trim();
      if (place.length >= 3) {
        return (_titleCase(place), 'Dhaka', _titleCase(place));
      }
    }

    if (lower.contains('house') || lower.contains('road') || lower.contains('বাসা') || lower.contains('রোড')) {
      return (raw.trim(), 'Dhaka', raw.trim());
    }

    return null;
  }

  static String _mergeProblemSummary(String? existing, String latest) {
    if (existing == null || existing.isEmpty) return latest.trim();
    if (existing.toLowerCase().contains(latest.trim().toLowerCase())) return existing;
    return '$existing. ${latest.trim()}';
  }

  static String _stripMarkdownJson(String text) {
    var trimmed = text.trim();
    if (trimmed.startsWith('```')) {
      trimmed = trimmed.replaceFirst(RegExp(r'^```(?:json)?\s*'), '');
      trimmed = trimmed.replaceFirst(RegExp(r'\s*```$'), '');
    }
    return trimmed.trim();
  }

  static String? _nonEmptyOrNull(dynamic val) {
    if (val == null) return null;
    final s = val.toString().trim();
    return s.isEmpty || s.toLowerCase() == 'null' ? null : s;
  }

  static double? _parsePositiveNum(dynamic val) {
    if (val == null) return null;
    if (val is num) return val > 0 ? val.toDouble() : null;
    final parsed = double.tryParse(val.toString().replaceAll(',', '').trim());
    return (parsed != null && parsed > 0) ? parsed : null;
  }

  static String _titleCase(String s) {
    return s
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }
}
