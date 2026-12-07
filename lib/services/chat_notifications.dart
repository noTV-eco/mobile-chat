import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Local notifications for messages that arrive over the live socket while another chat (or
/// no chat) is open. Tapping one emits the chat key on [taps] so the app can open that chat.
class ChatNotifications {
  ChatNotifications._();
  static final ChatNotifications instance = ChatNotifications._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final Set<String> _seenIds = {};
  final _tapCtrl = StreamController<String>.broadcast();
  bool _ready = false;
  String? _launchChatKey;

  /// Chat keys (`<chatId>:<threadId>`) of tapped notifications.
  Stream<String> get taps => _tapCtrl.stream;

  /// The chat key of the notification that launched the app, consumed once.
  String? takeLaunchChatKey() {
    final key = _launchChatKey;
    _launchChatKey = null;
    return key;
  }

  Future<void> init() async {
    if (_ready) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      await _plugin.initialize(
        const InitializationSettings(android: androidInit, iOS: iosInit),
        onDidReceiveNotificationResponse: (resp) {
          final key = resp.payload;
          if (key != null && key.isNotEmpty) _tapCtrl.add(key);
        },
      );
      _ready = true;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        final key = launch?.notificationResponse?.payload;
        if (key != null && key.isNotEmpty) _launchChatKey = key;
      }
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.requestNotificationsPermission();
    } catch (_) {
      // Ignore initialization errors in headless / unit test environments.
    }
  }

  Future<void> notifyIncoming({
    required String dedupeKey,
    required String chatKey,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) async {
    if (!_ready || !_seenIds.add(dedupeKey)) return;
    if (_seenIds.length > 500) {
      _seenIds.clear();
      _seenIds.add(dedupeKey);
    }
    try {
      await _plugin.show(
        // One notification per chat: a newer message replaces the older one.
        chatKey.hashCode & 0x7FFFFFFF,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'noemt_chat_messages',
            channelName,
            channelDescription: channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.message,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: chatKey,
      );
    } catch (_) {}
  }

  Future<void> cancelForChat(String chatKey) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(chatKey.hashCode & 0x7FFFFFFF);
    } catch (_) {}
  }
}
