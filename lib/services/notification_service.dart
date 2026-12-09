import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../screens/chat/chat_screen.dart';
import '../screens/customer/customer_bookings_screen.dart';
import '../screens/provider/provider_home_screen.dart';

/// Top-level background handler required by Firebase Cloud Messaging.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

/// Manages Firebase Cloud Messaging (FCM), Android heads-up local notifications,
/// and real-time Firestore listeners for new bookings, booking status updates,
/// and incoming chat messages (works 100% free on the Firebase Spark plan).
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const String _prefEnabledKey = 'servicelink_notifications_enabled';

  static const AndroidNotificationChannel _bookingsChannel = AndroidNotificationChannel(
    'servicelink_bookings',
    'Booking Alerts',
    description: 'Notifications for new service bookings and status updates.',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  static const AndroidNotificationChannel _messagesChannel = AndroidNotificationChannel(
    'servicelink_messages',
    'Message Alerts',
    description: 'Notifications for incoming customer and provider chat messages.',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  static const AndroidNotificationChannel _defaultChannel = AndroidNotificationChannel(
    'servicelink_alerts',
    'ServiceLink Alerts',
    description: 'General ServiceLink push notifications.',
    importance: Importance.high,
    playSound: true,
  );

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  /// Global navigator key attached to MaterialApp for notification tap routing.
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// Reactive toggle so settings UI can show/change notification preference.
  final ValueNotifier<bool> enabledNotifier = ValueNotifier<bool>(true);

  /// Currently open ChatScreen's chatId so we don't buzz for messages already on screen.
  String? activeChatId;

  bool _initialized = false;
  int _nextNotificationId = 1000;

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _bookingsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _chatsSub;

  String? _listeningUid;
  bool _initialBookingsLoaded = false;
  bool _initialChatsLoaded = false;
  final Map<String, String> _knownBookingStatuses = {};
  final Map<String, int> _knownChatTimestamps = {};

  /// Call once during app startup (after `Firebase.initializeApp()`).
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      enabledNotifier.value = prefs.getBool(_prefEnabledKey) ?? true;
    } catch (_) {}

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    await _initLocalNotifications();
    await _requestPermissions();
    await _setupFcmHandlers();

    // Automatically attach/detach token + Firestore alert streams when auth state changes.
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user == null) {
        stopUserListeners();
      } else {
        _onUserSignedIn(user);
      }
    });

    final current = FirebaseAuth.instance.currentUser;
    if (current != null) {
      unawaited(_onUserSignedIn(current));
    }
  }

  Future<void> setEnabled(bool enabled) async {
    enabledNotifier.value = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefEnabledKey, enabled);
    } catch (_) {}

    if (enabled) {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await _onUserSignedIn(user, forceRestart: true);
      }
    } else {
      await _cancelFirestoreListeners();
    }
  }

  Future<void> _initLocalNotifications() async {
    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (response) {
          _handlePayloadTap(response.payload);
        },
      );

      if (!kIsWeb && Platform.isAndroid) {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.createNotificationChannel(_bookingsChannel);
        await androidPlugin?.createNotificationChannel(_messagesChannel);
        await androidPlugin?.createNotificationChannel(_defaultChannel);
      }
    } catch (_) {}
  }

  Future<void> _requestPermissions() async {
    try {
      await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      if (!kIsWeb && Platform.isAndroid) {
        final androidPlugin = _localNotifications
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
      }
    } catch (_) {}
  }

  Future<void> _setupFcmHandlers() async {
    // 1. Foreground FCM messages -> display as Android heads-up banner
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      if (!enabledNotifier.value) return;
      final title = message.notification?.title ??
          message.data['title']?.toString() ??
          'ServiceLink';
      final body = message.notification?.body ??
          message.data['body']?.toString() ??
          '';
      if (body.isEmpty) return;

      final type = (message.data['type'] ?? '').toString();
      final channel = type == 'chat'
          ? _messagesChannel
          : (type == 'booking' ? _bookingsChannel : _defaultChannel);

      showLocalNotification(
        title: title,
        body: body,
        channel: channel,
        payload: message.data.isEmpty ? null : jsonEncode(message.data),
      );
    });

    // 2. Notification tapped when app was in background
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      if (message.data.isNotEmpty) {
        _handlePayloadTap(jsonEncode(message.data));
      }
    });

    // 3. Notification tapped when app was launched from terminated state
    try {
      final initialMsg = await _messaging.getInitialMessage();
      if (initialMsg != null && initialMsg.data.isNotEmpty) {
        Future.delayed(const Duration(milliseconds: 900), () {
          _handlePayloadTap(jsonEncode(initialMsg.data));
        });
      }
    } catch (_) {}
  }

  Future<void> _onUserSignedIn(User user, {bool forceRestart = false}) async {
    if (!forceRestart && _listeningUid == user.uid && _bookingsSub != null) {
      return;
    }

    await _saveFcmToken(user.uid);

    // Keep token refreshed in Firestore
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = _messaging.onTokenRefresh.listen((newToken) {
      _writeTokenToFirestore(user.uid, newToken);
    });

    if (!enabledNotifier.value) return;

    // Look up user role to start role-specific real-time booking & chat alerts
    String role = 'customer';
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (doc.exists) {
        role = (doc.data()?['role'] ?? 'customer').toString();
      } else if (user.email == 'admin327@servicelink.com') {
        role = 'admin';
      }
    } catch (_) {}

    if (role == 'admin') {
      await _cancelFirestoreListeners();
      return;
    }

    await _startFirestoreListeners(uid: user.uid, isProvider: role == 'provider');
  }

  Future<void> _saveFcmToken(String uid) async {
    try {
      final token = await _messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _writeTokenToFirestore(uid, token);
      }
    } catch (_) {}
  }

  Future<void> _writeTokenToFirestore(String uid, String token) async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'fcmToken': token,
        'fcmUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> _startFirestoreListeners({
    required String uid,
    required bool isProvider,
  }) async {
    await _cancelFirestoreListeners();

    _listeningUid = uid;
    _initialBookingsLoaded = false;
    _initialChatsLoaded = false;
    _knownBookingStatuses.clear();
    _knownChatTimestamps.clear();

    final firestore = FirebaseFirestore.instance;

    // A. Booking alerts listener
    final bookingQuery = isProvider
        ? firestore.collection('bookings').where('providerId', isEqualTo: uid)
        : firestore.collection('bookings').where('customerId', isEqualTo: uid);

    _bookingsSub = bookingQuery.snapshots().listen((snapshot) {
      if (!_initialBookingsLoaded) {
        for (final doc in snapshot.docs) {
          _knownBookingStatuses[doc.id] =
              (doc.data()['status'] ?? 'Pending').toString();
        }
        _initialBookingsLoaded = true;
        return;
      }

      if (!enabledNotifier.value) return;

      for (final change in snapshot.docChanges) {
        final data = change.doc.data();
        if (data == null) continue;
        final id = change.doc.id;
        final status = (data['status'] ?? 'Pending').toString();
        final category = (data['category'] ?? 'Service').toString();

        if (change.type == DocumentChangeType.added) {
          _knownBookingStatuses[id] = status;
          if (isProvider) {
            final customerName = (data['customerName'] ?? 'A customer').toString();
            final area = (data['area'] ?? data['city'] ?? '').toString();
            final price = (data['totalPrice'] as num? ?? 0).toInt();
            final isEmergency = data['isEmergency'] == true;
            final title = isEmergency
                ? 'Emergency Booking Request!'
                : 'New Booking Request!';
            final areaPart = area.isNotEmpty ? ' in $area' : '';
            showLocalNotification(
              title: title,
              body: '$customerName booked $category$areaPart (৳$price)',
              channel: _bookingsChannel,
              payload: jsonEncode({'type': 'booking', 'role': 'provider'}),
            );
          }
        } else if (change.type == DocumentChangeType.modified) {
          final prevStatus = _knownBookingStatuses[id];
          _knownBookingStatuses[id] = status;
          if (prevStatus != null && prevStatus != status) {
            if (!isProvider) {
              final providerName = (data['providerName'] ?? 'Your provider').toString();
              showLocalNotification(
                title: 'Booking $status',
                body: '$providerName updated your $category booking to $status.',
                channel: _bookingsChannel,
                payload: jsonEncode({'type': 'booking', 'role': 'customer'}),
              );
            } else if (status == 'Cancelled') {
              final customerName = (data['customerName'] ?? 'Customer').toString();
              showLocalNotification(
                title: 'Booking Cancelled',
                body: '$customerName cancelled the $category booking.',
                channel: _bookingsChannel,
                payload: jsonEncode({'type': 'booking', 'role': 'provider'}),
              );
            }
          }
        }
      }
    }, onError: (_) {});

    // B. Incoming chat message alerts listener
    final chatQuery = isProvider
        ? firestore.collection('chats').where('providerId', isEqualTo: uid)
        : firestore.collection('chats').where('customerId', isEqualTo: uid);

    _chatsSub = chatQuery.snapshots().listen((snapshot) {
      if (!_initialChatsLoaded) {
        for (final doc in snapshot.docs) {
          final ts = (doc.data()['lastMessageTime'] as Timestamp?)
                  ?.millisecondsSinceEpoch ??
              0;
          _knownChatTimestamps[doc.id] = ts;
        }
        _initialChatsLoaded = true;
        return;
      }

      if (!enabledNotifier.value) return;

      for (final change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.removed) continue;
        final data = change.doc.data();
        if (data == null) continue;

        final chatId = change.doc.id;
        final lastSenderId = (data['lastSenderId'] ?? '').toString();
        final lastMessage = (data['lastMessage'] ?? '').toString().trim();
        final ts = (data['lastMessageTime'] as Timestamp?)
                ?.millisecondsSinceEpoch ??
            0;

        final prevTs = _knownChatTimestamps[chatId] ?? 0;
        if (ts > 0) _knownChatTimestamps[chatId] = ts;

        // Notify only if the message is from the other person, newer than before, and not currently open.
        final isNewer = ts == 0 ? change.type == DocumentChangeType.added : ts > prevTs;
        if (!isNewer || lastSenderId.isEmpty || lastSenderId == uid || lastMessage.isEmpty) {
          continue;
        }
        if (activeChatId == chatId) continue;

        final customerId = (data['customerId'] ?? '').toString();
        final customerName = (data['customerName'] ?? 'Customer').toString();
        final providerId = (data['providerId'] ?? '').toString();
        final providerName = (data['providerName'] ?? 'Service Provider').toString();
        final senderName = isProvider ? customerName : providerName;

        showLocalNotification(
          title: 'New message from $senderName',
          body: lastMessage,
          channel: _messagesChannel,
          payload: jsonEncode({
            'type': 'chat',
            'chatId': chatId,
            'otherUserId': isProvider ? customerId : providerId,
            'otherUserName': senderName,
            'otherUserRole': isProvider ? 'Customer' : 'Service Provider',
            'customerId': customerId,
            'customerName': customerName,
            'providerId': providerId,
            'providerName': providerName,
          }),
        );
      }
    }, onError: (_) {});
  }

  Future<void> _cancelFirestoreListeners() async {
    await _bookingsSub?.cancel();
    await _chatsSub?.cancel();
    _bookingsSub = null;
    _chatsSub = null;
    _listeningUid = null;
  }

  Future<void> stopUserListeners() async {
    await _cancelFirestoreListeners();
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
  }

  Future<void> showLocalNotification({
    required String title,
    required String body,
    AndroidNotificationChannel? channel,
    String? payload,
  }) async {
    try {
      final ch = channel ?? _defaultChannel;
      final androidDetails = AndroidNotificationDetails(
        ch.id,
        ch.name,
        channelDescription: ch.description,
        importance: ch.importance,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        playSound: true,
        enableVibration: true,
        styleInformation: BigTextStyleInformation(body),
      );
      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      await _localNotifications.show(
        _nextNotificationId++,
        title,
        body,
        NotificationDetails(android: androidDetails, iOS: iosDetails),
        payload: payload,
      );
    } catch (_) {}
  }

  void _handlePayloadTap(String? payload) {
    if (payload == null || payload.isEmpty) return;
    final nav = navigatorKey.currentState;
    if (nav == null) return;

    try {
      final data = jsonDecode(payload) as Map<String, dynamic>;
      final type = (data['type'] ?? '').toString();

      if (type == 'chat') {
        final chatId = (data['chatId'] ?? '').toString();
        if (chatId.isEmpty || activeChatId == chatId) return;
        nav.push(
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              chatId: chatId,
              otherUserId: (data['otherUserId'] ?? '').toString(),
              otherUserName: (data['otherUserName'] ?? 'Chat').toString(),
              otherUserRole: (data['otherUserRole'] ?? '').toString(),
              customerId: (data['customerId'] ?? '').toString(),
              customerName: (data['customerName'] ?? '').toString(),
              providerId: (data['providerId'] ?? '').toString(),
              providerName: (data['providerName'] ?? '').toString(),
            ),
          ),
        );
      } else if (type == 'booking') {
        final role = (data['role'] ?? 'customer').toString();
        if (role == 'provider') {
          nav.push(
            MaterialPageRoute(builder: (_) => const ProviderHomeScreen()),
          );
        } else {
          nav.push(
            MaterialPageRoute(builder: (_) => const CustomerBookingsScreen()),
          );
        }
      }
    } catch (_) {}
  }

  /// Sends an instant sample device alert so the user can test notifications anytime.
  Future<void> sendTestAlert() async {
    await showLocalNotification(
      title: 'ServiceLink Notifications Active',
      body: 'You will receive alerts for new bookings, status updates, and incoming messages.',
      channel: _bookingsChannel,
    );
  }
}
