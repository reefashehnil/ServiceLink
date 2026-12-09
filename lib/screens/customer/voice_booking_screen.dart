import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../../core/config/ai_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/fx.dart';
import '../../services/auth_service.dart';
import '../../services/booking_service.dart';
import '../../services/location_service.dart';
import '../../services/provider_matcher_service.dart';
import '../../services/voice_ai_service.dart';
import '../../services/voice_tts_service.dart';
import '../auth/login_screen.dart';
import 'customer_bookings_screen.dart';

class _VoiceMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;

  _VoiceMessage({
    required this.text,
    required this.isUser,
  }) : timestamp = DateTime.now();
}

/// Bilingual (English & Bangla) Voice-Activated AI Booking Assistant for Customers.
/// Handles unstructured speech, clarification, nearby provider matching,
/// budget mismatch confirmation, and final automatic provider assignment.
class VoiceBookingScreen extends StatefulWidget {
  const VoiceBookingScreen({super.key});

  @override
  State<VoiceBookingScreen> createState() => _VoiceBookingScreenState();
}

class _VoiceBookingScreenState extends State<VoiceBookingScreen>
    with SingleTickerProviderStateMixin {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final VoiceTtsService _ttsService = VoiceTtsService();
  final VoiceAiService _aiService = VoiceAiService();
  final ProviderMatcherService _matcherService = ProviderMatcherService();
  final BookingService _bookingService = BookingService();
  final AuthService _authService = AuthService();

  final ScrollController _scrollCtrl = ScrollController();
  final TextEditingController _textCtrl = TextEditingController();

  late final AnimationController _micPulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  VoiceLang _lang = VoiceLang.en;
  VoiceFlowStage _stage = VoiceFlowStage.gathering;
  VoiceBookingDraft _draft = const VoiceBookingDraft();
  ProviderMatchResult? _matchResult;

  final List<_VoiceMessage> _messages = [];
  List<String> _availableCategories = [];

  bool _speechReady = false;
  bool _isListening = false;
  bool _isProcessing = false;
  bool _isBooking = false;
  bool _ttsEnabled = true;
  bool _showKeyboardInput = false;
  bool _usedGeminiOnce = AiConfig.hasGeminiKey;

  String _liveTranscript = '';
  String? _createdBookingId;
  bool _submittedCurrentSession = false;

  @override
  void initState() {
    super.initState();
    _initServices();
    _addWelcomeMessage();
  }

  Future<void> _initServices() async {
    _availableCategories = await _matcherService.fetchAvailableCategories();
    await _initTts();
    try {
      _speechReady = await _speech.initialize(
        onStatus: _onSpeechStatus,
        onError: (err) {
          if (!mounted) return;
          setState(() => _isListening = false);
          _micPulseCtrl.stop();
          _micPulseCtrl.reset();
        },
      );
    } catch (_) {
      _speechReady = false;
    }
    if (mounted) setState(() {});
  }

  Future<void> _initTts() async {
    await _ttsService.init();
    await _ttsService.setPreferredLanguage(_lang);
  }

  @override
  void dispose() {
    _speech.stop();
    _ttsService.dispose();
    _micPulseCtrl.dispose();
    _scrollCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  void _addWelcomeMessage() {
    final welcome = _lang == VoiceLang.en
        ? 'Hi! Tap the mic and tell me what service you need, your location, and your budget in Taka.\nExample: "I need AC servicing in Mirpur 10, budget 800 taka."'
        : 'হ্যালো! মাইক বাটনে ট্যাপ করে বলুন আপনার কোন সার্ভিস লাগবে, আপনার ঠিকানা এবং বাজেট (টাকায়)।\nযেমন: "মিরপুর ১০ এ এসি সার্ভিসিং লাগবে, বাজেট ৮০০ টাকা।"';
    _messages.add(_VoiceMessage(text: welcome, isUser: false));
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _speak(String text) async {
    if (!_ttsEnabled || text.trim().isEmpty) return;
    await _ttsService.speak(text, lang: _lang);
  }

  void _switchLanguage(VoiceLang newLang) async {
    if (_lang == newLang) return;
    HapticFeedback.selectionClick();
    if (_isListening) await _stopListening(submitIfAvailable: false);
    await _ttsService.stop();

    setState(() {
      _lang = newLang;
      if (_messages.length == 1 && !_messages.first.isUser) {
        _messages.clear();
        _addWelcomeMessage();
      }
    });

    await _ttsService.setPreferredLanguage(newLang);
  }

  void _resetConversation() async {
    HapticFeedback.selectionClick();
    if (_isListening) await _stopListening(submitIfAvailable: false);
    await _ttsService.stop();
    setState(() {
      _stage = VoiceFlowStage.gathering;
      _draft = const VoiceBookingDraft();
      _matchResult = null;
      _createdBookingId = null;
      _liveTranscript = '';
      _isProcessing = false;
      _isBooking = false;
      _messages.clear();
      _addWelcomeMessage();
    });
  }

  // -------------------- MICROPHONE & SPEECH RECOGNITION --------------------

  void _onSpeechStatus(String status) {
    if (!mounted) return;
    if (status == 'done' || status == 'notListening') {
      final pending = _liveTranscript.trim();
      setState(() => _isListening = false);
      _micPulseCtrl.stop();
      _micPulseCtrl.reset();
      if (pending.isNotEmpty && !_submittedCurrentSession && !_isProcessing) {
        _submittedCurrentSession = true;
        _handleUserUtterance(pending);
      }
    }
  }

  Future<void> _toggleListening() async {
    if (_isProcessing || _isBooking || _stage == VoiceFlowStage.completed) return;

    if (_isListening) {
      await _stopListening(submitIfAvailable: true);
      return;
    }

    HapticFeedback.mediumImpact();
    await _ttsService.stop();

    if (!_speechReady) {
      try {
        _speechReady = await _speech.initialize(
          onStatus: _onSpeechStatus,
          onError: (_) {
            if (mounted) {
              setState(() => _isListening = false);
              _micPulseCtrl.stop();
              _micPulseCtrl.reset();
            }
          },
        );
      } catch (_) {
        _speechReady = false;
      }
    }

    if (!_speechReady) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _lang == VoiceLang.en
                ? 'Microphone/Speech recognition is not available. You can type your request below.'
                : 'মাইক্রোফোন বা স্পিচ রিকগনিশন পাওয়া যাচ্ছে না। আপনি নিচে লিখে অনুরোধ পাঠাতে পারেন।',
          ),
          backgroundColor: AppColors.error,
        ),
      );
      setState(() => _showKeyboardInput = true);
      return;
    }

    // Pick best matching locale on device (prefer bn_BD for Bangla, en_US for English)
    String? chosenLocaleId = _lang.speechLocale;
    try {
      final locales = await _speech.locales();
      if (locales.isNotEmpty) {
        final prefix = _lang == VoiceLang.en ? 'en' : 'bn';
        final exact = locales.where((l) => l.localeId.toLowerCase() == chosenLocaleId!.toLowerCase());
        if (exact.isNotEmpty) {
          chosenLocaleId = exact.first.localeId;
        } else {
          final partial = locales.where((l) => l.localeId.toLowerCase().startsWith(prefix));
          if (partial.isNotEmpty) {
            chosenLocaleId = partial.first.localeId;
          }
        }
      }
    } catch (_) {}

    _submittedCurrentSession = false;
    setState(() {
      _isListening = true;
      _liveTranscript = '';
    });
    _micPulseCtrl.repeat();

    try {
      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(
          localeId: chosenLocaleId,
          listenFor: const Duration(seconds: 25),
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
          cancelOnError: true,
          listenMode: stt.ListenMode.dictation,
        ),
        onResult: (result) {
          if (!mounted) return;
          setState(() => _liveTranscript = result.recognizedWords);
          if (result.finalResult && result.recognizedWords.trim().isNotEmpty && !_submittedCurrentSession) {
            _submittedCurrentSession = true;
            _stopListening(submitIfAvailable: false);
            _handleUserUtterance(result.recognizedWords.trim());
          }
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isListening = false);
      _micPulseCtrl.stop();
      _micPulseCtrl.reset();
    }
  }

  Future<void> _stopListening({required bool submitIfAvailable}) async {
    final pending = _liveTranscript.trim();
    try {
      await _speech.stop();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _isListening = false);
    _micPulseCtrl.stop();
    _micPulseCtrl.reset();

    if (submitIfAvailable && pending.isNotEmpty && !_submittedCurrentSession) {
      _submittedCurrentSession = true;
      await _handleUserUtterance(pending);
    }
  }

  void _submitTypedText() {
    final text = _textCtrl.text.trim();
    if (text.isEmpty || _isProcessing || _isBooking) return;
    _textCtrl.clear();
    _handleUserUtterance(text);
  }

  // -------------------- CORE AI & MATCHING ORCHESTRATOR --------------------

  Future<void> _handleUserUtterance(String utterance) async {
    if (utterance.trim().isEmpty) return;

    setState(() {
      _liveTranscript = '';
      _isProcessing = true;
      _messages.add(_VoiceMessage(text: utterance, isUser: true));
    });
    _scrollToBottom();

    try {
      final aiRes = await _aiService.processUtterance(
        transcript: utterance,
        lang: _lang,
        stage: _stage,
        currentDraft: _draft,
        availableCategories: _availableCategories,
      );

      if (!mounted) return;
      if (aiRes.usedGemini) _usedGeminiOnce = true;

      // Case A: Budget Mismatch stage — customer said Yes / No / New budget
      if (_stage == VoiceFlowStage.budgetMismatch) {
        if (aiRes.intent == 'confirm' && _matchResult?.bestProvider != null) {
          await _moveToFinalConfirmation(_matchResult!, overBudgetAccepted: true);
          return;
        }
        if (aiRes.intent == 'reject') {
          _addAiMessageAndSpeak(aiRes.replyMessage);
          setState(() {
            _stage = VoiceFlowStage.gathering;
            _matchResult = null;
            _draft = const VoiceBookingDraft();
            _isProcessing = false;
          });
          return;
        }
        if (aiRes.intent == 'provide_info' && aiRes.draft.hasBudget) {
          setState(() => _draft = aiRes.draft);
          await _searchAndEvaluateProviders();
          return;
        }
        // Clarification if unclear
        _addAiMessageAndSpeak(aiRes.replyMessage);
        setState(() => _isProcessing = false);
        return;
      }

      // Case B: Final Confirmation stage — customer said Yes / No
      if (_stage == VoiceFlowStage.confirming) {
        if (aiRes.intent == 'confirm' && _matchResult?.bestProvider != null) {
          setState(() => _isProcessing = false);
          await _confirmAndCreateBooking();
          return;
        }
        if (aiRes.intent == 'reject') {
          _addAiMessageAndSpeak(aiRes.replyMessage);
          setState(() {
            _stage = VoiceFlowStage.gathering;
            _matchResult = null;
            _draft = const VoiceBookingDraft();
            _isProcessing = false;
          });
          return;
        }
        // Unclear answer during confirmation
        _addAiMessageAndSpeak(aiRes.replyMessage);
        setState(() => _isProcessing = false);
        return;
      }

      // Case C: Gathering stage
      setState(() => _draft = aiRes.draft);

      if (aiRes.needsClarification || !_draft.isComplete) {
        _addAiMessageAndSpeak(aiRes.replyMessage);
        setState(() => _isProcessing = false);
        return;
      }

      // All required fields understood -> search Firestore for nearby matching providers!
      await _searchAndEvaluateProviders();
    } catch (e) {
      if (!mounted) return;
      _addAiMessageAndSpeak(
        _lang == VoiceLang.en
            ? 'Something went wrong while processing your request. Please try speaking again.'
            : 'অনুরোধটি প্রসেস করতে সমস্যা হয়েছে। অনুগ্রহ করে আবার চেষ্টা করুন।',
      );
      setState(() => _isProcessing = false);
    }
  }

  Future<void> _searchAndEvaluateProviders() async {
    final result = await _matcherService.findBestProvider(_draft);
    if (!mounted) return;

    // Update draft with resolved address/city/area
    setState(() {
      _matchResult = result;
      _draft = _draft.copyWith(
        locationText: result.resolvedAddress,
        city: result.resolvedCity,
        area: result.resolvedArea,
      );
    });

    if (result.status == ProviderMatchStatus.noProviderFound || result.bestProvider == null) {
      final msg = _lang == VoiceLang.en
          ? 'Sorry, no providers are currently available for "${_draft.category}". Would you like to request a different service?'
          : 'দুঃখিত, "${_draft.category}" সার্ভিসের জন্য এই মুহূর্তে কোনো প্রোভাইডার পাওয়া যায়নি। আপনি কি অন্য কোনো সার্ভিস খুঁজতে চান?';
      _addAiMessageAndSpeak(msg);
      setState(() {
        _stage = VoiceFlowStage.gathering;
        _draft = VoiceBookingDraft(
          locationText: _draft.locationText,
          city: _draft.city,
          area: _draft.area,
          useCurrentLocation: _draft.useCurrentLocation,
          budget: _draft.budget,
        );
        _isProcessing = false;
      });
      return;
    }

    final provider = result.bestProvider!;
    final distStr = LocationService.formatDistance(provider.distanceMeters);

    // Scenario 2: Budget Mismatch
    if (result.status == ProviderMatchStatus.budgetMismatch) {
      final msg = _lang == VoiceLang.en
          ? 'I found ${provider.name} ($distStr away) for ${provider.matchedCategory}, but their service charge is ৳${provider.startingPrice.toInt()}, which exceeds your ৳${result.customerBudget.toInt()} budget. Would you still like to proceed?'
          : 'আপনার কাছে ${provider.name} ($distStr দূরে) ${provider.matchedCategory} সার্ভিসের জন্য পাওয়া গেছে, তবে তাদের চার্জ ৳${provider.startingPrice.toInt()} — যা আপনার ৳${result.customerBudget.toInt()} বাজেটের চেয়ে বেশি। আপনি কি তবুও বুক করতে চান?';
      setState(() {
        _stage = VoiceFlowStage.budgetMismatch;
        _isProcessing = false;
      });
      _addAiMessageAndSpeak(msg);
      return;
    }

    // Scenario 3: Within Budget -> Final Confirmation
    await _moveToFinalConfirmation(result, overBudgetAccepted: false);
  }

  Future<void> _moveToFinalConfirmation(
    ProviderMatchResult result, {
    required bool overBudgetAccepted,
  }) async {
    final provider = result.bestProvider!;
    final distStr = LocationService.formatDistance(provider.distanceMeters);
    final budgetText = overBudgetAccepted
        ? '৳${provider.startingPrice.toInt()} (${_lang == VoiceLang.en ? "updated from" : "পূর্বের বাজেট"} ৳${result.customerBudget.toInt()})'
        : '৳${provider.startingPrice.toInt()}';

    final msg = _lang == VoiceLang.en
        ? 'Please confirm your booking:\n• Service: ${provider.matchedCategory}\n• Provider: ${provider.name} ($distStr away)\n• Location: ${result.resolvedAddress}\n• Charge: $budgetText\nSay "Yes" or tap Confirm to assign.'
        : 'অনুগ্রহ করে আপনার বুকিংটি নিশ্চিত করুন:\n• সার্ভিস: ${provider.matchedCategory}\n• প্রোভাইডার: ${provider.name} ($distStr দূরে)\n• ঠিকানা: ${result.resolvedAddress}\n• চার্জ: $budgetText\nঅ্যাসাইন করতে "হ্যাঁ" বলুন অথবা কনফার্ম বাটনে ট্যাপ করুন।';

    setState(() {
      _stage = VoiceFlowStage.confirming;
      _isProcessing = false;
    });
    _addAiMessageAndSpeak(msg);
  }

  Future<void> _confirmAndCreateBooking() async {
    final match = _matchResult;
    final provider = match?.bestProvider;
    if (match == null || provider == null || _isBooking) return;

    final user = _authService.currentUser;
    if (user == null) {
      _showLoginRequiredDialog();
      return;
    }

    setState(() => _isBooking = true);

    try {
      // Auto-load customer name and phone from Firestore users collection
      String customerName = user.email ?? 'Customer';
      String customerPhone = '';
      try {
        final userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (userDoc.exists) {
          final data = userDoc.data()!;
          if ((data['name'] ?? '').toString().trim().isNotEmpty) {
            customerName = data['name'].toString().trim();
          }
          customerPhone = (data['phone'] ?? '').toString().trim();
        }
      } catch (_) {}

      final now = DateTime.now();
      final dateStr = '${now.day}/${now.month}/${now.year}';
      final timeSlot = _pickNextTimeSlot(now);

      final bookingId = await _bookingService.createBooking(
        customerId: user.uid,
        customerName: customerName,
        customerPhone: customerPhone,
        providerId: provider.providerId,
        providerName: provider.name,
        category: provider.matchedCategory,
        serviceDate: dateStr,
        timeSlot: timeSlot,
        address: match.resolvedAddress,
        city: match.resolvedCity,
        area: match.resolvedArea,
        problemDescription: _draft.problemSummary ??
            'Voice booking for ${provider.matchedCategory} (Budget: ৳${match.customerBudget.toInt()})',
        isEmergency: _draft.isEmergency,
        totalPrice: provider.startingPrice,
      );

      if (!mounted) return;
      HapticFeedback.heavyImpact();

      final successMsg = _lang == VoiceLang.en
          ? 'Booking confirmed! ${provider.name} has been assigned to your request (ID: ${bookingId.substring(0, 8).toUpperCase()}).'
          : 'বুকিং সম্পন্ন হয়েছে! ${provider.name}-কে আপনার সার্ভিসের জন্য অ্যাসাইন করা হয়েছে (আইডি: ${bookingId.substring(0, 8).toUpperCase()})।';

      setState(() {
        _createdBookingId = bookingId;
        _stage = VoiceFlowStage.completed;
        _isBooking = false;
      });
      _addAiMessageAndSpeak(successMsg);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBooking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to create booking: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  String _pickNextTimeSlot(DateTime now) {
    final h = now.hour;
    if (h < 10) return 'Morning (09:00 AM - 10:30 AM)';
    if (h < 12) return 'Morning (10:30 AM - 12:00 PM)';
    if (h < 14) return 'Afternoon (01:00 PM - 02:30 PM)';
    if (h < 16) return 'Afternoon (02:30 PM - 04:00 PM)';
    if (h < 18) return 'Evening (05:00 PM - 06:30 PM)';
    return 'Evening (06:30 PM - 08:00 PM)';
  }

  void _addAiMessageAndSpeak(String msg) {
    setState(() {
      _messages.add(_VoiceMessage(text: msg, isUser: false));
    });
    _scrollToBottom();
    _speak(msg);
  }

  void _showLoginRequiredDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          _lang == VoiceLang.en ? 'Login Required' : 'লগইন প্রয়োজন',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          _lang == VoiceLang.en
              ? 'Please login or register to confirm and assign this service provider.'
              : 'প্রোভাইডার কনফার্ম ও অ্যাসাইন করতে অনুগ্রহ করে লগইন বা রেজিস্টার করুন।',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_lang == VoiceLang.en ? 'Cancel' : 'বাতিল'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text(_lang == VoiceLang.en ? 'Login / Register' : 'লগইন করুন'),
          ),
        ],
      ),
    );
  }

  // -------------------- UI BUILD --------------------

  @override
  Widget build(BuildContext context) {
    final isEn = _lang == VoiceLang.en;

    return Scaffold(
      backgroundColor: AppColors.bg(context),
      body: Column(
        children: [
          _buildHeader(isEn),
          _buildExtractedChips(isEn),
          Expanded(
            child: ListView(
              controller: _scrollCtrl,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
              children: [
                for (int i = 0; i < _messages.length; i++) _buildChatBubble(_messages[i]),

                if (_messages.length == 1 && _stage == VoiceFlowStage.gathering)
                  _buildExamplePrompts(isEn),

                if (_isProcessing) _buildTypingIndicator(isEn),

                if (_stage == VoiceFlowStage.budgetMismatch && _matchResult?.bestProvider != null)
                  _buildBudgetMismatchCard(isEn),

                if (_stage == VoiceFlowStage.confirming && _matchResult?.bestProvider != null)
                  _buildFinalConfirmationCard(isEn),

                if (_stage == VoiceFlowStage.completed && _createdBookingId != null)
                  _buildSuccessCard(isEn),
              ],
            ),
          ),
          if (_stage != VoiceFlowStage.completed) _buildBottomVoiceDock(isEn),
        ],
      ),
    );
  }

  Widget _buildHeader(bool isEn) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: AppGradients.headerVertical,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: FloatingBubbles()),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 12, 14),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEn ? 'AI Voice Booking' : 'এআই ভয়েস বুকিং',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: AppColors.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                _usedGeminiOnce
                                    ? (isEn ? 'Gemini AI • EN / বাংলা' : 'জেমিনি এআই • বাংলা / EN')
                                    : (isEn ? 'Smart Voice AI • EN / বাংলা' : 'স্মার্ট ভয়েস এআই • বাংলা / EN'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: _ttsEnabled
                        ? (isEn ? 'Mute voice reply' : 'ভয়েস উত্তর বন্ধ করুন')
                        : (isEn ? 'Enable voice reply' : 'ভয়েস উত্তর চালু করুন'),
                    icon: Icon(
                      _ttsEnabled ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                      color: Colors.white,
                      size: 21,
                    ),
                    onPressed: () {
                      setState(() => _ttsEnabled = !_ttsEnabled);
                      if (!_ttsEnabled) _ttsService.stop();
                    },
                  ),
                  IconButton(
                    tooltip: isEn ? 'Start over' : 'নতুন করে শুরু করুন',
                    icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 21),
                    onPressed: _resetConversation,
                  ),
                  _buildLangToggle(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLangToggle() {
    Widget seg(String label, bool active, VoidCallback onTap) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: active ? AppColors.primary : Colors.white,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg('EN', _lang == VoiceLang.en, () => _switchLanguage(VoiceLang.en)),
          seg('বাং', _lang == VoiceLang.bn, () => _switchLanguage(VoiceLang.bn)),
        ],
      ),
    );
  }

  Widget _buildExtractedChips(bool isEn) {
    Widget pill({
      required IconData icon,
      required String label,
      required bool filled,
    }) {
      final isDark = AppColors.isDark(context);
      return AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: filled
              ? (isDark ? AppColors.success.withValues(alpha: 0.18) : const Color(0xFFECFDF5))
              : AppColors.card(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: filled ? AppColors.success : AppColors.borderOf(context),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              filled ? Icons.check_circle_rounded : icon,
              size: 14,
              color: filled ? AppColors.success : AppColors.textSecondaryOf(context),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: filled
                    ? (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF065F46))
                    : AppColors.textSecondaryOf(context),
              ),
            ),
          ],
        ),
      );
    }

    final serviceLabel = _draft.hasCategory
        ? _draft.category!
        : (isEn ? 'Service?' : 'সার্ভিস?');
    final locLabel = _draft.hasLocation
        ? (_draft.locationText ?? (isEn ? 'Current GPS' : 'বর্তমান লোকেশন'))
        : (isEn ? 'Location?' : 'ঠিকানা?');
    final budgetLabel = _draft.hasBudget
        ? '৳${_draft.budget!.toInt()}'
        : (isEn ? 'Budget?' : 'বাজেট?');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            pill(icon: Icons.handyman_outlined, label: serviceLabel, filled: _draft.hasCategory),
            const SizedBox(width: 8),
            pill(icon: Icons.location_on_outlined, label: locLabel, filled: _draft.hasLocation),
            const SizedBox(width: 8),
            pill(icon: Icons.payments_outlined, label: budgetLabel, filled: _draft.hasBudget),
          ],
        ),
      ),
    );
  }

  Widget _buildChatBubble(_VoiceMessage m) {
    return FadeSlideIn(
      duration: const Duration(milliseconds: 260),
      child: Align(
        alignment: m.isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!m.isUser) ...[
              Container(
                width: 30,
                height: 30,
                margin: const EdgeInsets.only(right: 8, bottom: 10),
                decoration: BoxDecoration(
                  gradient: AppGradients.button,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 16),
              ),
            ],
            Flexible(
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: m.isUser ? AppColors.primary : AppColors.card(context),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(m.isUser ? 18 : 4),
                    bottomRight: Radius.circular(m.isUser ? 4 : 18),
                  ),
                  border: m.isUser ? null : Border.all(color: AppColors.borderOf(context)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Text(
                  m.text,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.42,
                    color: m.isUser ? Colors.white : AppColors.textPrimaryOf(context),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExamplePrompts(bool isEn) {
    final samples = isEn
        ? [
            'AC servicing in Mirpur 10, budget 800 taka',
            'Need a plumber at my current location, budget 500 tk',
            'Electrician in Dhanmondi, budget 1000 taka',
          ]
        : [
            'মিরপুর ১০ এ এসি সার্ভিসিং লাগবে, বাজেট ৮০০ টাকা',
            'আমার বর্তমান লোকেশনে প্লাম্বার লাগবে, বাজেট ৫০০ টাকা',
            'ধানমন্ডিতে ইলেকট্রিশিয়ান দরকার, বাজেট ১০০০ টাকা',
          ];

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isEn ? 'Try saying (or tap an example):' : 'এভাবে বলতে পারেন (বা উদাহরণে ট্যাপ করুন):',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: samples.map((s) {
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _handleUserUtterance(s),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.accentTextOf(context).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.accentTextOf(context).withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    '"$s"',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.accentTextOf(context),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildTypingIndicator(bool isEn) {
    return Padding(
      padding: const EdgeInsets.only(left: 38, bottom: 10),
      child: Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
          ),
          const SizedBox(width: 8),
          Text(
            isEn ? 'Understanding & finding providers...' : 'বুঝছি এবং প্রোভাইডার খুঁজছি...',
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildBudgetMismatchCard(bool isEn) {
    final match = _matchResult!;
    final p = match.bestProvider!;
    final distStr = LocationService.formatDistance(p.distanceMeters);

    return FadeSlideIn(
      child: Container(
        margin: const EdgeInsets.only(top: 6, bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFFCD34D), width: 1.4),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: Color(0xFFB45309), size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isEn ? 'Budget Exceeded' : 'বাজেট সামান্য কম পড়েছে',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _infoRow(isEn ? 'Nearby Provider' : 'নিকটস্থ প্রোভাইডার', '${p.name} ($distStr)'),
            _infoRow(isEn ? 'Your Budget' : 'আপনার বাজেট', '৳${match.customerBudget.toInt()}'),
            _infoRow(
              isEn ? 'Provider Charge' : 'প্রোভাইডারের চার্জ',
              '৳${p.startingPrice.toInt()}',
              highlight: true,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _resetConversation,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(isEn ? 'Cancel' : 'বাতিল'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _moveToFinalConfirmation(match, overBudgetAccepted: true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      isEn ? 'Proceed Anyway' : 'তবুও বুক করুন',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFinalConfirmationCard(bool isEn) {
    final match = _matchResult!;
    final p = match.bestProvider!;
    final distStr = LocationService.formatDistance(p.distanceMeters);

    return FadeSlideIn(
      child: Container(
        margin: const EdgeInsets.only(top: 6, bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.45), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.1),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.assignment_turned_in_rounded, color: AppColors.accentTextOf(context), size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isEn ? 'Confirm Booking Summary' : 'বুকিং সারসংক্ষেপ নিশ্চিত করুন',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: AppColors.borderOf(context)),
            const SizedBox(height: 10),
            _infoRow(isEn ? 'Service' : 'সার্ভিস', p.matchedCategory),
            _infoRow(
              isEn ? 'Assigned Provider' : 'প্রোভাইডার',
              '${p.name} ★ ${p.rating.toStringAsFixed(1)} ($distStr)',
            ),
            _infoRow(isEn ? 'Location' : 'ঠিকানা', match.resolvedAddress),
            _infoRow(
              isEn ? 'Estimated Charge' : 'সার্ভিস চার্জ',
              '৳${p.startingPrice.toInt()} (${isEn ? "Cash on Service" : "ক্যাশ অন সার্ভিস"})',
              highlight: true,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isBooking ? null : _resetConversation,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textSecondary,
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(isEn ? 'Start Over' : 'আবার বলুন'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _isBooking ? null : _confirmAndCreateBooking,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: _isBooking
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.check_circle_outline_rounded, size: 18),
                    label: Text(
                      isEn ? 'Confirm & Assign' : 'কনফার্ম করুন',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessCard(bool isEn) {
    final p = _matchResult!.bestProvider!;
    final shortId = _createdBookingId!.substring(0, 8).toUpperCase();

    return FadeSlideIn(
      child: Container(
        margin: const EdgeInsets.only(top: 8, bottom: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.success, width: 1.4),
        ),
        child: Column(
          children: [
            const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 48),
            const SizedBox(height: 10),
            Text(
              isEn ? 'Provider Assigned Successfully!' : 'প্রোভাইডার অ্যাসাইন সম্পন্ন হয়েছে!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Color(0xFF065F46),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isEn
                  ? '${p.name} • Booking ID: $shortId'
                  : '${p.name} • বুকিং আইডি: $shortId',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF047857)),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _resetConversation,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF065F46),
                      side: const BorderSide(color: AppColors.success),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(isEn ? 'Book Another' : 'আরেকটি বুকিং'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(builder: (_) => const CustomerBookingsScreen()),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      isEn ? 'My Bookings' : 'আমার বুকিংসমূহ',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: highlight ? FontWeight.bold : FontWeight.w600,
                color: highlight ? AppColors.accentTextOf(context) : AppColors.textPrimaryOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomVoiceDock(bool isEn) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isListening || _liveTranscript.isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _liveTranscript.isNotEmpty
                      ? _liveTranscript
                      : (isEn ? 'Listening... Speak naturally' : 'শুনছি... স্বাভাবিকভাবে বলুন'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accentTextOf(context),
                  ),
                ),
              ),
            if (_showKeyboardInput) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textCtrl,
                      style: TextStyle(color: AppColors.textPrimaryOf(context)),
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _submitTypedText(),
                      decoration: InputDecoration(
                        hintText: isEn
                            ? 'Type service, location, budget...'
                            : 'সার্ভিস, ঠিকানা ও বাজেট লিখুন...',
                        hintStyle: TextStyle(fontSize: 13, color: AppColors.textSecondaryOf(context)),
                        filled: true,
                        fillColor: AppColors.inputFill(context),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: AppColors.borderOf(context)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _submitTypedText,
                    style: IconButton.styleFrom(backgroundColor: AppColors.primary),
                    icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: isEn ? 'Type instead' : 'লিখে বলুন',
                  onPressed: () => setState(() => _showKeyboardInput = !_showKeyboardInput),
                  icon: Icon(
                    _showKeyboardInput ? Icons.keyboard_hide_rounded : Icons.keyboard_alt_outlined,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 18),
                GestureDetector(
                  onTap: _toggleListening,
                  child: AnimatedBuilder(
                    animation: _micPulseCtrl,
                    builder: (context, child) {
                      final pulse = _isListening ? _micPulseCtrl.value : 0.0;
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          if (_isListening)
                            Container(
                              width: 68 + (pulse * 26),
                              height: 68 + (pulse * 26),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.error.withValues(alpha: (1 - pulse) * 0.28),
                              ),
                            ),
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: _isListening
                                  ? const LinearGradient(colors: [Color(0xFFEF4444), Color(0xFFDC2626)])
                                  : AppGradients.button,
                              boxShadow: [
                                BoxShadow(
                                  color: (_isListening ? AppColors.error : AppColors.primary)
                                      .withValues(alpha: 0.35),
                                  blurRadius: 14,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: Icon(
                              _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                              color: Colors.white,
                              size: 30,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(width: 18),
                SizedBox(
                  width: 48,
                  child: Text(
                    _isListening
                        ? (isEn ? 'Stop' : 'থামুন')
                        : (isEn ? 'Speak' : 'বলুন'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: _isListening ? AppColors.error : AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
